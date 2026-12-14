import SwiftUI
#if os(iOS)
import UIKit
#endif

enum TrackRowStyle {
    /// Artwork + album column (playlists, search, daily).
    case full
    /// Track number, no artwork (album pages).
    case albumTrack
    /// Compact with artwork, no album column (artist hot songs, panels).
    case compact

    var desktopRowHeight: CGFloat { self == .albumTrack ? 46 : 52 }
}

enum RecommendationContext {
    case daily
    case radar
}

// MARK: - Row

struct TrackRow: View {
    let track: Track
    let index: Int
    var style: TrackRowStyle = .full
    var playability: TrackPlayability = .playable
    /// Extra trailing text (e.g. play count for recents).
    var trailingText: String?
    /// Set when the row lives inside a user's own playlist (enables 删除).
    var removableFromPlaylistID: Int?
    var onRemoved: (() -> Void)?
    var onRecommendationReplaced: ((Track) -> Void)?
    let onPlay: () -> Void

    @EnvironmentObject private var player: PlayerService
    @EnvironmentObject private var account: AccountStore
    @Environment(\.openDestination) private var openDestination
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @ScaledMetric(relativeTo: .body) private var compactArtworkSize: CGFloat = 48
    @ScaledMetric(relativeTo: .body) private var compactRowHeight: CGFloat = 64
    @ScaledMetric(relativeTo: .body) private var compactAlbumRowHeight: CGFloat = 50
    // Native cells retain this view graph when rebound to another song. Scope
    // transient state and asynchronous completions to the song they belong to.
    @State private var hoveredTrackID: Int?
    @State private var addToPlaylistTrack: Track?
    @State private var commentsTrack: Track?
    @State private var replacingRecommendationIDs: Set<Int> = []
    /// Only this track's download state, so another row's transfer cannot
    /// re-evaluate this body four times a second.
    @ObservedObject private var downloadState: TrackDownloadState

    init(track: Track, index: Int, style: TrackRowStyle = .full, playability: TrackPlayability = .playable,
         trailingText: String? = nil, removableFromPlaylistID: Int? = nil, onRemoved: (() -> Void)? = nil,
         onRecommendationReplaced: ((Track) -> Void)? = nil, onPlay: @escaping () -> Void) {
        self.track = track
        self.index = index
        self.style = style
        self.playability = playability
        self.trailingText = trailingText
        self.removableFromPlaylistID = removableFromPlaylistID
        self.onRemoved = onRemoved
        self.onRecommendationReplaced = onRecommendationReplaced
        self.onPlay = onPlay
        _downloadState = ObservedObject(wrappedValue: DownloadManager.shared.trackState(for: track.id))
    }

    private var isCurrent: Bool { player.currentTrack?.id == track.id }
    private var isHovering: Bool { hoveredTrackID == track.id }
    private var isReplacingRecommendation: Bool { replacingRecommendationIDs.contains(track.id) }
    private var isOffline: Bool { downloadState.isOffline }
    private var isPlayable: Bool { playability == .playable || isOffline }
    private var needsNetwork: Bool { downloadState.needsNetwork }
    private var showsArtwork: Bool { style != .albumTrack }

    private var hidesLeadingIndex: Bool {
        #if os(iOS)
        return isCompact && showsArtwork
        #else
        return false
        #endif
    }

    private var isCompact: Bool {
        #if os(iOS)
        return LayoutSizeClass.isCompact(horizontal: horizontalSizeClass, vertical: verticalSizeClass,
                                         fallback: UIDevice.current.userInterfaceIdiom == .phone)
        #else
        return false
        #endif
    }

    var body: some View {
        HStack(spacing: 12) {
            if !hidesLeadingIndex {
                leadingIndicator
            }

            if showsArtwork {
                artwork
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(track.name)
                        .font(isCompact ? .callout.weight(.medium) : .system(size: 13, weight: .medium))
                        .foregroundStyle(isCurrent ? Theme.accent : .primary)
                        .lineLimit(1)
                    if let subtitle = track.subtitle, !isCompact {
                        Text("(\(subtitle))")
                            .font(.system(size: 12))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                    if track.fee == 1 {
                        VIPBadge()
                    }
                }
                artistLinks
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if style == .full && !isCompact {
                if track.album.id > 0, !track.album.name.isEmpty {
                    Button {
                        openDestination(.album(track.album.id))
                    } label: {
                        Text(track.album.name)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("打开专辑：\(track.album.name)")
                    .frame(maxWidth: 220, alignment: .leading)
                } else {
                    Text(track.album.name)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: 220, alignment: .leading)
                }
            }

            if let reason = playability.reason, !isOffline {
                Text(reason)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 4))
            }

            if let trailingText {
                Text(trailingText)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }

            likeAndDuration
                .padding(.leading, isCompact ? 12 : 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, isCompact ? 6 : 5)
        // Keep the row and its virtual scroll extent in agreement (#3).
        .frame(height: rowHeight)
        .opacity(isPlayable && !needsNetwork ? 1 : 0.45)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.standard, style: .continuous)
                .fill(isHovering ? Color.primary.opacity(0.06) : .clear)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            // Scrolling moves many rows beneath the pointer. Avoid starting a
            // new implicit animation for every row crossed during a scroll.
            hoveredTrackID = hovering ? track.id : nil
        }
        #if os(macOS)
        .onTapGesture(count: 2) {
            playSelectedTrack()
        }
        #else
        .onTapGesture {
            playSelectedTrack()
        }
        #endif
        .contextMenu { contextMenuItems }
        .sheet(item: $addToPlaylistTrack) { selectedTrack in
            AddToPlaylistSheet(track: selectedTrack)
        }
        .sheet(item: $commentsTrack) { selectedTrack in
            SongCommentsView(track: selectedTrack)
        }
        .onChange(of: track.id) { _ in
            hoveredTrackID = nil
            addToPlaylistTrack = nil
            commentsTrack = nil
        }
    }

    private func playSelectedTrack() {
        if needsNetwork { ToastCenter.shared.show(String(localized: "此歌曲需要联网播放")) }
        else if isPlayable { onPlay() }
    }

    @ViewBuilder
    private var artwork: some View {
        #if os(iOS)
        Button(action: onPlay) {
            artworkImage
        }
        .buttonStyle(.plain)
        .disabled(!isPlayable)
        .accessibilityLabel("播放：\(track.name)")
        #else
        if track.album.id > 0, !track.album.name.isEmpty {
            Button {
                openDestination(.album(track.album.id))
            } label: {
                artworkImage
            }
            .buttonStyle(.plain)
            .accessibilityLabel("打开专辑：\(track.album.name)")
        } else {
            artworkImage
        }
        #endif
    }

    @ViewBuilder
    private var artworkImage: some View {
        if isCompact {
            CachedAsyncImage(url: track.album.picUrl?.resizedImageURL(160), animated: false)
                .frame(width: compactArtworkSize, height: compactArtworkSize)
                .overlay(alignment: .bottomTrailing) {
                    if hidesLeadingIndex, isCurrent {
                        PlayingIndicator(animating: player.isPlaying && !player.showNowPlaying)
                            .padding(5)
                            .background(
                                .ultraThinMaterial,
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                            )
                            .padding(4)
                    }
                }
                .compositingGroup()
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
        } else {
            CachedAsyncImage(url: track.album.picUrl?.resizedImageURL(96), animated: false)
                .frame(width: 42, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
        }
    }

    @ViewBuilder
    private var artistLinks: some View {
        #if os(iOS)
        Text(track.artistNames)
            .font(isCompact ? .footnote : .system(size: 11.5))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        #else
        let artists = track.artists.filter { $0.id > 0 && !$0.name.isEmpty }
        if artists.isEmpty {
            Text(track.artistNames)
                .font(isCompact ? .footnote : .system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        } else {
            HStack(spacing: 0) {
                ForEach(Array(artists.enumerated()), id: \.offset) { index, artist in
                    if index > 0 {
                        Text(" / ")
                    }
                    Button {
                        openDestination(.artist(artist.id))
                    } label: {
                        Text(artist.name)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("打开歌手：\(artist.name)")
                }
            }
            .font(isCompact ? .footnote : .system(size: 11.5))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        #endif
    }

    private var rowHeight: CGFloat {
        if style == .albumTrack {
            return isCompact ? compactAlbumRowHeight : style.desktopRowHeight
        }
        return isCompact ? compactRowHeight : style.desktopRowHeight
    }

    @ViewBuilder
    private var leadingIndicator: some View {
        ZStack {
            if isCurrent {
                PlayingIndicator(animating: player.isPlaying && !player.showNowPlaying)
            } else if isHovering, isPlayable {
                Button(action: onPlay) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.pressable)
            } else {
                Text(String(index))
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: 28)
    }

    private var likeAndDuration: some View {
        HStack(spacing: 8) {
            #if os(macOS)
            // A saved track already keeps the button visible through its own state.
            TrackDownloadButton(track: track, isVisible: isHovering)
                // Keep download confirmation and in-flight button state bound
                // to their original song without replacing the whole row.
                .id(track.id)
            #else
            TrackDownloadButton(track: track, isVisible: false)
            #endif
            let liked = account.isLiked(track.id)
            Button {
                Task { await account.toggleLike(track: track) }
            } label: {
                Image(systemName: liked ? "heart.fill" : "heart")
                    .font(.system(size: 12))
                    .foregroundStyle(liked ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.secondary))
            }
            .buttonStyle(.pressable)
            .opacity(liked || isHovering ? 1 : 0)

            Text(Formatters.duration(track.duration))
                .font(.system(size: 11.5).monospacedDigit())
                .foregroundStyle(.tertiary)
                .frame(width: 36, alignment: .trailing)
        }
    }

    @ViewBuilder
    private var contextMenuItems: some View {
        Button("播放") { onPlay() }
        TrackDownloadActions(track: track)
        Button("下一首播放") {
            player.addToPlayNext(track)
        }
        Divider()
        let liked = account.isLiked(track.id)
        Button(liked ? String(localized: "从「我喜欢」中移除") : String(localized: "添加到「我喜欢」")) {
            Task { await account.toggleLike(track: track) }
        }
        Button("收藏到歌单…") {
            addToPlaylistTrack = track
        }
        if let pid = removableFromPlaylistID {
            Button("从歌单中删除", role: .destructive) {
                Task {
                    if AccountStore.isLocalPlaylistID(pid) {
                        onRemoved?()
                        ToastCenter.shared.show(String(localized: "已从歌单中删除"))
                        return
                    }
                    do {
                        try await MusicAPI.playlistTracks(op: "del", playlistID: pid, trackIDs: [track.id])
                        onRemoved?()
                        ToastCenter.shared.show(String(localized: "已从歌单中删除"))
                    } catch {
                        ToastCenter.shared.show(error.localizedDescription)
                    }
                }
            }
        }
        if !account.isLiked(track.id), let onRecommendationReplaced {
            Button(String(localized: "不感兴趣")) {
                guard !isReplacingRecommendation else { return }
                let trackID = track.id
                replacingRecommendationIDs.insert(trackID)
                Task {
                    defer { replacingRecommendationIDs.remove(trackID) }
                    do {
                        let replacement = try await MusicAPI.dislikeRecommendedSong(id: track.id)
                        onRecommendationReplaced(replacement)
                        ToastCenter.shared.show(String(localized: "已减少推荐"))
                    } catch {
                        ToastCenter.shared.show(error.localizedDescription)
                    }
                }
            }
            .disabled(isReplacingRecommendation)
        }
        TrackBlacklistMenu(track: track)
        SongCommentsMenuButton(track: track) {
            commentsTrack = track
        }
        Divider()
        if track.album.id > 0 {
            Button("查看专辑") {
                openDestination(.album(track.album.id))
            }
        }
        ForEach(track.artists.filter { $0.id > 0 && !$0.name.isEmpty }.prefix(3)) { artist in
            Button("查看歌手：\(artist.name)") {
                openDestination(.artist(artist.id))
            }
        }
        if !track.isLocalUpload {
            Divider()
            Button("复制链接") {
                Platform.copyToPasteboard(string: Upstream.songPageURL(id: track.id)?.absoluteString ?? "")
                ToastCenter.shared.show(String(localized: "链接已复制"))
            }
        }
    }
}

// MARK: - Playing indicator

/// The four bars beside the row that's playing.
///
/// Deliberately not a SwiftUI animation. Driving these from `TimelineView` —
/// as this did for a long time — makes SwiftUI re-evaluate and re-lay-out the
/// enclosing tree on every tick, and with the now-playing page presented as an
/// overlay that tree is the entire window. Profiling put the cost at roughly
/// 30% of a core, for four 14pt bars.
///
/// Scaling plain `CALayer`s instead is a compositing change: no `draw`, no
/// layout invalidation, nothing above it in the tree ever learns a frame
/// happened.
struct PlayingIndicator: View {
    var animating: Bool

    var body: some View {
        SpectrumBars(animating: animating)
            .frame(width: SpectrumBarsView.width, height: SpectrumBarsView.maxHeight)
    }
}

#if os(macOS)
private struct SpectrumBars: NSViewRepresentable {
    var animating: Bool
    func makeNSView(context: Context) -> SpectrumBarsView { SpectrumBarsView() }
    func updateNSView(_ view: SpectrumBarsView, context: Context) {
        view.animating = animating
        view.refreshBarColors()
    }
    static func dismantleNSView(_ view: SpectrumBarsView, coordinator: ()) {
        view.animating = false
    }
}
#else
private struct SpectrumBars: UIViewRepresentable {
    var animating: Bool
    func makeUIView(context: Context) -> SpectrumBarsView { SpectrumBarsView() }
    func updateUIView(_ view: SpectrumBarsView, context: Context) {
        view.animating = animating
        view.refreshBarColors()
    }
    static func dismantleUIView(_ view: SpectrumBarsView, coordinator: ()) {
        view.animating = false
    }
}
#endif

final class SpectrumBarsView: PlatformView {
    static let minHeight: CGFloat = 3
    static let maxHeight: CGFloat = 14
    static let barWidth: CGFloat = 2.5
    static let spacing: CGFloat = 2
    static let width =
        CGFloat(AudioSpectrum.bandCount) * barWidth
        + CGFloat(AudioSpectrum.bandCount - 1) * spacing

    private var bars: [CALayer] = []
    private var timer: Timer?
    private var startedAt = CACurrentMediaTime()

    var animating = false {
        didSet {
            guard animating != oldValue else { return }
            animating ? start() : stop()
        }
    }

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: Self.width, height: Self.maxHeight))
        #if os(macOS)
        wantsLayer = true
        #endif
        buildBars()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit { timer?.invalidate() }

    /// `NSView.layer` is optional; `UIView.layer` is not.
    private var hostLayer: CALayer? { layer }

    private func buildBars() {
        guard let host = hostLayer else { return }
        let color = PlatformColor(Theme.accent).cgColor
        for _ in 0..<AudioSpectrum.bandCount {
            let bar = CALayer()
            bar.backgroundColor = color
            bar.cornerRadius = 1
            // Centered anchor so a scale grows the bar symmetrically.
            bar.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            bar.bounds = CGRect(x: 0, y: 0, width: Self.barWidth, height: Self.maxHeight)
            host.addSublayer(bar)
            bars.append(bar)
        }
        apply(scaleForAll: Self.minHeight / Self.maxHeight)
    }

    /// The bar layers take their color from the accent at build time;
    /// the representable calls this on every update so a 主题色 change
    /// recolors the bars instead of leaving them on the old accent.
    func refreshBarColors() {
        let color = PlatformColor(Theme.accent).cgColor
        for bar in bars {
            bar.backgroundColor = color
        }
    }

    #if os(macOS)
    override func layout() {
        super.layout()
        positionBars()
    }
    #else
    override func layoutSubviews() {
        super.layoutSubviews()
        positionBars()
    }
    #endif

    private func positionBars() {
        for (i, bar) in bars.enumerated() {
            bar.position = CGPoint(
                x: CGFloat(i) * (Self.barWidth + Self.spacing) + Self.barWidth / 2,
                y: bounds.midY)
        }
    }

    private func start() {
        guard timer == nil else { return }
        startedAt = CACurrentMediaTime()
        // Common mode so the bars keep moving while a list is being scrolled.
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        apply(scaleForAll: Self.minHeight / Self.maxHeight)
    }

    @MainActor
    private func tick() {
        let spectrum = AudioSpectrum.shared
        let live: Bool
        switch spectrum.tapState {
        case .tapped:
            // Samples may still be a few hundred milliseconds out while the
            // source buffers. Hold still through that rather than animating,
            // which reads as a glitch right as a song starts.
            live = spectrum.isLive
            guard live else {
                apply(scaleForAll: Self.minHeight / Self.maxHeight)
                return
            }
        case .untappable:
            live = false
        case .idle, .preparing:
            // Not yet known whether this source can be tapped.
            apply(scaleForAll: Self.minHeight / Self.maxHeight)
            return
        }

        let elapsed = CACurrentMediaTime() - startedAt
        let span = Self.maxHeight - Self.minHeight

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (i, bar) in bars.enumerated() {
            // Real band levels when the tap is feeding us; otherwise the old
            // decorative sine, so untappable sources still look alive.
            let level = live
                ? CGFloat(spectrum.level(at: i))
                : CGFloat(abs(sin(elapsed * 2.4 + Double(i) * 0.9)))
            let height = Self.minHeight + span * level
            bar.transform = CATransform3DMakeScale(1, height / Self.maxHeight, 1)
        }
        CATransaction.commit()
    }

    private func apply(scaleForAll scale: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for bar in bars {
            bar.transform = CATransform3DMakeScale(1, scale, 1)
        }
        CATransaction.commit()
    }
}

// MARK: - Track list

struct TrackListView: View {
    enum Layout {
        case stack
        #if os(macOS)
        /// One reusable native table cell, retaining the complete playback queue.
        case singleRow(Int)
        #endif
    }

    private let rowSpacing: CGFloat = 1

    let tracks: [Track]
    var style: TrackRowStyle = .full
    var privileges: [Int: TrackPrivilege] = [:]
    var source: PlaySource = .none
    /// The place this list belongs to, for the Dock menu's recents.
    var context: PlayContext?
    var removableFromPlaylistID: Int?
    var onRemoved: ((Track) -> Void)?
    var recommendationContext: RecommendationContext?
    var onRecommendationReplaced: ((Track, Track) -> Void)?
    var selection: Binding<Set<Int>>?
    var layout: Layout = .stack
    /// What a row tap plays, starting at that row; defaults to `tracks`. A
    /// search shows a subset but passes the whole list, so a result plays in
    /// its place in the playlist rather than as a queue of matches.
    var queue: [Track]?

    // Playback state belongs to TrackRow; the list only starts playback.
    private let player = PlayerService.shared
    /// Whether an ancestor has asked the rows to report their
    /// frames in the scroll view's viewport space — the track-list
    /// scaffold turns this on while its A–Z index strip is showing,
    /// so it can track the section at the top of the window. Off
    /// everywhere else, so lists without the strip pay nothing.
    @Environment(\.trackRowViewportReporting) private var reportsRowViewportFrames
    @EnvironmentObject private var account: AccountStore
    @Environment(\.displayScale) private var displayScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// Row frames in the selection coordinate space, reported by the
    /// rows themselves while selecting; the drag-select sweep hit
    /// tests against them.
    @State private var rowFrames: [Int: CGRect] = [:]
    /// The row the current drag-select sweep started on, and the
    /// state it imposes on every row it crosses.
    @State private var dragAnchorIndex: Int?
    @State private var dragTargetSelected = true
    /// Pre-drag selection state of every row the sweep has touched,
    /// so rows the finger retreats from are restored, not left set.
    @State private var dragOriginalStates: [Int: Bool] = [:]
    /// The end of the window in which row taps are ignored. A
    /// sweep's touch ends as a release over a row, and the row's
    /// tap gesture would read that same release as a tap and
    /// toggle the anchor row straight back; a sweep that applied
    /// anything sets this a moment ahead when it ends, so the
    /// release that ended it is filtered out.
    @State private var suppressTapUntil = Date.distantPast
    #if os(iOS)
    /// The sweep's edge auto-scroll driver: holds the enclosing
    /// `UIScrollView` (located by `SweepScrollViewBridge`)
    /// and the display link that scrolls it while the sweeping
    /// finger dwells at a window edge.
    @State private var sweepScroller = SweepAutoScroller()
    /// The sweeping finger's distance from the top of the scroll
    /// view's visible window, refreshed by every press update; the
    /// auto-scroll tick reads it to choose a direction and speed
    /// while the finger holds still at an edge.
    @State private var sweepFingerWindowY: CGFloat?
    #endif

    private static let selectionCoordinateSpace = "kumone.trackListSelection"

    @ViewBuilder
    var body: some View {
        switch layout {
        case .stack:
            if selection == nil {
                LazyVStack(spacing: rowSpacing) { rows(in: tracks.indices) }
            } else {
                selectionStack
            }
        #if os(macOS)
        case .singleRow(let index):
            // The native table already provides one reusable cell. A keyed
            // ForEach here would discard the entire row graph on every reuse.
            row(at: index)
        #endif
        }
    }

    /// The stack layout while multi-select is active: the rows in
    /// the selection coordinate space with their frame plumbing,
    /// and — on iOS — the UIKit bridge hung on the stack as its
    /// background (the background fills the stack's frame, so the
    /// bridge view's frame anchors the list's coordinate space
    /// inside the scroll content). The bridge locates the
    /// enclosing scroll view for the sweep's edge auto-scroll and
    /// installs the long-press recognizer that drives the sweep;
    /// see `SweepScrollViewBridge`.
    private var selectionStack: some View {
        let stack = LazyVStack(spacing: rowSpacing) { rows(in: tracks.indices) }
            .coordinateSpace(name: Self.selectionCoordinateSpace)
            .onPreferenceChange(TrackRowFramePreferenceKey.self) { frames in
                rowFrames = frames
            }
            .onDisappear { endSweep() }
        #if os(iOS)
        return stack.background {
            SweepScrollViewBridge(
                onFind: { view, scrollView in
                    sweepScroller.anchorView = view
                    sweepScroller.scrollView = scrollView
                },
                onPressBegan: { y in handleSweepPressBegan(atY: y) },
                onPressChanged: { y in handleSweepPressChanged(atY: y) },
                onPressEnded: { endSweep() }
            )
        }
        #else
        return stack
        #endif
    }

    private var isStackLayout: Bool {
        switch layout {
        case .stack:
            return true
        #if os(macOS)
        case .singleRow:
            return false
        #endif
        }
    }

    // MARK: Separators

    private var separatorColor: Color {
        #if os(iOS)
        return Color(uiColor: .separator)
        #elseif os(macOS)
        return Color(nsColor: .separatorColor)
        #else
        return Color.primary.opacity(0.12)
        #endif
    }

    private var isCompactRowLayout: Bool {
        #if os(iOS)
        return LayoutSizeClass.isCompact(horizontal: horizontalSizeClass, vertical: verticalSizeClass,
                                         fallback: UIDevice.current.userInterfaceIdiom == .phone)
        #else
        return false
        #endif
    }

    /// Where a row's title text starts, mirroring `TrackRow`'s own
    /// layout math (its horizontal padding, then the index column
    /// and artwork where they show). The hairline separator starts
    /// there — Apple Mail style — not at the row's edge; while
    /// selecting, the selection circle pushes it further right.
    private func separatorLeadingInset(selectionActive: Bool) -> CGFloat {
        var inset: CGFloat = 10
        if selectionActive { inset += 26 }
        switch style {
        case .albumTrack:
            inset += 28 + 12
        case .full, .compact:
            if isCompactRowLayout {
                inset += 48 + 12
            } else {
                inset += 28 + 12 + 42 + 12
            }
        }
        return inset
    }

    // MARK: Drag select

    /// The multi-select sweep (Apple's edit-mode standard):
    /// **long-press first, then drag**. The press is a single
    /// UIKit `UILongPressGestureRecognizer` on the enclosing
    /// scroll view, installed by `SweepScrollViewBridge` — a
    /// plain swipe never satisfies it (the finger moves off the
    /// press, or lifts before it lands), so swipes reach the
    /// scroll view untouched and the list scrolls exactly as
    /// stock while selecting, from anywhere on a row. (The sweep
    /// used to be a SwiftUI long-press-sequenced drag attached
    /// to the list itself; a sequenced gesture competes with the
    /// scroll view for every touch, and in the end the list
    /// could neither scroll nor sweep.) Once the press lands,
    /// the bridge disables scrolling and the recognizer's own
    /// location updates drive the sweep: every row it crosses
    /// adopts the state implied by the row the press started on —
    /// selected if it started unselected, deselected if it
    /// started selected — including when the finger reverses back
    /// over rows it already crossed. Both the row frames and the
    /// touch location live in the scroll content's own coordinate
    /// space, so the sweep follows the rows as they move; and
    /// while the sweep runs, a finger dwelling near the top or
    /// bottom edge of the window auto-scrolls the list (see
    /// `sweepAutoScrollTick`), the way Mail and Photos extend a
    /// sweep past the visible rows.
    #if os(iOS)
    /// The bridge's press recognized on a row: the sweep anchors
    /// where the finger rests.
    private func handleSweepPressBegan(atY y: CGFloat) {
        updateDragSelection(startY: y, currentY: y)
        trackSweepFinger(currentY: y)
    }

    /// The sweeping finger moved (the bridge's recognizer keeps
    /// reporting its location): the sweep follows it, and the
    /// edge auto-scroll keeps its window position fresh.
    private func handleSweepPressChanged(atY y: CGFloat) {
        if dragAnchorIndex == nil {
            updateDragSelection(startY: y, currentY: y)
        } else {
            applyDragSelection(currentY: y)
        }
        trackSweepFinger(currentY: y)
    }
    #endif

    /// Ends the sweep: the selection stays as swept; the anchor
    /// bookkeeping is forgotten; any edge auto-scroll stops; and
    /// when the sweep actually applied a state, row taps are
    /// suppressed for a moment — this touch ends as a release
    /// over a row, whose tap gesture would otherwise read the
    /// release as a tap and undo the anchor row.
    private func endSweep() {
        if dragAnchorIndex != nil {
            suppressTapUntil = Date().addingTimeInterval(0.4)
        }
        dragAnchorIndex = nil
        dragOriginalStates = [:]
        #if os(iOS)
        sweepFingerWindowY = nil
        sweepScroller.onTick = nil
        sweepScroller.stop()
        #endif
    }

    private func updateDragSelection(startY: CGFloat, currentY: CGFloat) {
        if dragAnchorIndex == nil {
            guard let selection, let anchor = rowIndex(atY: startY) else { return }
            dragAnchorIndex = anchor
            dragTargetSelected = !selection.wrappedValue.contains(tracks[anchor].id)
            dragOriginalStates = [:]
        }
        applyDragSelection(currentY: currentY)
    }

    /// Applies the sweep's imposed state to the range from the
    /// anchor row to the row at `currentY`, restoring rows the
    /// finger has retreated from to their pre-drag state. The
    /// press calls this on every move; the edge auto-scroll calls
    /// it again as rows scroll under a stationary finger.
    private func applyDragSelection(currentY: CGFloat) {
        guard let selection, let anchor = dragAnchorIndex, let current = rowIndex(atY: currentY) else { return }
        let lower = min(anchor, current)
        let upper = max(anchor, current)
        var updated = selection.wrappedValue
        // Rows swept earlier in this drag but now outside the range
        // go back to the state they had before the drag touched them.
        for (trackID, wasSelected) in dragOriginalStates {
            guard let index = tracks.firstIndex(where: { track in track.id == trackID }) else { continue }
            guard index < lower || index > upper else { continue }
            if wasSelected { updated.insert(trackID) } else { updated.remove(trackID) }
        }
        for index in lower...upper {
            let trackID = tracks[index].id
            if dragOriginalStates[trackID] == nil {
                dragOriginalStates[trackID] = updated.contains(trackID)
            }
            if dragTargetSelected { updated.insert(trackID) } else { updated.remove(trackID) }
        }
        if updated != selection.wrappedValue {
            selection.wrappedValue = updated
        }
    }

    /// The row under a y position in the selection coordinate space;
    /// in the hairline gap between rows, the nearest row wins.
    private func rowIndex(atY y: CGFloat) -> Int? {
        var bestIndex: Int?
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for (index, track) in tracks.enumerated() {
            guard let frame = rowFrames[track.id] else { continue }
            if y >= frame.minY && y <= frame.maxY { return index }
            let distance = abs(frame.midY - y)
            if distance < bestDistance {
                bestDistance = distance
                bestIndex = index
            }
        }
        return bestIndex
    }

    #if os(iOS)
    // MARK: Sweep edge auto-scroll

    /// How close to a window edge (points) the sweeping finger
    /// must dwell for auto-scroll to engage, and the top speed it
    /// reaches at the very edge (points per second).
    private static let sweepEdgeZone: CGFloat = 72
    private static let sweepMaxScrollSpeed: CGFloat = 480

    /// Records where the sweeping finger sits within the visible
    /// window — the stack's top in scroll-content coordinates,
    /// plus the finger's position in the list's coordinate space,
    /// less the current offset — and makes sure the auto-scroll
    /// display link is running; the tick does the rest.
    private func trackSweepFinger(currentY: CGFloat) {
        guard let scrollView = sweepScroller.scrollView,
              let anchorView = sweepScroller.anchorView else { return }
        let stackTop = scrollView.convert(anchorView.bounds, from: anchorView).minY
        sweepFingerWindowY = stackTop + currentY - scrollView.contentOffset.y
        sweepScroller.onTick = { dt in sweepAutoScrollTick(dt: dt) }
        sweepScroller.start()
    }

    /// One auto-scroll step. While the finger sits inside an edge
    /// zone the offset moves toward that edge, the speed growing
    /// linearly as the finger nears the edge (Mail / Photos);
    /// after each step the sweep re-applies at the finger's new
    /// coordinate-space position — the content moved under the
    /// stationary finger by exactly the offset delta, so rows
    /// scrolling under it adopt the imposed state. Outside the
    /// zones, or already at the content's end, the step does
    /// nothing; the link stops when the press ends (`endSweep`).
    private func sweepAutoScrollTick(dt: CGFloat) {
        guard let scrollView = sweepScroller.scrollView,
              let anchorView = sweepScroller.anchorView,
              let windowY = sweepFingerWindowY,
              dragAnchorIndex != nil else { return }
        let windowHeight = scrollView.bounds.height
        var speed: CGFloat = 0
        if windowY < Self.sweepEdgeZone {
            speed = -Self.sweepMaxScrollSpeed * (1 - max(windowY, 0) / Self.sweepEdgeZone)
        } else if windowY > windowHeight - Self.sweepEdgeZone {
            speed = Self.sweepMaxScrollSpeed * (1 - max(windowHeight - windowY, 0) / Self.sweepEdgeZone)
        }
        guard speed != 0 else { return }
        let inset = scrollView.adjustedContentInset
        let minOffset = -inset.top
        let maxOffset = max(scrollView.contentSize.height + inset.bottom - windowHeight, minOffset)
        let currentOffset = scrollView.contentOffset.y
        let newOffset = min(max(currentOffset + speed * dt, minOffset), maxOffset)
        guard newOffset != currentOffset else { return }
        scrollView.contentOffset = CGPoint(x: scrollView.contentOffset.x, y: newOffset)
        let stackTop = scrollView.convert(anchorView.bounds, from: anchorView).minY
        applyDragSelection(currentY: newOffset + windowY - stackTop)
    }
    #endif

    private func rows(in range: Range<Int>) -> some View {
        ForEach(range.map { (index: $0, track: tracks[$0]) }, id: \.track.id) { index, _ in
            row(at: index)
        }
    }

    private func row(at index: Int) -> some View {
        let track = tracks[index]
        let recommendationHandler = onRecommendationReplaced
        let row = TrackRow(
            track: track,
            index: style == .albumTrack ? (track.trackNo > 0 ? track.trackNo : index + 1) : index + 1,
            style: style,
            playability: playability(of: track),
            removableFromPlaylistID: removableFromPlaylistID,
            onRemoved: { onRemoved?(track) },
            onRecommendationReplaced: recommendationContext == nil || recommendationHandler == nil
                ? nil
                : { replacement in recommendationHandler?(track, replacement) }
        ) {
            player.play(tracks: playableTracks, source: source, startAt: track,
                        context: context)
        }
        let isSelected = selection?.wrappedValue.contains(track.id) ?? false
        return VStack(spacing: 0) {
            if let selection {
                HStack(spacing: 4) {
                    // Apple Music edit-mode indicator at native
                    // proportions: a 22 pt thin gray ring when
                    // unselected, a solid accent disc with a white
                    // check when selected, sitting snug against
                    // the row's leading edge; a selected row also
                    // picks up the system's subtle selection tint.
                    Group {
                        if isSelected {
                            ZStack {
                                Circle().fill(Theme.accent)
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        } else {
                            Circle()
                                .strokeBorder(Color.secondary.opacity(0.6), lineWidth: 1.5)
                        }
                    }
                    .frame(width: 22, height: 22)
                    // Hit-testing off is what blocks the row's
                    // own taps, buttons and context menu — the
                    // wrapper's tap gesture takes the touches
                    // instead. The row is deliberately NOT
                    // `.disabled(true)`: the disabled appearance
                    // grays out every control inside the row
                    // (artwork, album, like, download), which
                    // washed the whole list out under a pale veil
                    // for the whole of multi-select.
                    row.allowsHitTesting(false).accessibilityHidden(true)
                }
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: Theme.Radius.standard, style: .continuous)
                            .fill(Theme.accent.opacity(0.10))
                    }
                }
                .contentShape(Rectangle())
                // A tap toggles just this row; the sweep lives in
                // the scroll view's long-press recognizer, which a
                // quick tap never satisfies, so the two never
                // fight. (The release that ends a sweep is filtered
                // by `suppressTapUntil` — see `endSweep`.)
                .onTapGesture {
                    guard Date() >= suppressTapUntil else { return }
                    if isSelected { selection.wrappedValue.remove(track.id) }
                    else { selection.wrappedValue.insert(track.id) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(Text("\(track.name), \(track.artistNames)"))
                .accessibilityValue(isSelected ? Text("已选择") : Text("未选择"))
                .accessibilityIdentifier("select-download-\(track.id)")
                .accessibilityAction {
                    if isSelected { selection.wrappedValue.remove(track.id) }
                    else { selection.wrappedValue.insert(track.id) }
                }
            } else { row }
            // Hairline separator between rows (never after the last
            // one), inset to the title's leading edge. A selected
            // row drops its separator so the line never cuts across
            // the selection tint.
            if isStackLayout, index < tracks.count - 1, !isSelected {
                Rectangle()
                    .fill(separatorColor)
                    .frame(height: 1 / displayScale)
                    .padding(.leading, separatorLeadingInset(selectionActive: selection != nil))
            }
        }
        .background {
            // While selecting, report each row's frame in the
            // list's coordinate space so the drag-select sweep can
            // hit-test the finger's path against the rows.
            if isStackLayout, selection != nil {
                GeometryReader { geometry in
                    Color.clear.preference(
                        key: TrackRowFramePreferenceKey.self,
                        value: [track.id: geometry.frame(in: .named(Self.selectionCoordinateSpace))]
                    )
                }
            } else if isStackLayout, reportsRowViewportFrames {
                // While the scaffold's A–Z index is showing, report
                // each row's frame in the scroll view's viewport
                // space, so the scaffold can follow which section
                // sits at the top of the window as the list scrolls
                // by any means.
                GeometryReader { geometry in
                    Color.clear.preference(
                        key: TrackRowViewportFramePreferenceKey.self,
                        value: [track.id: geometry.frame(in: .named(TrackRowViewportSpace.name))]
                    )
                }
            }
        }
    }

    private var playableTracks: [Track] {
        (queue ?? tracks).filter { playability(of: $0) == .playable }
    }

    private func playability(of track: Track) -> TrackPlayability {
        // Read, not observed: each row watches its own download state, so a
        // transfer elsewhere must not rebuild the whole list.
        if DownloadManager.shared.offlineTracksByID[track.id] != nil { return .playable }
        // With unblock enabled, gray tracks resolve from third-party sources.
        if SettingsManager.shared.canResolveUnblockedTracks { return .playable }
        return track.playability(
            privilege: privileges[track.id],
            isLoggedIn: account.isLoggedIn,
            vipType: account.vipType
        )
    }
}

/// Row frames in the track list's selection coordinate space,
/// merged up from every row while multi-select is active; the
/// drag-select sweep hit-tests against them.
private struct TrackRowFramePreferenceKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// Row frames in the enclosing scroll view's viewport coordinate
/// space, merged up from every row while an ancestor has turned
/// reporting on through the `trackRowViewportReporting`
/// environment value. The track-list scaffold consumes them to
/// track which A–Z section is at the top of the window. Unlike
/// the selection frames above — content space, for hit-testing a
/// finger — these are viewport-relative: a row's frame slides up
/// and off the top edge as the list scrolls under it.
struct TrackRowViewportFramePreferenceKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// The name of the viewport coordinate space the track-list
/// scaffold establishes on its scroll view; rows reporting
/// viewport frames read their frames in it.
enum TrackRowViewportSpace {
    static let name = "kumone.trackRowViewport"
}

private struct TrackRowViewportReportingKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Turned on by the track-list scaffold around a list whose
    /// A–Z index strip is showing; the list's rows then report
    /// their viewport frames (see
    /// `TrackRowViewportFramePreferenceKey`).
    var trackRowViewportReporting: Bool {
        get { self[TrackRowViewportReportingKey.self] }
        set { self[TrackRowViewportReportingKey.self] = newValue }
    }
}

#if os(iOS)
/// The multi-select sweep's bridge to UIKit, hung on the
/// selecting stack as its background (the background fills the
/// stack's frame, so the bridge view's frame anchors the list's
/// coordinate space inside the scroll content). SwiftUI's
/// scroll view is UIKit-backed; walking the superview chain
/// from a view inside the content reaches it. The bridge:
///
/// - locates that enclosing `UIScrollView` and reports it —
///   together with the bridge view itself — through `onFind`,
///   which feeds the sweep's edge auto-scroller;
/// - installs ONE `UILongPressGestureRecognizer` on it, owned
///   by the coordinator. The recognizer merely observes plain
///   touches (`cancelsTouchesInView` is off, and a swipe moves
///   off the press or lifts before it lands), so scrolling
///   stays exactly stock; only when the press recognizes does
///   a sweep begin — the coordinator disables scrolling and
///   forwards the press's location, converted into the list's
///   coordinate space, through `onPressBegan` /
///   `onPressChanged`, and restores scrolling as it reports
///   `onPressEnded`.
///
/// The bridge is part of `selectionStack`, so it exists only
/// while selection mode is on: with selection off the scroll
/// view carries zero added recognizers, and dismantling the
/// bridge removes the recognizer again. `updateUIView`
/// re-points the coordinator at the latest closures on every
/// render, so a sweep in flight always acts on the current
/// tracks and selection.
private struct SweepScrollViewBridge: UIViewRepresentable {
    let onFind: (UIView, UIScrollView) -> Void
    let onPressBegan: (CGFloat) -> Void
    let onPressChanged: (CGFloat) -> Void
    let onPressEnded: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        context.coordinator.takeClosures(from: self)
        DispatchQueue.main.async { [weak view] in
            guard let view else { return }
            context.coordinator.attachIfPossible(from: view)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.takeClosures(from: self)
        context.coordinator.attachIfPossible(from: uiView)
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class Coordinator: NSObject {
        var onFind: ((UIView, UIScrollView) -> Void)?
        var onPressBegan: ((CGFloat) -> Void)?
        var onPressChanged: ((CGFloat) -> Void)?
        var onPressEnded: (() -> Void)?

        private weak var anchorView: UIView?
        private weak var scrollView: UIScrollView?
        private var recognizer: UILongPressGestureRecognizer?
        private var isSweeping = false

        func takeClosures(from bridge: SweepScrollViewBridge) {
            onFind = bridge.onFind
            onPressBegan = bridge.onPressBegan
            onPressChanged = bridge.onPressChanged
            onPressEnded = bridge.onPressEnded
        }

        /// Finds the enclosing scroll view from the bridge view
        /// and installs the press recognizer on it. Called when
        /// the bridge appears and on every update until it
        /// succeeds — the walk needs the view inside the
        /// hierarchy, which the first layout may not have
        /// finished yet; once attached it is a no-op.
        func attachIfPossible(from view: UIView) {
            anchorView = view
            if scrollView != nil, recognizer != nil { return }
            var ancestor = view.superview
            while let current = ancestor {
                if let found = current as? UIScrollView {
                    attach(to: found)
                    onFind?(view, found)
                    return
                }
                ancestor = current.superview
            }
        }

        private func attach(to found: UIScrollView) {
            detach()
            let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(handlePress(_:)))
            recognizer.minimumPressDuration = 0.3
            recognizer.cancelsTouchesInView = false
            found.addGestureRecognizer(recognizer)
            self.recognizer = recognizer
            scrollView = found
        }

        /// Removes the recognizer and restores scrolling,
        /// ending any sweep in flight. Runs when the bridge is
        /// dismantled (selection mode turned off).
        func detach() {
            if let recognizer, let scrollView {
                scrollView.removeGestureRecognizer(recognizer)
            }
            recognizer = nil
            if isSweeping {
                isSweeping = false
                scrollView?.isScrollEnabled = true
            }
            scrollView = nil
        }

        @objc private func handlePress(_ recognizer: UILongPressGestureRecognizer) {
            guard let scrollView, let anchorView else { return }
            // The recognizer reports in the scroll view's
            // content coordinates; the row frames live in the
            // stack's coordinate space, whose top in content
            // coordinates is the anchor view's converted origin.
            let stackTop = scrollView.convert(anchorView.bounds, from: anchorView).minY
            let y = recognizer.location(in: scrollView).y - stackTop
            switch recognizer.state {
            case .began:
                isSweeping = true
                scrollView.isScrollEnabled = false
                onPressBegan?(y)
            case .changed:
                if isSweeping { onPressChanged?(y) }
            case .ended, .cancelled:
                if isSweeping {
                    isSweeping = false
                    scrollView.isScrollEnabled = true
                    onPressEnded?()
                }
            default:
                break
            }
        }
    }
}

/// The drag-select sweep's edge auto-scroll driver. SwiftUI
/// gives the sweep no scroll-offset control, so this holds the
/// enclosing `UIScrollView` (located by
/// `SweepScrollViewBridge`) and, while a sweep is active, a
/// display link that steps the list's tick — which scrolls the
/// offset and re-applies the sweep as rows move under the
/// stationary finger.
private final class SweepAutoScroller: NSObject {
    weak var scrollView: UIScrollView?
    weak var anchorView: UIView?
    /// Called on every display-link step with the step's
    /// duration in seconds.
    var onTick: ((CGFloat) -> Void)?
    private var displayLink: CADisplayLink?

    func start() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        onTick?(CGFloat(link.duration))
    }

    deinit { displayLink?.invalidate() }
}
#endif

// MARK: - Add to playlist

struct AddToPlaylistSheet: View {
    let track: Track

    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""
    @State private var creating = false
    @State private var busyPlaylistID: Int?
    @State private var statusMessage: String?

    private var isBusy: Bool { creating || busyPlaylistID != nil }

    var body: some View {
        // The sheet keeps the app's light appearance of its own:
        // it is also presented from Now Playing, which forces a
        // dark scheme onto everything it presents, and with no
        // scheme of its own the sheet used to render pure black
        // from there. (No `presentationBackground` — that API is
        // iOS 16.4+ and this app targets iOS 16.0; the light
        // scheme pin plus the glass elements carry the look.)
        #if os(iOS)
        sheetContent
            .preferredColorScheme(.light)
        #else
        sheetContent
        #endif
    }

    @ViewBuilder
    private var sheetContent: some View {
        if account.isGuestMode {
            guestBody
        } else {
            accountBody
        }
    }

    private var guestBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("收藏到歌单")
                .font(.headline)
                .padding(16)
            Divider().opacity(0.4)
            if account.localPlaylists.isEmpty {
                EmptyStateView(icon: "music.note.list", title: "还没有创建歌单")
                    .frame(height: 200)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(account.localPlaylists) { playlist in
                            Button {
                                addLocal(to: playlist)
                            } label: {
                                HStack(spacing: 10) {
                                    CachedAsyncImage(url: playlist.coverURL?.resizedImageURL(80), animated: false)
                                        .frame(width: 36, height: 36)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.name)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text("\(playlist.trackCount) 首")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .compatGlass(interactive: true, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.interactiveRow)
                            .noFocusRing()
                        }
                    }
                    .padding(8)
                }
                .frame(height: 280)
            }
            Divider().opacity(0.4)
            HStack(spacing: 10) {
                TextField("新建歌单", text: $newName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .compatGlass(in: Capsule())
                Button("创建并收藏") {
                    createLocalAndAdd()
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .compatGlass(interactive: true, in: Capsule())
                .buttonStyle(.plain)
                .opacity(newName.trimmingCharacters(in: .whitespaces).isEmpty || isBusy ? 0.45 : 1)
                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty || isBusy)
            }
            .padding(12)
        }
        .frame(width: 340)
    }

    private func addLocal(to playlist: LocalPlaylist) {
        let added = account.addTrack(track, toLocalPlaylist: playlist.id)
        dismiss()
        ToastCenter.shared.show(added
            ? String(localized: "已收藏到「\(playlist.name)」")
            : String(localized: "歌单中已有此歌曲"))
    }

    private func createLocalAndAdd() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let playlist = account.createLocalPlaylist(name: name)
        account.addTrack(track, toLocalPlaylist: playlist.id)
        dismiss()
        ToastCenter.shared.show(String(localized: "已收藏到「\(name)」"))
    }

    private var accountBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("收藏到歌单")
                .font(.headline)
                .padding(16)
            if let statusMessage {
                Text(statusMessage)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .accessibilityIdentifier("addToPlaylistStatus")
            }
            Divider().opacity(0.4)
            if account.createdPlaylists.isEmpty {
                EmptyStateView(icon: "music.note.list", title: "还没有创建歌单")
                    .frame(height: 200)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(account.createdPlaylists) { playlist in
                            Button {
                                add(to: playlist)
                            } label: {
                                HStack(spacing: 10) {
                                    CachedAsyncImage(url: playlist.coverURL?.resizedImageURL(80), animated: false)
                                        .frame(width: 36, height: 36)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.name)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text("\(playlist.trackCount) 首")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if busyPlaylistID == playlist.id {
                                        ProgressView()
                                            .controlSize(.small)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .compatGlass(interactive: true, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.interactiveRow)
                            // The sheet hands first responder to this row on
                            // open, and macOS 27 draws its blue focus ring
                            // there before a key has been pressed (#97).
                            .noFocusRing()
                            .disabled(isBusy)
                        }
                    }
                    .padding(8)
                }
                .frame(height: 280)
            }
            Divider().opacity(0.4)
            HStack(spacing: 10) {
                TextField("新建歌单", text: $newName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .compatGlass(in: Capsule())
                Button("创建并收藏") {
                    createAndAdd()
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .compatGlass(interactive: true, in: Capsule())
                .buttonStyle(.plain)
                .opacity(newName.trimmingCharacters(in: .whitespaces).isEmpty || isBusy ? 0.45 : 1)
                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty || isBusy)
            }
            .padding(12)
        }
        .frame(width: 340)
    }

    private func add(to playlist: PlaylistSummary) {
        guard !isBusy else { return }
        statusMessage = nil
        busyPlaylistID = playlist.id
        Task {
            defer { busyPlaylistID = nil }
            do {
                try await MusicAPI.playlistTracks(op: "add", playlistID: playlist.id, trackIDs: [track.id])
                await finishSuccess(playlistName: playlist.name)
            } catch {
                await finishFailure(error)
            }
        }
    }

    private func createAndAdd() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !isBusy else { return }
        statusMessage = nil
        creating = true
        Task {
            defer { creating = false }
            do {
                if let id = try await MusicAPI.createPlaylist(name: name, isPrivate: false) {
                    try await MusicAPI.playlistTracks(op: "add", playlistID: id, trackIDs: [track.id])
                    await finishSuccess(playlistName: name)
                }
            } catch {
                await finishFailure(error)
            }
        }
    }

    @MainActor
    private func finishSuccess(playlistName: String) async {
        let message = String(localized: "已收藏到「\(playlistName)」")
        // Dismiss first so the toast is not trapped behind this sheet or the
        // Now Playing cover (see #182).
        dismiss()
        ToastCenter.shared.show(message)
        await account.refreshLibrary()
    }

    @MainActor
    private func finishFailure(_ error: Error) async {
        if PlaylistAddError.isAlreadyInPlaylist(error) {
            let message = String(localized: "歌单中已有此歌曲")
            dismiss()
            ToastCenter.shared.show(message)
            return
        }
        let message = error.localizedDescription
        statusMessage = message
        ToastCenter.shared.show(message)
    }
}

enum PlaylistAddError {
    /// NetEase (and mirrored clients) report an already-present track with a
    /// business code or a Chinese/English "already exists" message.
    static func isAlreadyInPlaylist(_ error: Error) -> Bool {
        if case MusicAPIError.business(_, let message) = error,
           let message, looksLikeDuplicate(message) {
            return true
        }
        return looksLikeDuplicate(error.localizedDescription)
    }

    private static func looksLikeDuplicate(_ text: String) -> Bool {
        let lowered = text.lowercased()
        return text.contains("重复")
            || text.contains("已存在")
            || text.contains("已在歌单")
            || lowered.contains("already")
            || lowered.contains("duplicate")
    }
}
