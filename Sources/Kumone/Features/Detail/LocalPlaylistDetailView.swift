import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// A playlist stored only on this device (see `LocalLibrary`). Same page
/// scaffold as the online detail view, but the tracks come from
/// `AccountStore`'s local library and every edit stays on the device —
/// no NetEase account is involved at any point.
///
/// The page shows `playlist.displayedTracks()`: the stored order, or
/// the persisted sort order as a view over it. Search filters that
/// display (order preserved); playback — row taps, 顺序播放 and
/// 随机播放 — follows what is on screen.
struct LocalPlaylistDetailView: View {
    let playlistID: Int

    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var chromeVisibility = ChromeVisibility.shared
    private let player = PlayerService.shared
    @State private var showRename = false
    @State private var renameText = ""
    @State private var showDeleteConfirm = false
    @State private var showImport = false
    @State private var showCoverEdit = false
    /// Cover-alert follow-ups: the alert's buttons set these to chain
    /// into the photo / file pickers once the alert has dismissed.
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var showFilePicker = false
    @State private var showReorder = false
    @State private var searchText = ""
    @State private var isSelecting = false
    @State private var selectedIDs: Set<Int> = []
    @State private var transferMode: PlaylistTransferMode?
    /// Measured width of the 顺序播放/随机播放 row, used to align the
    /// sort control's trailing edge with it (see `header`).
    @State private var buttonsRowWidth: CGFloat = 0

    private var playlist: LocalPlaylist? { account.localPlaylist(id: playlistID) }

    /// Sorted view of the stored tracks (the active sort order).
    private var displayedTracks: [Track] { playlist?.displayedTracks() ?? [] }

    /// The sorted view after the in-playlist search filter.
    private var visibleTracks: [Track] {
        guard let query = TrackSearch.query(searchText) else { return displayedTracks }
        return displayedTracks.filter { TrackSearch.matches($0, query: query) }
    }

    var body: some View {
        coverFilePicker(content: pageBody)
    }

    private var pageBody: some View {
        // No scroll bar on this list, and the A–Z strip centers in
        // the track-rows viewport: 195pt of header + pinned search
        // above; the bottom is the scroll frame's own edge (on iOS 26
        // the tab view's safe area already ends it above the mini
        // player — the 130 only serves the pre-26 floating chrome).
        TrackListScrollView(trackIDs: visibleTracks.map(\.id), pinnedAccessory: searchAccessory, indexOverlay: indexBar, hidesScrollIndicators: true, indexTopInset: 195, indexBottomInset: 130) {
            VStack(alignment: .leading, spacing: 20) {
                if let playlist {
                    // Apple's edit-mode pattern: entering multi-select
                    // collapses the page header (cover, meta, play
                    // buttons) away, leaving just the nav bar and the
                    // plain list; exiting brings it back.
                    if !isSelecting {
                        header(playlist)
                            .padding(.horizontal, Theme.Layout.contentInset)
                            .padding(.top, 16)
                            .transition(.opacity)
                    }
                    if playlist.tracks.isEmpty {
                        EmptyStateView(icon: "music.note.list", title: "歌单还是空的",
                                       subtitle: "在歌曲菜单里选「收藏到歌单…」添加，或用右上角菜单「导入歌单」批量导入")
                            .frame(minHeight: 300)
                    } else if visibleTracks.isEmpty {
                        EmptyStateView(icon: "magnifyingglass", title: "没有匹配的歌曲",
                                       subtitle: "换个关键词试试")
                            .frame(minHeight: 200)
                    }
                } else {
                    EmptyStateView(icon: "music.note.list", title: "歌单不存在")
                        .frame(minHeight: 300)
                }
            }
        } rows: { layout in
            if playlist != nil {
                TrackListView(
                    tracks: visibleTracks,
                    source: .playlist(playlistID),
                    removableFromPlaylistID: playlistID,
                    onRemoved: { account.removeTrack($0, fromLocalPlaylist: playlistID) },
                    selection: isSelecting ? $selectedIDs : nil,
                    layout: layout,
                    queue: displayedTracks
                )
                .padding(.horizontal, Theme.Layout.contentInset - 10)
            }
        } footer: {
            PlayerClearanceSpacer()
        }
        .animation(.easeInOut(duration: 0.25), value: isSelecting)
        .safeAreaInset(edge: .bottom) {
            if isSelecting { batchBar }
        }
        // Multi-select owns the bottom of the screen: the tab bar
        // and mini player hide (the iOS 26 accessory follows the tab
        // bar; the pre-26 custom chrome follows ChromeVisibility),
        // leaving only the floating action capsule. Playback itself
        // is untouched.
        .hidesTabBarWhenActive(isSelecting)
        .onChange(of: isSelecting) { selecting in
            chromeVisibility.isBottomChromeHidden = selecting
        }
        .onDisappear {
            chromeVisibility.isBottomChromeHidden = false
        }
        .navigationTitle(isSelecting ? "已选 \(selectedIDs.count) 首" : (playlist?.name ?? ""))
        .toolbar {
            if playlist != nil {
                if isSelecting {
                    ToolbarItem(placement: .primaryAction) {
                        Button("完成") { exitSelection() }
                            .fontWeight(.semibold)
                    }
                } else {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button {
                                showCoverEdit = true
                            } label: {
                                Label("编辑封面", systemImage: "pencil")
                            }
                            Button {
                                showImport = true
                            } label: {
                                Label("导入歌单", systemImage: "square.and.arrow.down")
                            }
                            Button {
                                renameText = playlist?.name ?? ""
                                showRename = true
                            } label: {
                                Label("重命名歌单", systemImage: "textformat")
                            }
                            Button {
                                isSelecting = true
                            } label: {
                                Label("多选管理", systemImage: "checklist")
                            }
                            Button(role: .destructive) {
                                showDeleteConfirm = true
                            } label: {
                                Label("删除歌单", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .foregroundStyle(.primary)
                        }
                        // The root window tints everything with the
                        // accent; a toolbar Menu renders its label from
                        // the tint, so pin this item's tint to the label
                        // color to keep the ellipsis black like the back
                        // chevron.
                        .tint(.primary)
                        .accessibilityLabel("更多")
                    }
                }
            }
        }
        .alert("重命名歌单", isPresented: $showRename) {
            TextField("歌单名称", text: $renameText)
            Button("保存") {
                let name = renameText.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                account.renameLocalPlaylist(id: playlistID, name: name)
            }
            Button("取消", role: .cancel) {}
        }
        .confirmationDialog("删除歌单", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                account.deleteLocalPlaylist(id: playlistID)
                ToastCenter.shared.show(String(localized: "歌单已删除"))
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后无法恢复")
        }
        // The cover editor is the system-native alert, exactly as
        // on 我喜欢的音乐： on iOS 26 it carries the native Liquid
        // Glass material and the native pop/spring animation. Its
        // buttons chain into the photo picker below and the file
        // picker in `coverFilePicker`.
        .alert("封面", isPresented: $showCoverEdit) {
            Button("从相册选择") { showPhotoPicker = true }
            Button("从文件选择") { showFilePicker = true }
            if playlist?.customCoverFileName != nil {
                Button("恢复默认封面") {
                    account.removeLocalPlaylistCover(id: playlistID)
                    ToastCenter.shared.show(String(localized: "已恢复为默认封面"))
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(playlist?.customCoverFileName != nil ? "当前：自定义封面" : "当前：默认封面")
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    applyCover(data)
                } else {
                    ToastCenter.shared.show(String(localized: "图片读取失败"))
                }
                photoItem = nil
            }
        }
        .sheet(isPresented: $showImport) {
            PlaylistImportView(target: .playlist(playlistID))
        }
        .sheet(item: $transferMode) { mode in
            PlaylistPickerSheet(mode: mode, source: .playlist(playlistID), tracks: selectedTracks) { message in
                exitSelection()
                ToastCenter.shared.show(message)
            }
        }
        .sheet(isPresented: $showReorder) {
            LocalPlaylistReorderView(target: .playlist(playlistID))
        }
        .onChange(of: playlist?.tracks.count) { _ in
            // Keep the selection honest when tracks leave by other paths.
            if isSelecting {
                selectedIDs.formIntersection(Set(displayedTracks.map(\.id)))
            }
        }
    }

    // MARK: Cover picking

    /// Presents the file picker the same way the liked collection's
    /// cover editor does: a real `UIDocumentPickerViewController` on
    /// iOS, `.fileImporter` on macOS.
    @ViewBuilder
    private func coverFilePicker<Content: View>(content: Content) -> some View {
        #if os(iOS)
        content.sheet(isPresented: $showFilePicker) {
            ImageDocumentPicker { url in
                if let data = try? Data(contentsOf: url) {
                    applyCover(data)
                } else {
                    ToastCenter.shared.show(String(localized: "图片读取失败"))
                }
            }
            .ignoresSafeArea()
        }
        #else
        content.fileImporter(isPresented: $showFilePicker, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result,
               let data = try? Data(contentsOf: url) {
                applyCover(data)
            } else if case .failure = result {
                ToastCenter.shared.show(String(localized: "图片读取失败"))
            }
        }
        #endif
    }

    private func applyCover(_ data: Data) {
        if account.setLocalPlaylistCover(id: playlistID, imageData: data) {
            ToastCenter.shared.show(String(localized: "封面已更新"))
        } else {
            ToastCenter.shared.show(String(localized: "这张图片无法使用"))
        }
    }

    // MARK: Sort

    private var sortMenu: some View {
        Menu {
            ForEach(LocalPlaylistSort.allCases, id: \.self) { option in
                Button {
                    account.setLocalPlaylistSort(id: playlistID, sort: option)
                } label: {
                    if playlist?.effectiveSort == option {
                        Label(option.title, systemImage: "checkmark")
                    } else {
                        Text(option.title)
                    }
                }
            }
            Divider()
            Button {
                showReorder = true
            } label: {
                Label("手动排序", systemImage: "line.3.horizontal")
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 10, weight: .semibold))
                Text(playlist?.effectiveSort.title ?? "")
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(Theme.accent)
        }
        .tint(Theme.accent)
        .accessibilityLabel("排序")
    }

    // MARK: Alphabet index

    /// The A–Z index bar for alphabetical sorts (title / artist /
    /// album), rendered by the scroll scaffold along the list's
    /// trailing edge; nil for every other sort, which hides the bar.
    private func indexBar(proxy: ScrollViewProxy, availableHeight: CGFloat) -> AnyView? {
        // No index strip while selecting (Apple hides it in edit mode).
        guard !isSelecting else { return nil }
        let sort = playlist?.effectiveSort ?? .defaultOrder
        guard let strip = AlphabetIndex.strip(for: sort) else { return nil }
        let tracks = visibleTracks
        return AnyView(
            AlphabetIndexBar(
                letters: strip,
                presentLetters: AlphabetIndex.presentLetters(in: tracks, sort: sort),
                availableHeight: availableHeight
            ) { letter in
                guard let target = AlphabetIndex.firstTrack(in: tracks, sort: sort, letter: letter) else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    proxy.scrollTo(target.id, anchor: .top)
                }
            }
            .padding(.trailing, 2)
        )
    }

    // MARK: Search

    /// The in-playlist search as a floating glass capsule: the scroll
    /// scaffold pins it between the header and the track list, where
    /// it hovers over the rows once they scroll underneath it.
    private var searchAccessory: AnyView? {
        guard !isSelecting, let playlist, !playlist.tracks.isEmpty else { return nil }
        return AnyView(
            searchField
                .padding(.horizontal, Theme.Layout.contentInset)
                .padding(.vertical, 8)
        )
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .font(.system(size: 13))
            TextField("搜索歌单内歌曲", text: $searchText)
                .font(.system(size: 14))
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .compatGlass(in: Capsule())
        // Apple's floating bars sit on a whisper of a shadow — just
        // enough to lift the capsule off rows scrolling underneath.
        .shadow(color: .black.opacity(0.08), radius: 6, y: 1)
    }

    // MARK: Multi-select

    /// The selected tracks in collection order, for move/copy.
    private var selectedTracks: [Track] {
        displayedTracks.filter { selectedIDs.contains($0.id) }
    }

    /// The bottom action bar as a floating Liquid Glass capsule —
    /// the same glass treatment and whisper shadow as the pinned
    /// search capsule above, floating with side margins where the
    /// (now hidden) tab bar and mini player sat: four evenly spaced
    /// icon-and-label actions; everything but 全选 waits for a
    /// non-empty selection.
    private var batchBar: some View {
        HStack(spacing: 0) {
            batchAction(
                title: selectedIDs.count == visibleTracks.count && !visibleTracks.isEmpty
                    ? "取消全选" : "全选",
                systemImage: "checkmark.circle"
            ) {
                if selectedIDs.count == visibleTracks.count {
                    selectedIDs.removeAll()
                } else {
                    selectedIDs = Set(visibleTracks.map(\.id))
                }
            }
            Spacer()
            batchAction(title: "移动", systemImage: "folder", isEnabled: !selectedIDs.isEmpty) {
                transferMode = .move
            }
            Spacer()
            batchAction(title: "复制", systemImage: "doc.on.doc", isEnabled: !selectedIDs.isEmpty) {
                transferMode = .copy
            }
            Spacer()
            batchAction(title: "移出歌单", systemImage: "trash", isEnabled: !selectedIDs.isEmpty, isDestructive: true) {
                let count = selectedIDs.count
                account.removeTracks(withIDs: selectedIDs, fromLocalPlaylist: playlistID)
                ToastCenter.shared.show(String(localized: "已移出 \(count) 首"))
                exitSelection()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .compatGlass(in: Capsule())
        // Apple's floating bars sit on a whisper of a shadow — just
        // enough to lift the capsule off rows scrolling underneath.
        .shadow(color: .black.opacity(0.08), radius: 6, y: 1)
        .padding(.horizontal, Theme.Layout.contentInset)
        .padding(.vertical, 8)
    }

    private func batchAction(title: String, systemImage: String, isEnabled: Bool = true,
                             isDestructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: systemImage)
                    .font(.system(size: 17))
                Text(title)
                    .font(.system(size: 10.5))
                    .lineLimit(1)
            }
            .frame(minWidth: 56)
            .foregroundStyle(isDestructive ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }

    private func exitSelection() {
        isSelecting = false
        selectedIDs.removeAll()
    }

    // MARK: Header

    private func header(_ playlist: LocalPlaylist) -> some View {
        HStack(spacing: 16) {
            cover
                .frame(width: 104, height: 104)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                Text(playlist.name)
                    .font(.system(size: 20, weight: .bold))
                    .lineLimit(2)
                HStack(spacing: 8) {
                    Text("\(playlist.trackCount) 首 · 本地歌单")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    sortMenu
                }
                // Pinned to the buttons row's measured width so the sort
                // control's trailing edge sits on the same vertical line
                // as 随机播放's, instead of stretching to the full column.
                .frame(width: buttonsRowWidth > 0 ? buttonsRowWidth : nil, alignment: .leading)
                HStack(spacing: 10) {
                    Button {
                        player.play(tracks: visibleTracks, source: .playlist(playlistID))
                    } label: {
                        Label("顺序播放", systemImage: "play.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Theme.accentGradient, in: Capsule())
                    }
                    .buttonStyle(.pressable)
                    Button {
                        playShuffled()
                    } label: {
                        Label("随机播放", systemImage: "shuffle")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Color.secondary.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.pressable)
                }
                .disabled(visibleTracks.isEmpty)
                .padding(.top, 2)
                .background {
                    GeometryReader { proxy in
                        Color.clear
                            .preference(key: PlaylistButtonsRowWidthKey.self, value: proxy.size.width)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .onPreferenceChange(PlaylistButtonsRowWidthKey.self) { buttonsRowWidth = $0 }
    }

    /// The header cover, mirroring 我喜欢的音乐's: the custom cover
    /// or the first track's artwork when the playlist has one, and
    /// the same placeholder tile (glyph on the accent wash) when it
    /// has none.
    @ViewBuilder
    private var cover: some View {
        if let coverURL = playlist?.coverURL {
            CachedAsyncImage(url: coverURL.resizedImageURL(240), animated: false)
                .frame(width: 104, height: 104)
                .background(Color.secondary.opacity(0.12))
        } else {
            Image(systemName: "music.note")
                .font(.system(size: 40))
                .foregroundStyle(Theme.accent)
                .frame(width: 104, height: 104)
                .background(Theme.accent.opacity(0.12))
        }
    }

    /// 随机播放 rides the player's own shuffle machinery: turn shuffle
    /// on (the NowPlaying shuffle button lights up too), then hand the
    /// player the displayed order with a random start — its reshuffle
    /// does the rest. 顺序播放 above never touches the shuffle state.
    private func playShuffled() {
        let tracks = visibleTracks
        guard !tracks.isEmpty else { return }
        if !player.shuffleEnabled { player.toggleShuffle() }
        player.play(tracks: tracks, source: .playlist(playlistID),
                    startAt: tracks.randomElement())
    }
}

/// Width of the header's play-buttons row, reported up so the metadata
/// row (and its trailing sort control) can match it exactly.
private struct PlaylistButtonsRowWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
