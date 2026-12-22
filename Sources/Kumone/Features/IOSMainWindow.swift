import SwiftUI

#if os(iOS)
public struct IOSMainWindow: View {
    @StateObject private var player = PlayerService.shared
    @StateObject private var account = AccountStore.shared
    @StateObject private var settings = SettingsManager.shared
    /// Observed so a 主题色 change re-renders the tree (Theme.accent reads
    /// the store's persisted components at render time).
    @ObservedObject private var themeStore = AppThemeStore.shared
    @StateObject private var toasts = ToastCenter.shared
    @StateObject private var updater = IOSUpdater.shared
    @StateObject private var artworkStore = NowPlayingArtworkStore()
    /// Observed so the legacy custom chrome below can hide itself
    /// while a page (multi-select) asks for the full height.
    @StateObject private var chromeVisibility = ChromeVisibility.shared
    /// Owns background playlist imports at the app level, so a job
    /// started from the import sheet survives the sheet closing.
    @StateObject private var importManager = PlaylistImportManager.shared
    @Namespace private var nowPlayingTransition
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.scenePhase) private var scenePhase

    /// The app's intended scheme, read on this ancestor so the search-active
    /// tab environment can't invert it (#31).
    private var resolvedColorScheme: ColorScheme {
        settings.appearance.colorScheme ?? systemColorScheme
    }

    @State private var selectedTab: IOSTab = .home

    /// Returning from the lock screen every few minutes must not rescan

    /// every download and playlist each time.

    @State private var lastForegroundRefresh: Date?
    @State private var showLogin = false
    @State private var showSettings = false
    @State private var homePath: [Destination] = []
    @State private var searchPath: [Destination] = []
    @State private var libraryPath: [Destination] = []
    @State private var iPadPath: [Destination] = []

    public init() {}

    public var body: some View {
        gatedBody
            .tint(Theme.accent)
            .preferredColorScheme(settings.appearance.colorScheme)
    }

    private var gatedBody: some View {
        presentationRoot
            .modifier(OfflinePlaybackAlert(player: player, onDownloads: { openDestination(.downloaded) }, enabled: !player.showNowPlaying))
            .modifier(MeteredDownloadAlert(enabled: !player.showNowPlaying))
            .environmentObject(player)
            .environmentObject(account)
            .environmentObject(settings)
            .environmentObject(toasts)
            .environmentObject(artworkStore)
            .environmentObject(importManager)
            .tint(Theme.accent)
            .preferredColorScheme(settings.appearance.colorScheme)
            .environment(\.openLogin, { showLogin = true })
            .environment(\.presentSettingsSheet, { showSettings = true })
            .environment(\.openDestination, openDestination)
            .modifier(PlaybackLifecycle())
            .task {
                await DownloadManager.shared.start()
                await account.bootstrap()
                if settings.autoCheckUpdates, DistributionChannel.current.allowsSelfUpdate {
                    IOSUpdater.shared.check(interactive: false)
                }
            }
            .onChange(of: scenePhase) { phase in
                guard phase == .active else { return }
                if let last = lastForegroundRefresh, Date().timeIntervalSince(last) < 300 { return }
                lastForegroundRefresh = Date()
                Task {
                    await DownloadManager.shared.refreshLibrary()
                    if DownloadManager.shared.network.connected { await account.refreshLibrary() }
                }
            }
            .task(id: settings.showMainWindowAmbientBackground) {
                artworkStore.setArtworkNeeded(settings.showMainWindowAmbientBackground)
            }
            .sheet(isPresented: $updater.showSheet) {
                IOSUpdaterSheet()
            }
            // Presented here rather than from the Library tab or the iPad
            // sidebar: a sheet hosted inside the tab view is re-hosted when
            // the tabs update, which reset its navigation (#191 review).
            .sheet(isPresented: $showSettings) {
                // Outside the modifiers above, so hand the sheet the same
                // environment the rest of the app gets.
                SettingsSheet(
                    titleDisplayMode: UIDevice.current.userInterfaceIdiom == .pad ? .inline : .automatic
                )
                .environmentObject(player)
                .environmentObject(account)
                .environmentObject(settings)
                .environmentObject(toasts)
                .environmentObject(artworkStore)
                .tint(Theme.accent)
                .preferredColorScheme(settings.appearance.colorScheme)
                .environment(\.openLogin, { showLogin = true })
                .environment(\.openDestination, openDestination)
            }
            .sheet(isPresented: $showLogin) {
                LoginSheet()
                    .environmentObject(account)
                    .environmentObject(toasts)
            }
            .overlay(alignment: .top) {
                VStack(spacing: 8) {
                    if let toast = toasts.current {
                        ToastView(toast: toast)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if !player.hasCurrentTrack {
                        PlaybackHandoffBanner()
                    }
                }
                .padding(.top, 8)
            }
            .animation(.spring(duration: 0.3), value: toasts.current)
            .animation(.spring(duration: 0.35), value: player.hasCurrentTrack)
    }

    @ViewBuilder
    private var presentationRoot: some View {
        if UIDevice.current.userInterfaceIdiom == .phone {
            if #available(iOS 18.0, *) {
                zoomNowPlayingRoot
            } else {
                // iOS 16/17 used to slide the page up in place, inside a
                // ZStack over the tabs. On iOS 17 that transition could stop
                // part way, leaving the page stuck short of the top (#213), so
                // these systems use the system cover too. Without the zoom
                // there is no system swipe to close it, so the page keeps its
                // own pull-down; what it uncovers is the cover's backdrop.
                systemNowPlayingRoot(usesSystemInteractiveDismissal: false)
            }
        } else {
            systemNowPlayingRoot(usesSystemInteractiveDismissal: true)
        }
    }

    private func systemNowPlayingRoot(usesSystemInteractiveDismissal: Bool) -> some View {
        appContent
            .fullScreenCover(isPresented: $player.showNowPlaying) {
                systemNowPlayingPresentation(
                    usesSystemInteractiveDismissal: usesSystemInteractiveDismissal
                )
            }
    }

    @available(iOS 18.0, *)
    private var zoomNowPlayingRoot: some View {
        appContent
            .fullScreenCover(isPresented: $player.showNowPlaying) {
                systemNowPlayingPresentation(usesSystemInteractiveDismissal: true)
                    .navigationTransition(
                        .zoom(
                            sourceID: NowPlayingTransitionID.surface,
                            in: nowPlayingTransition
                        )
                    )
            }
    }

    @ViewBuilder
    private func systemNowPlayingPresentation(usesSystemInteractiveDismissal: Bool) -> some View {
        // A clear cover background sends iOS 17 into an endless layout pass
        // over the page: the cover never comes up and the app freezes at
        // full CPU (#213, reproduced on the iOS 17.5 simulator). Earlier
        // systems keep the cover's own background.
        if #available(iOS 18.0, *) {
            nowPlayingPresentation(usesSystemInteractiveDismissal: usesSystemInteractiveDismissal)
                .presentationBackground(.clear)
        } else {
            nowPlayingPresentation(usesSystemInteractiveDismissal: usesSystemInteractiveDismissal)
        }
    }

    @ViewBuilder
    private var appContent: some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            MainWindow(path: $iPadPath)
        } else {
            tabInterface
                .overlay {
                    if settings.showMainWindowAmbientBackground {
                        MainWindowAmbientBackground(
                            colors: artworkStore.colors,
                            intensity: settings.mainWindowAmbientBackgroundIntensity
                        )
                        .ignoresSafeArea()
                    }
                }
        }
    }

    private func nowPlayingPresentation(usesSystemInteractiveDismissal: Bool) -> some View {
        // The cover animates its own way out; a SwiftUI animation would only
        // be layered on top of it.
        IOSNowPlayingPresentation(
            isPresented: $player.showNowPlaying,
            mode: settings.nowPlayingMode,
            usesSystemInteractiveDismissal: usesSystemInteractiveDismissal,
            dismissAnimation: nil
        ) {
            NowPlayingView(onOpenDestination: openDestination)
                .environmentObject(player)
                .environmentObject(account)
                .environmentObject(settings)
        }
        .modifier(NowPlayingLoginPresenter())
        // A fullScreenCover sits above the root toast overlay, so re-host the
        // same ToastCenter on the page (#182).
        .overlay(alignment: .top) {
            if let toast = toasts.current {
                ToastView(toast: toast)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: toasts.current)
        .environmentObject(toasts)
    }

    @ViewBuilder
    private var tabInterface: some View {
        if #available(iOS 26.0, *) {
            iOS26TabInterface
        } else {
            customTabInterface
        }
    }

    /// The bottom mini-player accessory: it is enabled while
    /// something is playing and disabled while a page claims the
    /// bottom of the screen (multi-select — see ChromeVisibility),
    /// whatever host that page has (tab push, modal sheet, any other
    /// presentation). The modifier applying it never comes and goes;
    /// see `MiniPlayerAccessoryModifier` for why.
    @available(iOS 26.0, *)
    private var iOS26TabInterface: some View {
        iOS26TabView
            .tabBarMinimizeBehavior(.onScrollDown)
            // Apply the accessory through a ViewModifier so the TabView keeps a
            // single identity across the hasCurrentTrack toggle. An if/else here
            // churns the TabView identity, which detaches the accessory's
            // matchedTransitionSource and makes the now-playing zoom anchor at
            // the screen centre (#57). The same single identity has
            // to hold for the ChromeVisibility toggle too, so the
            // flag only flips the accessory's enabled state — since
            // iOS 26.1 an emptied accessory still draws its pill, so
            // content-emptying alone leaves a blank bar behind (#35).
            .modifier(MiniPlayerAccessoryModifier(
                isActive: player.hasCurrentTrack && !chromeVisibility.isBottomChromeHidden,
                transitionNamespace: nowPlayingTransition,
                colorScheme: resolvedColorScheme
            ))
            .animation(AppAnimation.standard, value: player.hasCurrentTrack)
            .animation(AppAnimation.standard, value: chromeVisibility.isBottomChromeHidden)
    }

    @available(iOS 26.0, *)
    private var iOS26TabView: some View {
        TabView(selection: $selectedTab) {
            Tab("推荐", systemImage: "house", value: .home) {
                tabStack(.home) { HomeView() }
            }

            if settings.iosTabBarStyle == .unified {
                Tab("搜索", systemImage: "magnifyingglass", value: .search) {
                    tabStack(.search) { SearchView(query: "") }
                }
            }

            Tab("我的", systemImage: "person.crop.circle", value: .library) {
                tabStack(.library) { IOSLibraryView(showLogin: $showLogin) }
            }

            if settings.iosTabBarStyle == .split {
                if #available(iOS 27.0, *) {
                    // iOS 27 changed `role: .search` to stay inline inside the
                    // tab bar pill by default. Use `role: .prominent` so the
                    // trailing search tab detaches into its own circular glass
                    // button without auto-forcing keyboard focus or jumping back
                    // on cancel (SearchView hosts browse categories on empty).
                    Tab("搜索", systemImage: "magnifyingglass", value: .search, role: .prominent) {
                        tabStack(.search) { SearchView(query: "") }
                    }
                } else {
                    Tab(value: .search, role: .search) {
                        tabStack(.search) { SearchView(query: "") }
                    } label: {
                        Label("搜索", systemImage: "magnifyingglass")
                    }
                }
            }
        }
        // Rebuild TabView cleanly when switching between split (role: .search)
        // and unified 3-tab pill layouts from SettingsSheet.
        .id(settings.iosTabBarStyle)
    }

    private var customTabInterface: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                page(.home) { tabStack(.home) { HomeView() } }
                page(.search) { tabStack(.search) { SearchView(query: "") } }
                page(.library) { tabStack(.library) { IOSLibraryView(showLogin: $showLogin) } }
            }

            // A page in multi-select hides the whole bottom chrome
            // (see ChromeVisibility); only its own action capsule
            // stays. Playback itself keeps playing.
            if !chromeVisibility.isBottomChromeHidden {
                VStack(spacing: 8) {
                    if player.hasCurrentTrack {
                        IOSMiniPlayerBar(presentation: .legacyOverlay)
                            .nowPlayingTransitionSource(in: nowPlayingTransition)
                            .padding(.horizontal, 12)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    if settings.iosTabBarStyle == .split {
                        HStack(spacing: 10) {
                            GlassTabBar(
                                items: Self.splitTabItems,
                                selection: $selectedTab,
                                horizontalPadding: 0
                            ) { tab in
                                popToRoot(tab)
                            }
                            detachedSearchButton
                        }
                        .padding(.horizontal, 12)
                    } else {
                        GlassTabBar(items: Self.unifiedTabItems, selection: $selectedTab) { tab in
                            popToRoot(tab)
                        }
                    }
                }
                .padding(.bottom, 6)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(AppAnimation.standard, value: player.hasCurrentTrack)
        .animation(AppAnimation.standard, value: chromeVisibility.isBottomChromeHidden)
        .animation(AppAnimation.standard, value: settings.iosTabBarStyle)
    }

    private var detachedSearchButton: some View {
        let isSelected = selectedTab == .search
        return Button {
            if isSelected {
                popToRoot(.search)
            } else {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                    selectedTab = .search
                }
            }
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(isSelected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.primary.opacity(0.85)))
                .frame(width: 64, height: 64)
                .background { Circle().fill(.regularMaterial) }
                .overlay {
                    Circle().strokeBorder(
                        isSelected
                            ? AnyShapeStyle(Theme.accent.opacity(0.55))
                            : AnyShapeStyle(Color.white.opacity(resolvedColorScheme == .dark ? 0.08 : 0.22)),
                        lineWidth: isSelected ? 1 : 0.5
                    )
                }
                .clipShape(Circle())
                .shadow(color: .black.opacity(resolvedColorScheme == .dark ? 0.28 : 0.10), radius: 12, y: 4)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("搜索")
    }

    private func popToRoot(_ tab: IOSTab) {
        switch tab {
        case .home: homePath = []
        case .search: searchPath = []
        case .library: libraryPath = []
        }
    }

    private func openDestination(_ destination: Destination) {
        player.showNowPlaying = false
        if UIDevice.current.userInterfaceIdiom == .pad {
            iPadPath.appendIfNotCurrent(destination)
            return
        }

        let path = binding(for: selectedTab)
        var destinations = path.wrappedValue
        destinations.appendIfNotCurrent(destination)
        path.wrappedValue = destinations
    }

    @ViewBuilder
    private func tabStack<Content: View>(
        _ tab: IOSTab,
        @ViewBuilder _ content: () -> Content
    ) -> some View {
        NavigationStack(path: binding(for: tab)) {
            content()
                .navigationBarTitleDisplayMode(.large)
                .appDestinations()
        }
        .publishesWindowHorizontalInsets()
    }

    @ViewBuilder
    private func page<Content: View>(
        _ tab: IOSTab,
        @ViewBuilder _ content: () -> Content
    ) -> some View {
        content()
            .opacity(selectedTab == tab ? 1 : 0)
            .allowsHitTesting(selectedTab == tab)
            .zIndex(selectedTab == tab ? 1 : 0)
    }

    private func binding(for tab: IOSTab) -> Binding<[Destination]> {
        switch tab {
        case .home: return $homePath
        case .search: return $searchPath
        case .library: return $libraryPath
        }
    }
}

enum IOSTab: Hashable {
    case home, search, library
}

extension IOSMainWindow {
    static let splitTabItems: [GlassTabBar.Item] = [
        .init(tab: .home, title: "推荐", icon: "house"),
        .init(tab: .library, title: "我的", icon: "person.crop.circle"),
    ]

    static let unifiedTabItems: [GlassTabBar.Item] = [
        .init(tab: .home, title: "推荐", icon: "house"),
        .init(tab: .search, title: "搜索", icon: "magnifyingglass"),
        .init(tab: .library, title: "我的", icon: "person.crop.circle"),
    ]
}

private enum NowPlayingTransitionID {
    static let surface = "now-playing-surface"
}

/// Login requested from the player must be presented by the player itself:
/// the main window is already presenting its full-screen cover on iOS 18+.
/// Keeping this state here also makes cancellation return to the same player.
private struct NowPlayingLoginPresenter: ViewModifier {
    @EnvironmentObject private var account: AccountStore
    @State private var showLogin = false

    func body(content: Content) -> some View {
        content
            .environment(\.openLogin, { showLogin = true })
            .sheet(isPresented: $showLogin) {
                LoginSheet()
                    .environmentObject(account)
            }
    }
}

// MARK: - Mini player bar for iOS

@available(iOS 26.0, *)
private struct MiniPlayerAccessoryModifier: ViewModifier {
    let isActive: Bool
    let transitionNamespace: Namespace.ID
    let colorScheme: ColorScheme

    func body(content: Content) -> some View {
        // The accessory modifier is applied unconditionally; only its
        // enabled state answers to `isActive`. Branching on `isActive`
        // at this level instead — accessory modifier present or
        // absent — changes the whole tab interface's structural
        // identity, which tears down and rebuilds every tab's
        // navigation stack and wipes the state of any page on it:
        // entering multi-select flipped the ChromeVisibility term of
        // `isActive`, the pushed collection page was recreated with
        // its selection state reset, and select mode never rendered.
        //
        // The enabled state has to be the switch, not the content:
        // since iOS 26.1 the plain modifier draws its glass pill
        // even around an empty accessory view, so emptying the
        // content left a blank white bar on screen — in multi-select
        // and whenever nothing was playing. The `isEnabled` variant
        // removes the accessory, pill and all, while disabled.
        // (The variant is gated at iOS 26.2 here: the SDK declares
        // it later than the 26.1 runtime that introduced the pill
        // behavior.) The branch below is picked once by the OS
        // version and never toggles at runtime, so the tree's
        // identity is as stable as the flag it replaces. On earlier
        // versions, which lack the variant, the content still just
        // empties and the pill stays — a limitation of those
        // versions themselves.
        if #available(iOS 26.2, *) {
            content.tabViewBottomAccessory(isEnabled: isActive) {
                IOSMiniPlayerAccessory(transitionNamespace: transitionNamespace)
                    // Pin the scheme so the search-active tab environment
                    // doesn't flip the bar's text to white (#31).
                    .environment(\.colorScheme, colorScheme)
            }
        } else {
            content.tabViewBottomAccessory {
                if isActive {
                    IOSMiniPlayerAccessory(transitionNamespace: transitionNamespace)
                        .environment(\.colorScheme, colorScheme)
                }
            }
        }
    }
}

@available(iOS 26.0, *)
private struct IOSMiniPlayerAccessory: View {
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @State private var lastKnownPlacementIsInline: Bool?
    let transitionNamespace: Namespace.ID

    var body: some View {
        IOSMiniPlayerBar(presentation: presentation)
            // Match the complete system accessory, never only its artwork.
            .nowPlayingTransitionSource(in: transitionNamespace)
            .onChange(of: placementIsInline, initial: true) { _, isInline in
                if let isInline { lastKnownPlacementIsInline = isInline }
            }
    }

    private var placementIsInline: Bool? {
        placement.map { $0 == .inline }
    }

    private var presentation: IOSMiniPlayerBar.Presentation {
        NowPlayingPresentationMetrics.shouldUseInlineMiniPlayerLayout(
            placementIsInline: placementIsInline,
            lastKnownPlacementIsInline: lastKnownPlacementIsInline
        ) ? .inlineAccessory : .bottomAccessory
    }
}

private extension View {
    @ViewBuilder
    func nowPlayingTransitionSource(in namespace: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) {
            matchedTransitionSource(
                id: NowPlayingTransitionID.surface,
                in: namespace
            )
        } else {
            // Pre-18 slides the full-screen cover up; there is no zoom to
            // pair with.
            self
        }
    }
}

/// Renders mini-player content inside either a system-owned tab accessory or
/// the material-backed compatibility overlay used before iOS 26.
///
/// Do not add a background for `bottomAccessory` or `inlineAccessory`: the
/// tab view owns their Liquid Glass surface and adding another material creates
/// a visibly nested card.
struct IOSMiniPlayerBar: View {
    enum Presentation {
        case bottomAccessory
        case inlineAccessory
        case legacyOverlay

        var isInline: Bool { self == .inlineAccessory }
        var drawsBackground: Bool { self == .legacyOverlay }
    }

    @EnvironmentObject private var player: PlayerService
    let presentation: Presentation

    var body: some View {
        playerBarSurface
            .simultaneousGesture(expandGesture)
    }

    @ViewBuilder
    private var playerBarSurface: some View {
        if presentation.drawsBackground {
            content
                .background(.regularMaterial, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(.primary.opacity(0.08), lineWidth: 0.5)
                }
                .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        } else {
            content
        }
    }

    private var content: some View {
        HStack(spacing: 4) {
            Button(action: showNowPlaying) {
                trackSummary
            }
            .buttonStyle(.plain)
            .accessibilityLabel(nowPlayingAccessibilityLabel)
            .accessibilityHint("打开正在播放")
            .accessibilityIdentifier("mini-player-now-playing")

            if !presentation.isInline {
                Button(action: player.previous) {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 38, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .disabled(player.isFMMode)
                .opacity(player.isFMMode ? 0.35 : 1)
                .accessibilityLabel("上一首")
            }

            Button(action: player.togglePlayPause) {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.primary)
                    .frame(width: 38, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(player.isPlaying ? "暂停" : "播放")

            if !presentation.isInline {
                Button(action: player.next) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 38, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel("下一首")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity)
    }

    private var trackSummary: some View {
        HStack(alignment: .center, spacing: 10) {
            CachedAsyncImage(url: player.currentTrack?.album.picUrl?.resizedImageURL(128))
                .frame(
                    width: artworkSize,
                    height: artworkSize
                )
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
                .shadow(color: .black.opacity(0.15), radius: 4, y: 1)

            VStack(alignment: .leading, spacing: metadataSpacing) {
                Text(player.currentTrack?.name ?? "")
                    .font(titleFont)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(player.currentTrack?.artistNames ?? "")
                    .font(artistFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var artworkSize: CGFloat {
        presentation.isInline ? 28 : 36
    }

    private var titleFont: Font {
        .system(size: presentation.isInline ? 10 : 13, weight: .semibold)
    }

    private var artistFont: Font {
        .system(size: presentation.isInline ? 8 : 10.5)
    }

    private var metadataSpacing: CGFloat {
        presentation.isInline ? 2 : 2
    }

    private var nowPlayingAccessibilityLabel: String {
        let title = player.currentTrack?.name ?? String(localized: "正在播放")
        guard let artist = player.currentTrack?.artistNames, !artist.isEmpty else {
            return title
        }
        return "\(title)，\(artist)"
    }

    private var expandGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onEnded { value in
                guard NowPlayingPresentationMetrics.shouldExpandFromMiniPlayer(
                    translation: value.translation.height,
                    predictedTranslation: value.predictedEndTranslation.height
                ) else { return }
                showNowPlaying()
            }
    }

    private func showNowPlaying() {
        player.showNowPlaying = true
    }
}

// MARK: - iOS Library View

struct IOSLibraryView: View {
    @Binding var showLogin: Bool
    @EnvironmentObject private var account: AccountStore
    @Environment(\.presentSettingsSheet) private var presentSettingsSheet
    /// Observed so a 主题色 change re-renders the page: rows that style
    /// themselves with `Theme.accent` (the 喜欢 row's heart and label)
    /// read it at render time, and this page's body is otherwise only
    /// invalidated by the account store — those rows kept the old
    /// accent until the page was recreated, while rows colored by the
    /// environment tint （已下载） updated live.
    @ObservedObject private var themeStore = AppThemeStore.shared
    @State private var showNewPlaylist = false
    @State private var newPlaylistName = ""

    var body: some View {
        List {
            // Profile / Login header
            Section {
                SyncedLoginButtons()
                if let profile = account.profile {
                    HStack(spacing: 14) {
                        CachedAsyncImage(url: profile.avatarUrl?.resizedImageURL(128))
                            .frame(width: 52, height: 52)
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(profile.nickname)
                                    .font(.headline)
                                if profile.vipType > 0 {
                                    VIPBadge()
                                }
                            }
                            if let sig = profile.signature, !sig.isEmpty {
                                Text(sig)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .listRowBackground(Color(uiColor: .secondarySystemBackground))

            Section {
                NavigationLink(value: Destination.downloaded) {
                    Label("已下载", systemImage: "arrow.down.circle.fill")
                }
                NavigationLink(value: Destination.localUploads) {
                    Label("本地上传", systemImage: "square.and.arrow.down.fill")
                }
            }
            .listRowBackground(Color(uiColor: .secondarySystemBackground))

            if account.isGuestMode {
                Section("我的音乐") {
                    NavigationLink {
                        LocalLikedSongsView()
                    } label: {
                        if let coverURL = account.localLikedCoverURL {
                            HStack(spacing: 10) {
                                CachedAsyncImage(url: coverURL.resizedImageURL(80), animated: false)
                                    .frame(width: 32, height: 32)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                Text("喜欢")
                                    .font(.system(size: 14))
                                    .lineLimit(1)
                            }
                        } else {
                            Label("喜欢", systemImage: "heart.fill")
                                .foregroundStyle(Theme.accent)
                        }
                    }
                }
                .listRowBackground(Color(uiColor: .secondarySystemBackground))

                // Local playlists come from the same store the 收藏到歌单
                // sheet writes to, so a playlist created while playing a
                // song shows up here (and vice versa). Shown even when
                // empty so the 新建歌单 button is always reachable.
                Section {
                    ForEach(account.localPlaylists) { playlist in
                        NavigationLink(value: Destination.playlist(playlist.id)) {
                            HStack(spacing: 10) {
                                CachedAsyncImage(url: playlist.coverURL?.resizedImageURL(80), animated: false)
                                    .frame(width: 32, height: 32)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(playlist.name)
                                        .font(.system(size: 14))
                                        .lineLimit(1)
                                    Text("\(playlist.trackCount) 首")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("本地歌单")
                        Spacer()
                        Button {
                            showNewPlaylist = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 13, weight: .semibold))
                        }
                    }
                }
                .listRowBackground(Color(uiColor: .secondarySystemBackground))
            }

            if account.hasAuthCookie {
                Section("我的音乐") {
                    if let liked = account.likedSongsPlaylist {
                        NavigationLink(value: Destination.playlist(liked.id)) {
                            Label("喜欢", systemImage: "heart.fill")
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    NavigationLink(value: Destination.daily) {
                        Label("每日推荐", systemImage: "calendar")
                    }
                    NavigationLink(value: Destination.recents) {
                        Label("最近播放", systemImage: "clock.fill")
                    }
                    NavigationLink(value: Destination.collections) {
                        Label("我的收藏", systemImage: "star.fill")
                    }
                    NavigationLink(value: Destination.cloud) {
                        Label("音乐云盘", systemImage: "icloud.fill")
                    }
                }
                .listRowBackground(Color(uiColor: .secondarySystemBackground))

                if !account.createdPlaylists.isEmpty {
                    Section {
                        ForEach(account.createdPlaylists) { playlist in
                            NavigationLink(value: Destination.playlist(playlist.id)) {
                                HStack(spacing: 10) {
                                    CachedAsyncImage(url: playlist.coverURL?.resizedImageURL(80), animated: false)
                                        .frame(width: 32, height: 32)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(playlist.name)
                                            .font(.system(size: 14))
                                            .lineLimit(1)
                                        Text("\(playlist.trackCount) 首")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    } header: {
                        HStack {
                            Text("创建的歌单")
                            Spacer()
                            Button {
                                showNewPlaylist = true
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 13, weight: .semibold))
                            }
                        }
                    }
                    .listRowBackground(Color(uiColor: .secondarySystemBackground))
                }

                if !account.subscribedPlaylists.isEmpty {
                    Section("收藏的歌单") {
                        ForEach(account.subscribedPlaylists) { playlist in
                            NavigationLink(value: Destination.playlist(playlist.id)) {
                                HStack(spacing: 10) {
                                    CachedAsyncImage(url: playlist.coverURL?.resizedImageURL(80), animated: false)
                                        .frame(width: 32, height: 32)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(playlist.name)
                                            .font(.system(size: 14))
                                            .lineLimit(1)
                                        Text("\(playlist.trackCount) 首")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                    .listRowBackground(Color(uiColor: .secondarySystemBackground))
                }
            }

            Section {
                Button {
                    presentSettingsSheet()
                } label: {
                    HStack {
                        Label("设置", systemImage: "gearshape")
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .listRowBackground(Color(uiColor: .secondarySystemBackground))

            Section {
                PlayerClearanceSpacer()
                    .listRowBackground(Color.clear)
            }
        }
        // Invert the inset-grouped pairing: the page sits on the pure-white
        // system background and the cards carry the light gray
        // (secondarySystemBackground) — Apple-Music style — instead of white
        // cards on the grouped gray. Sections set that row fill above.
        .scrollContentBackground(.hidden)
        .background(Platform.windowBackgroundColor)
        .softTopScrollEdge()
        .navigationTitle("我的")
        .alert("新建歌单", isPresented: $showNewPlaylist) {
            TextField("歌单名称", text: $newPlaylistName)
            Button("创建") {
                let name = newPlaylistName.trimmingCharacters(in: .whitespaces)
                newPlaylistName = ""
                guard !name.isEmpty else { return }
                if account.isGuestMode {
                    account.createLocalPlaylist(name: name)
                    ToastCenter.shared.show(String(localized: "歌单已创建"))
                    return
                }
                Task {
                    do {
                        try await MusicAPI.createPlaylist(name: name, isPrivate: false)
                        await account.refreshLibrary()
                        ToastCenter.shared.show(String(localized: "歌单已创建"))
                    } catch {
                        ToastCenter.shared.show(error.localizedDescription)
                    }
                }
            }
            Button("取消", role: .cancel) { newPlaylistName = "" }
        }
    }
}
#endif
