import SwiftUI

/// The guest-mode counterpart of the account's 我喜欢的音乐 playlist:
/// favorites kept in the on-device library (see `LocalLibrary`), shown
/// when there is no NetEase session.
///
/// The page offers the same feature set as a local playlist's detail
/// page — sorting, in-list search, multi-select, playlist import,
/// shuffle play and a custom cover — over the liked collection. Only
/// the name is fixed （我喜欢的音乐） and the collection itself cannot
/// be deleted; removing songs here un-likes them.
///
/// The page shows `account.localLikedDisplayedTracks`: the stored
/// order, or the persisted sort order as a view over it. Search
/// filters that display (order preserved); playback — row taps,
/// 顺序播放 and 随机播放 — follows what is on screen.
struct LocalLikedSongsView: View {
    @EnvironmentObject private var account: AccountStore
    private let player = PlayerService.shared
    @State private var showImport = false
    @State private var showEdit = false
    @State private var showReorder = false
    @State private var searchText = ""
    @State private var isSelecting = false
    @State private var selectedIDs: Set<Int> = []
    /// Measured width of the 顺序播放/随机播放 row, used to align the
    /// sort control's trailing edge with it (see `header`).
    @State private var buttonsRowWidth: CGFloat = 0

    /// Sorted view of the stored liked tracks (the active sort order).
    private var displayedTracks: [Track] { account.localLikedDisplayedTracks }

    /// The sorted view after the in-list search filter.
    private var visibleTracks: [Track] {
        guard let query = TrackSearch.query(searchText) else { return displayedTracks }
        return displayedTracks.filter { TrackSearch.matches($0, query: query) }
    }

    var body: some View {
        TrackListScrollView(trackIDs: visibleTracks.map(\.id), pinnedAccessory: searchAccessory, indexOverlay: indexBar) {
            VStack(alignment: .leading, spacing: 20) {
                header
                    .padding(.horizontal, Theme.Layout.contentInset)
                    .padding(.top, 16)
                if account.localLikedTracks.isEmpty {
                    EmptyStateView(icon: "heart", title: "还没有喜欢的歌曲",
                                   subtitle: "点歌曲旁的红心即可收藏，不需要登录")
                        .frame(minHeight: 300)
                } else if visibleTracks.isEmpty {
                    EmptyStateView(icon: "magnifyingglass", title: "没有匹配的歌曲",
                                   subtitle: "换个关键词试试")
                        .frame(minHeight: 200)
                }
            }
        } rows: { layout in
            TrackListView(
                tracks: visibleTracks,
                source: .none,
                selection: isSelecting ? $selectedIDs : nil,
                layout: layout,
                queue: displayedTracks
            )
            .padding(.horizontal, Theme.Layout.contentInset - 10)
        } footer: {
            PlayerClearanceSpacer()
        }
        .safeAreaInset(edge: .bottom) {
            if isSelecting { batchBar }
        }
        .navigationTitle(isSelecting ? "已选 \(selectedIDs.count) 首" : "我喜欢的音乐")
        .toolbar {
            if isSelecting {
                ToolbarItem(placement: .primaryAction) {
                    Button("完成") { exitSelection() }
                        .fontWeight(.semibold)
                }
            } else {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            showEdit = true
                        } label: {
                            Label("编辑封面", systemImage: "pencil")
                        }
                        Button {
                            isSelecting = true
                        } label: {
                            Label("多选管理", systemImage: "checklist")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundStyle(.primary)
                    }
                    // The root window tints everything with the accent;
                    // a toolbar Menu renders its label from the tint, so
                    // pin this item's tint to the label color to keep the
                    // ellipsis black like the back chevron.
                    .tint(.primary)
                    .accessibilityLabel("更多")
                }
            }
        }
        .overlay {
            if showEdit {
                LocalLikedCoverEditView(isPresented: $showEdit)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(1)
            }
        }
        .animation(.easeOut(duration: 0.2), value: showEdit)
        .sheet(isPresented: $showReorder) {
            LocalPlaylistReorderView(target: .likedSongs)
        }
        .onChange(of: account.localLikedTracks.count) { _ in
            // Keep the selection honest when tracks leave by other paths.
            if isSelecting {
                selectedIDs.formIntersection(Set(displayedTracks.map(\.id)))
            }
        }
    }

    // MARK: Sort

    private var sortMenu: some View {
        Menu {
            ForEach(LocalPlaylistSort.allCases, id: \.self) { option in
                Button {
                    account.setLocalLikedSort(option)
                } label: {
                    if account.localLikedEffectiveSort == option {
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
                Text(account.localLikedEffectiveSort.title)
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
    private func indexBar(proxy: ScrollViewProxy) -> AnyView? {
        let sort = account.localLikedEffectiveSort
        guard let strip = AlphabetIndex.strip(for: sort) else { return nil }
        let tracks = visibleTracks
        return AnyView(
            AlphabetIndexBar(
                letters: strip,
                presentLetters: AlphabetIndex.presentLetters(in: tracks, sort: sort)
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

    /// The in-list search as a floating glass capsule: the scroll
    /// scaffold pins it between the header and the track list, where
    /// it hovers over the rows once they scroll underneath it.
    private var searchAccessory: AnyView? {
        guard !account.localLikedTracks.isEmpty else { return nil }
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

    private var batchBar: some View {
        HStack(spacing: 16) {
            Button(selectedIDs.count == visibleTracks.count && !visibleTracks.isEmpty
                   ? "取消全选" : "全选") {
                if selectedIDs.count == visibleTracks.count {
                    selectedIDs.removeAll()
                } else {
                    selectedIDs = Set(visibleTracks.map(\.id))
                }
            }
            .font(.system(size: 14))
            Spacer()
            Button("移出收藏", role: .destructive) {
                let count = selectedIDs.count
                account.removeLocalLikedTracks(withIDs: selectedIDs)
                ToastCenter.shared.show(String(localized: "已移出 \(count) 首"))
                exitSelection()
            }
            .font(.system(size: 14, weight: .semibold))
            .disabled(selectedIDs.isEmpty)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private func exitSelection() {
        isSelecting = false
        selectedIDs.removeAll()
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 16) {
            cover
                .frame(width: 104, height: 104)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                Text("我喜欢的音乐")
                    .font(.system(size: 20, weight: .bold))
                HStack(spacing: 8) {
                    Text("\(account.localLikedTracks.count) 首 · 本地收藏")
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
                        player.play(tracks: visibleTracks, source: .none)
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
                            .preference(key: LikedButtonsRowWidthKey.self, value: proxy.size.width)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .onPreferenceChange(LikedButtonsRowWidthKey.self) { buttonsRowWidth = $0 }
    }

    @ViewBuilder
    private var cover: some View {
        if let coverURL = account.localLikedCoverURL {
            CachedAsyncImage(url: coverURL.resizedImageURL(240), animated: false)
                .frame(width: 104, height: 104)
                .background(Color.secondary.opacity(0.12))
        } else {
            Image(systemName: "heart.fill")
                .font(.system(size: 40))
                .foregroundStyle(Theme.accent)
                .frame(width: 104, height: 104)
                .background(Theme.accent.opacity(0.12))
        }
    }

    /// 随机播放 rides the player's own shuffle machinery, exactly as
    /// on the playlist page: turn shuffle on, then hand the player
    /// the displayed order with a random start. 顺序播放 above never
    /// touches the shuffle state.
    private func playShuffled() {
        let tracks = visibleTracks
        guard !tracks.isEmpty else { return }
        if !player.shuffleEnabled { player.toggleShuffle() }
        player.play(tracks: tracks, source: .none,
                    startAt: tracks.randomElement())
    }
}

/// Width of the header's play-buttons row, reported up so the metadata
/// row (and its trailing sort control) can match it exactly.
private struct LikedButtonsRowWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
