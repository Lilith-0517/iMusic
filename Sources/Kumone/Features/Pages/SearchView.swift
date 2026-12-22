import SwiftUI

@MainActor
final class SearchViewModel: ObservableObject {
    enum Tab: String, CaseIterable, Identifiable {
        case all = "综合"
        case songs = "单曲"
        case artists = "歌手"
        case albums = "专辑"
        case playlists = "歌单"

        var id: String { rawValue }
    }

    var query: String
    @Published var tab: Tab = .all
    /// Which platform to search. Non-NetEase platforms only offer songs;
    /// their results play through the LX engine / unblock providers.
    @Published var platform: TrackPlatform = .netease
    @Published var songs: [Track] = []
    /// Set when a platform search request itself failed (as opposed to
    /// succeeding with no matches), so the UI can show a failure state
    /// instead of claiming there were no results.
    @Published var searchFailed = false
    @Published var artists: [ArtistSummary] = []
    @Published var albums: [AlbumSummary] = []
    @Published var playlists: [PlaylistSummary] = []
    @Published var loadedTabs: Set<Tab> = []
    @Published private var loadingTabs: Set<Tab> = []
    /// Bumped on every query change so responses to an older query are dropped.
    private var generation = 0

    var isLoading: Bool { !loadingTabs.isEmpty }

    init(query: String) {
        self.query = query
    }

    func setQuery(_ newQuery: String) {
        guard newQuery != query else { return }
        query = newQuery
        resetResults()
    }

    func setPlatform(_ newPlatform: TrackPlatform) {
        guard newPlatform != platform else { return }
        platform = newPlatform
        resetResults()
    }

    private func resetResults() {
        generation &+= 1
        loadedTabs.removeAll()
        loadingTabs.removeAll()
        searchFailed = false
        songs = []
        artists = []
        albums = []
        playlists = []
    }

    func load(tab: Tab) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard !loadedTabs.contains(tab) else { return }
        let requestGeneration = generation
        loadedTabs.insert(tab)
        loadingTabs.insert(tab)
        defer {
            if generation == requestGeneration { loadingTabs.remove(tab) }
        }

        // A failed request leaves the tab unloaded so submitting again retries
        // instead of keeping an empty result for this query.
        if platform != .netease {
            do {
                let result = try await PlatformSearchService.searchSongs(
                    platform: platform, keywords: trimmed, limit: tab == .songs ? 100 : 30)
                guard generation == requestGeneration else { return }
                songs = result
                searchFailed = false
            } catch {
                guard generation == requestGeneration else { return }
                searchFailed = true
                loadedTabs.remove(tab)
            }
            return
        }
        switch tab {
        case .all:
            async let songsTask = try? MusicAPI.search(trimmed, type: .songs, limit: 12)
            async let artistsTask = try? MusicAPI.search(trimmed, type: .artists, limit: 10)
            async let albumsTask = try? MusicAPI.search(trimmed, type: .albums, limit: 10)
            async let playlistsTask = try? MusicAPI.search(trimmed, type: .playlists, limit: 10)
            let (songResult, artistResult, albumResult, playlistResult) =
                await (songsTask, artistsTask, albumsTask, playlistsTask)
            guard generation == requestGeneration else { return }
            songs = songResult?.songs ?? []
            artists = artistResult?.artists ?? []
            albums = albumResult?.albums ?? []
            playlists = playlistResult?.playlists ?? []
            if songResult == nil || artistResult == nil || albumResult == nil || playlistResult == nil {
                loadedTabs.remove(tab)
            }
        case .songs:
            let result = try? await MusicAPI.search(trimmed, type: .songs, limit: 100)
            guard generation == requestGeneration else { return }
            if let result { songs = result.songs ?? songs } else { loadedTabs.remove(tab) }
        case .artists:
            let result = try? await MusicAPI.search(trimmed, type: .artists, limit: 50)
            guard generation == requestGeneration else { return }
            if let result { artists = result.artists ?? artists } else { loadedTabs.remove(tab) }
        case .albums:
            let result = try? await MusicAPI.search(trimmed, type: .albums, limit: 50)
            guard generation == requestGeneration else { return }
            if let result { albums = result.albums ?? albums } else { loadedTabs.remove(tab) }
        case .playlists:
            let result = try? await MusicAPI.search(trimmed, type: .playlists, limit: 50)
            guard generation == requestGeneration else { return }
            if let result { playlists = result.playlists ?? playlists } else { loadedTabs.remove(tab) }
        }
    }
}

struct SearchView: View {
    @StateObject private var model: SearchViewModel
    /// Observed so a 主题色 change re-renders the tab tree (see HomeView).
    @ObservedObject private var themeStore = AppThemeStore.shared
    @ObservedObject private var localUploads = LocalUploadStore.shared
    @State private var searchText: String = ""

    init(query: String) {
        _model = StateObject(wrappedValue: SearchViewModel(query: query))
        _searchText = State(initialValue: query)
    }

    var body: some View {
        searchContent
        #if os(iOS)
        // iPad enters SearchView from the sidebar, where the desktop window
        // toolbar search field is unavailable. On macOS, MainWindow owns the
        // only search field and navigates here with its submitted query.
        // Keep the field pinned under the title. The default drawer collapses
        // until the page scrolls, and the empty search page has nothing to
        // scroll, so the field stayed hidden on the iPhone Search tab.
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "搜索歌曲、歌手、专辑、歌单"
        )
        .onSubmit(of: .search) {
            model.setQuery(searchText)
            Task { await model.load(tab: model.tab) }
        }
        .onChange(of: searchText) { newValue in
            model.setQuery(newValue)
            Task {
                try? await Task.sleep(nanoseconds: 400_000_000)
                if searchText == newValue {
                    await model.load(tab: model.tab)
                }
            }
        }
        #endif
        .navigationTitle(searchText.isEmpty ? "搜索" : String(localized: "搜索：\(searchText)"))
        .task(id: model.tab) {
            await model.load(tab: model.tab)
        }
    }

    @ViewBuilder
    private var searchContent: some View {
        #if os(macOS)
        if model.tab == .songs, !searchText.trimmingCharacters(in: .whitespaces).isEmpty {
            TrackListScrollView(trackIDs: model.songs.map(\.id)) {
                VStack(spacing: 20) {
                    tabPicker
                    if model.isLoading && currentEmpty {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                    }
                }
            } rows: { layout in
                TrackListView(tracks: model.songs, layout: layout)
                    .padding(.horizontal, Theme.Layout.contentInset - 10)
            } footer: {
                PlayerClearanceSpacer()
            }
        } else {
            mixedResults.clipped()
        }
        #else
        mixedResults
        #endif
    }

    private var mixedResults: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                    tabPicker

                    if model.isLoading && currentEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 300)
                    } else {
                        localUploadResults
                        tabContent
                    }
                } else {
                    #if os(iOS)
                    SearchBrowseSection()
                    #else
                    emptySearchPrompt
                    #endif
                }
                PlayerClearanceSpacer()
            }
        }
        .background(Platform.windowBackgroundColor)
        .softTopScrollEdge()
    }

    /// Imported files matching the query, above the platform
    /// results — a song the user uploaded themselves should be
    /// findable from the same search box.
    @ViewBuilder
    private var localUploadResults: some View {
        let matches = localUploads.search(searchText)
        if !matches.isEmpty, model.platform == .netease, (model.tab == .all || model.tab == .songs) {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "本地上传")
                    .padding(.horizontal, Theme.Layout.contentInset)
                TrackListView(tracks: matches)
                    .padding(.horizontal, Theme.Layout.contentInset - 10)
            }
        }
    }

    private var tabPicker: some View {
        VStack(spacing: 10) {
            Picker("", selection: Binding(
                get: { model.platform },
                set: { newPlatform in
                    model.setPlatform(newPlatform)
                    Task { await model.load(tab: model.tab) }
                }
            )) {
                ForEach(TrackPlatform.allCases.filter { $0 != .local }, id: \.self) { platform in
                    Text(platform.displayName).tag(platform)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if model.platform == .netease {
                Picker("", selection: $model.tab) {
                    ForEach(SearchViewModel.Tab.allCases) { tab in
                        Text(LocalizedStringKey(tab.rawValue)).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
        .padding(.horizontal, Theme.Layout.contentInset)
        .padding(.top, 12)
    }

    private var emptySearchPrompt: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(.tertiary)
                .padding(.top, 60)
            Text("探索海量华语流行与经典音乐")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("输入歌曲名称、歌手名或歌单关键字开始搜索")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
    }

    private var currentEmpty: Bool {
        if model.platform != .netease { return model.songs.isEmpty }
        switch model.tab {
        case .all: return model.songs.isEmpty && model.artists.isEmpty
        case .songs: return model.songs.isEmpty
        case .artists: return model.artists.isEmpty
        case .albums: return model.albums.isEmpty
        case .playlists: return model.playlists.isEmpty
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        if model.platform != .netease {
            if model.songs.isEmpty, model.searchFailed {
                VStack(spacing: 14) {
                    EmptyStateView(
                        icon: "wifi.exclamationmark",
                        title: "搜索失败",
                        subtitle: "服务器没有返回结果，可能被临时限流，请稍后重试"
                    )
                    Button {
                        Task { await model.load(tab: model.tab) }
                    } label: {
                        Text("重试")
                    }
                    .buttonStyle(.bordered)
                }
                .frame(minHeight: 300)
            } else if model.songs.isEmpty {
                EmptyStateView(icon: "magnifyingglass", title: "没有找到相关结果")
                    .frame(minHeight: 300)
            } else {
                TrackListView(tracks: model.songs)
                    .padding(.horizontal, Theme.Layout.contentInset - 10)
            }
        } else {
        switch model.tab {
        case .all:
            if !model.songs.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "单曲") {
                        model.tab = .songs
                    }
                    .padding(.horizontal, Theme.Layout.contentInset)
                    TrackListView(tracks: Array(model.songs.prefix(6)))
                        .padding(.horizontal, Theme.Layout.contentInset - 10)
                }
            }
            if !model.artists.isEmpty {
                Shelf(title: "歌手", seeAll: { model.tab = .artists }) {
                    artistCards(model.artists.prefix(8))
                }
            }
            if !model.albums.isEmpty {
                Shelf(title: "专辑", seeAll: { model.tab = .albums }) {
                    albumCards(model.albums.prefix(8))
                }
            }
            if !model.playlists.isEmpty {
                Shelf(title: "歌单", seeAll: { model.tab = .playlists }) {
                    playlistCards(model.playlists.prefix(8))
                }
            }
            if currentEmpty, !model.isLoading {
                EmptyStateView(icon: "magnifyingglass", title: "没有找到相关结果")
                    .frame(minHeight: 300)
            }
        case .songs:
            TrackListView(tracks: model.songs)
                .padding(.horizontal, Theme.Layout.contentInset - 10)
        case .artists:
            CardGrid(minWidth: 140) {
                artistCards(model.artists)
            }
            .padding(.horizontal, Theme.Layout.contentInset)
        case .albums:
            CardGrid {
                albumCards(model.albums)
            }
            .padding(.horizontal, Theme.Layout.contentInset)
        case .playlists:
            CardGrid {
                playlistCards(model.playlists)
            }
            .padding(.horizontal, Theme.Layout.contentInset)
        }
        }
    }

    private func artistCards(_ items: some Collection<ArtistSummary>) -> some View {
        ForEach(Array(items)) { artist in
            NavigationLink {
                ArtistDetailView(artistID: artist.id)
            } label: {
                VStack(spacing: 10) {
                    CachedAsyncImage(url: artist.picUrl?.resizedImageURL(256))
                        .frame(width: 128, height: 128)
                        .clipShape(Circle())
                    Text(artist.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                .frame(width: 140)
            }
            .buttonStyle(.plain)
        }
    }

    private func albumCards(_ items: some Collection<AlbumSummary>) -> some View {
        ForEach(Array(items)) { album in
            NavigationLink {
                AlbumDetailView(albumID: album.id)
            } label: {
                CoverCardBody(
                    coverURL: album.picUrl?.resizedImageURL(384),
                    title: album.name,
                    subtitle: album.artistName
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func playlistCards(_ items: some Collection<PlaylistSummary>) -> some View {
        ForEach(Array(items)) { playlist in
            NavigationLink {
                PlaylistDetailView(playlistID: playlist.id)
            } label: {
                CoverCardBody(
                    coverURL: playlist.coverURL?.resizedImageURL(384),
                    title: playlist.name,
                    playCount: playlist.playCount
                )
            }
            .buttonStyle(.plain)
        }
    }
}

#if os(iOS)
/// Empty-state browse surface on iPhone Search tab: folds the former
/// 「精选」 categories and toplists directly into Search.
private struct SearchBrowseSection: View {
    @StateObject private var model = ExploreViewModel.shared
    @EnvironmentObject private var player: PlayerService
    @ObservedObject private var themeStore = AppThemeStore.shared

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("浏览分类")
                    .font(.system(size: 20, weight: .bold))
                Spacer()
                NavigationLink(value: Destination.toplists) {
                    Text("全部排行榜")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(.horizontal, Theme.Layout.contentInset)
            .padding(.top, 4)

            categoryChips

            if model.selectedCategory == "排行榜" {
                ToplistGrid(toplists: model.toplists)
                    .padding(.horizontal, Theme.Layout.contentInset)
            } else {
                CardGrid {
                    ForEach(Array(model.playlists.enumerated()), id: \.element.id) { index, playlist in
                        NavigationLink(value: Destination.playlist(playlist.id)) {
                            CoverCardBody(
                                coverURL: playlist.coverURL?.resizedImageURL(384),
                                title: playlist.name,
                                playCount: playlist.playCount
                            ) {
                                playPlaylist(playlist.id)
                            }
                        }
                        .buttonStyle(.plain)
                        .staggeredAppearance(index: index % 10, id: "search-browse-\(playlist.id)")
                    }
                }
                .padding(.horizontal, Theme.Layout.contentInset)

                if model.isLoading {
                    HStack {
                        Spacer()
                        ProgressView().controlSize(.small)
                        Spacer()
                    }
                    .padding(.vertical, 16)
                } else if model.hasMore {
                    Color.clear
                        .frame(height: 1)
                        .onAppear {
                            Task { await model.loadMore() }
                        }
                }
            }
        }
        .task {
            if model.playlists.isEmpty, model.toplists.isEmpty {
                await model.loadMore()
            }
        }
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Spacer().frame(width: Theme.Layout.contentInset - 8)
                ForEach(ExploreViewModel.categories, id: \.self) { category in
                    Button {
                        model.select(category)
                    } label: {
                        Text(LocalizedStringKey(category))
                    }
                    .buttonStyle(.chip(isSelected: model.selectedCategory == category))
                }
                Spacer().frame(width: Theme.Layout.contentInset - 8)
            }
            .padding(.vertical, 2)
        }
        .shelfEdgeClip()
    }

    private func playPlaylist(_ id: Int) {
        Task {
            guard let detail = try? await MusicAPI.playlistDetail(id: id) else { return }
            var tracks = detail.playlist.tracks
            if tracks.isEmpty {
                let ids = detail.playlist.trackIds.map(\.id)
                tracks = (try? await MusicAPI.songDetails(ids: Array(ids.prefix(500))))?.songs ?? []
            }
            player.play(
                tracks: tracks,
                source: .playlist(id),
                context: .playlist(id: id, name: detail.playlist.name)
            )
        }
    }
}
#endif
