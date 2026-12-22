import SwiftUI

extension Notification.Name {
    static let showDownloadedMusic = Notification.Name("iMusic.showDownloadedMusic")
}

private struct OpenLoginKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

private struct OpenDestinationKey: EnvironmentKey {
    static let defaultValue: (Destination) -> Void = { _ in }
}

private struct PresentSettingsSheetKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var openLogin: () -> Void {
        get { self[OpenLoginKey.self] }
        set { self[OpenLoginKey.self] = newValue }
    }

    /// iOS: presents the Settings sheet from the app's root view. A sheet
    /// presented from inside a tab is re-hosted when the tab view updates,
    /// which reset its navigation (a pushed page popped back to the root).
    var presentSettingsSheet: () -> Void {
        get { self[PresentSettingsSheetKey.self] }
        set { self[PresentSettingsSheetKey.self] = newValue }
    }

    var openDestination: (Destination) -> Void {
        get { self[OpenDestinationKey.self] }
        set { self[OpenDestinationKey.self] = newValue }
    }
}

/// Shared switch for the app's bottom chrome (tab bar + mini
/// player). A page that needs the full height — currently the two
/// local collections' multi-select mode — sets `isBottomChromeHidden`
/// while active and clears it on exit. Every chrome host answers to
/// the flag at its own source, so the mini player hides no matter
/// how the requesting page is presented (tab push, modal sheet, any
/// host): the iOS 26 tab view drops its bottom accessory (see
/// `MiniPlayerAccessoryModifier` in the iOS main window), the pre-26
/// custom chrome hides its whole stack, and the sidebar interface's
/// player bar (see `PlayerChromeModifier`) hides too. The tab bar
/// itself additionally answers to the page-level
/// `.toolbar(.hidden, for: .tabBar)` (see `hidesTabBarWhenActive`).
/// Playback is never touched — purely visual.
final class ChromeVisibility: ObservableObject {
    static let shared = ChromeVisibility()
    @Published var isBottomChromeHidden = false
}

extension View {
    /// Hides the native tab bar (and its bottom accessory, the mini
    /// player) while `isActive` is true. iOS only; a no-op elsewhere.
    @ViewBuilder
    func hidesTabBarWhenActive(_ isActive: Bool) -> some View {
        #if os(iOS)
        toolbar(isActive ? .hidden : .visible, for: .tabBar)
        #else
        self
        #endif
    }
}

struct PlayerChromeModifier: ViewModifier {
    @EnvironmentObject private var player: PlayerService
    @ObservedObject private var chromeVisibility = ChromeVisibility.shared
    let geometry: MainColumnGeometry

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottomTrailing) {
                // Hidden while a page (multi-select) claims the
                // bottom of the screen — see ChromeVisibility.
                if !chromeVisibility.isBottomChromeHidden {
                    MainColumnPlayerBar(geometry: geometry)
                }
            }
            .overlay(alignment: .trailing) {
                rightPanel
            }
            .animation(AppAnimation.standard, value: player.activePanel)
    }

    @ViewBuilder
    private var rightPanel: some View {
        if let panel = player.activePanel {
            Group {
                switch panel {
                case .lyrics:
                    LyricsPanel()
                case .queue:
                    QueuePanel()
                }
            }
            .padding(.top, 12)
            .padding(.bottom, Theme.Layout.playerChromeClearance + 10)
            .padding(.trailing, 16)
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }
}

private struct MainColumnPlayerBar: View {
    @ObservedObject var geometry: MainColumnGeometry

    var body: some View {
        PlayerBar().frame(width: geometry.layout.width)
    }
}

enum SidebarItem: Hashable {
    case downloaded
    case localUploads
    case home
    case explore
    case search
    case likedSongs
    case daily
    case recents
    case collections
    case cloud
    case playlist(Int)
}

enum Destination: Hashable {
    case downloaded, downloadTasks, localUploads
    case playlist(Int)
    case radarPlaylist(Int)
    case album(Int)
    case artist(Int)
    case daily
    case toplists
    case recents
    case collections
    case cloud
    case search(String)
}

extension Array where Element == Destination {
    mutating func appendIfNotCurrent(_ destination: Destination) {
        guard last != destination else { return }
        append(destination)
    }
}

/// Registers all shared navigation destinations on a stack.
struct DestinationsModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.navigationDestination(for: Destination.self) { destination in
            Group {
                switch destination {
                case .downloaded:
                    DownloadedMusicView()
                case .downloadTasks:
                    DownloadTasksView()
                case .localUploads:
                    LocalUploadsView()
                case .playlist(let id):
                    PlaylistDetailView(playlistID: id)
                case .radarPlaylist(let id):
                    PlaylistDetailView(playlistID: id, recommendationContext: .radar)
                case .album(let id):
                    AlbumDetailView(albumID: id)
                case .artist(let id):
                    ArtistDetailView(artistID: id)
                case .daily:
                    DailySongsView()
                case .toplists:
                    ToplistsView()
                case .recents:
                    RecentsView()
                case .collections:
                    CollectionsView()
                case .cloud:
                    CloudView()
                case .search(let query):
                    SearchView(query: query)
                }
            }
            .playerContentInset()
            #if os(macOS)
            // The main window draws navigation beside the detail title
            // (`PageNavigationBand`), keeping the sidebar toggle fixed.
            .navigationBarBackButtonHidden(true)
            #endif
        }
    }
}

extension View {
    func playerChrome(geometry: MainColumnGeometry) -> some View {
        modifier(PlayerChromeModifier(geometry: geometry))
    }

    /// Pages clear the floating player bar with an explicit trailing
    /// `PlayerClearanceSpacer` in their scroll content; safeAreaPadding
    /// proved unreliable inside navigation stacks (#12).
    func playerContentInset() -> some View {
        self
    }

    func appDestinations() -> some View {
        modifier(DestinationsModifier())
    }

    /// Restores the soft blurred top scroll-edge transition from iOS 26.
    /// iOS 27 changed `.automatic` to a crisp horizontal cutoff line.
    @ViewBuilder
    func softTopScrollEdge() -> some View {
        #if os(iOS)
        if #available(iOS 26.0, *) {
            scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

/// Trailing spacer for scrollable pages so the last row clears the
/// floating player bar.
struct PlayerClearanceSpacer: View {
    @EnvironmentObject private var player: PlayerService

    var body: some View {
        #if os(iOS)
        if #available(iOS 26.0, *) {
            // On iOS 26+, the native TabView bottom accessory automatically
            // expands the content safe area insets; keep only the breathing margin.
            Color.clear.frame(height: Theme.Layout.scrollBreathingMargin)
        } else {
            // On iOS < 26, customTabInterface floats above content and requires
            // explicit bottom clearance.
            Color.clear.frame(
                height: player.hasCurrentTrack
                    ? Theme.Layout.FloatingChrome.fullChromeClearance
                    : Theme.Layout.FloatingChrome.tabBarClearance
            )
        }
        #else
        Color.clear.frame(
            height: Theme.Layout.playerChromeClearance + Theme.Layout.scrollBreathingMargin
        )
        #endif
    }
}
