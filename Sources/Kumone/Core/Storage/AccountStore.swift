import Combine
import Foundation

/// Login state and the user's library: profile, liked track IDs, playlists.
@MainActor
final class AccountStore: ObservableObject {
    static let shared = AccountStore()

    @Published var profile: UserProfile?
    @Published var likedTrackIDs: Set<Int> = []
    @Published var userPlaylists: [PlaylistSummary] = []
    @Published var likedAlbums: [AlbumSummary] = []
    @Published var likedArtists: [ArtistSummary] = []
    @Published var isBootstrapped = false

    /// The on-device library (local playlists + favorites), available with
    /// no account at all. See `LocalLibrary.swift`.
    @Published var localPlaylists: [LocalPlaylist] = []
    @Published var localLikedTracks: [Track] = []
    /// 我喜欢的音乐's display state (see `LocalLibraryData`): published
    /// mirrors of the values persisted in the library file.
    @Published var localLikedSortOrder: LocalPlaylistSort?
    @Published var localLikedCustomCoverFileName: String?
    private var localLibrary = LocalLibraryData()

    var isLoggedIn: Bool { MusicClient.shared.isLoggedIn && profile != nil }
    var hasAuthCookie: Bool { MusicClient.shared.isLoggedIn }
    /// No NetEase session at all: the local library is the library.
    var isGuestMode: Bool { !hasAuthCookie }
    var localLikedTrackIDs: Set<Int> { Set(localLikedTracks.map(\.id)) }

    static func isLocalPlaylistID(_ id: Int) -> Bool { id < 0 }
    func localPlaylist(id: Int) -> LocalPlaylist? { localPlaylists.first { $0.id == id } }
    var authenticatedAccountID: Int? {
        guard isLoggedIn, profileBinding == MusicClient.shared.authenticationFingerprint else { return nil }
        return profile?.userId
    }
    var vipType: Int { profile?.vipType ?? 0 }
    var offlineScope: String? {
        guard hasAuthCookie else { return "guest" }
        guard profileBinding == MusicClient.shared.authenticationFingerprint else { return nil }
        return profile.map { Upstream.accountScope(userID: $0.userId) }
    }
    private var profileBinding: String?
    private var bootstrapGeneration = 0
    private var playlistSyncTask: Task<Void, Never>?
    private var playlistSyncID = UUID()
    private var networkObserver: AnyCancellable?

    var likedSongsPlaylist: PlaylistSummary? {
        userPlaylists.first(where: \.isLikedSongsList) ?? userPlaylists.first
    }

    var createdPlaylists: [PlaylistSummary] {
        guard let uid = profile?.userId else { return [] }
        return userPlaylists.filter { $0.creator?.userId == uid && !$0.isLikedSongsList }
    }

    var subscribedPlaylists: [PlaylistSummary] {
        guard let uid = profile?.userId else { return [] }
        return userPlaylists.filter { $0.creator?.userId != uid }
    }

    private init() {
        localLibrary = LocalLibraryStorage.shared.load()
        localPlaylists = localLibrary.playlists
        localLikedTracks = localLibrary.likedTracks
        localLikedSortOrder = localLibrary.likedSortOrder
        localLikedCustomCoverFileName = localLibrary.likedCustomCoverFileName
        if let snapshot = AccountSnapshotStorage.shared.load(fingerprint: MusicClient.shared.authenticationFingerprint) {
            profile = snapshot.profile
            likedTrackIDs = snapshot.likedTrackIDs
            userPlaylists = snapshot.playlists
            profileBinding = snapshot.authenticationFingerprint
        }
    }

    /// Called at launch and after login succeeds.
    func bootstrap() async {
        observeLibraryNetwork()
        bootstrapGeneration += 1
        let generation = bootstrapGeneration
        defer { if generation == bootstrapGeneration { isBootstrapped = true } }
        guard hasAuthCookie else { applyProfile(nil, binding: nil); return }
        if profileBinding != MusicClient.shared.authenticationFingerprint { applyProfile(nil, binding: nil) }
        await refreshCookieIfNeeded()
        guard generation == bootstrapGeneration, let binding = MusicClient.shared.authenticationFingerprint else { return }
        if profileBinding != binding { applyProfile(nil, binding: nil) }
        do {
            let fetched = try await MusicAPI.userAccount()
            guard generation == bootstrapGeneration, binding == MusicClient.shared.authenticationFingerprint else { return }
            applyProfile(fetched, binding: binding)
            saveSnapshot()
        } catch {
            return
        }
        await refreshLibrary()
    }

    func refreshLibrary() async {
        guard let uid = profile?.userId else { return }
        async let playlists = try? MusicAPI.userPlaylists(uid: uid)
        async let liked = try? MusicAPI.likedTrackIDs(uid: uid)
        let (fetchedPlaylists, fetchedLiked) = await (playlists, liked)
        guard profile?.userId == uid, profileBinding == MusicClient.shared.authenticationFingerprint else { return }
        userPlaylists = fetchedPlaylists ?? userPlaylists
        if let ids = fetchedLiked { likedTrackIDs = Set(ids) }
        saveSnapshot()
        syncPlaylistContents()
    }

    private func observeLibraryNetwork() {
        guard networkObserver == nil else { return }
        networkObserver = DownloadManager.shared.$network.map(\.connected).removeDuplicates().dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] connected in
                guard let self else { return }
                if connected { Task { await self.refreshLibrary() } }
                else { self.cancelPlaylistSync() }
            }
    }

    private func cancelPlaylistSync() {
        playlistSyncID = UUID()
        playlistSyncTask?.cancel()
        playlistSyncTask = nil
    }

    private func syncPlaylistContents() {
        guard playlistSyncTask == nil, let scope = offlineScope, profile != nil else { return }
        let ticket = UUID()
        playlistSyncID = ticket
        let playlists = userPlaylists.sorted { $0.isLikedSongsList && !$1.isLikedSongsList }
        playlistSyncTask = Task(priority: .utility) { [weak self] in
            defer { if self?.playlistSyncID == ticket { self?.playlistSyncTask = nil } }
            for playlist in playlists {
                guard !Task.isCancelled, self?.offlineScope == scope else { return }
                let network = DownloadManager.shared.network
                guard !network.isKnown || network.connected else { return }
                let model = PlaylistContent(playlistID: playlist.id)
                await model.load(summary: playlist, background: true)
            }
        }
    }

    func refreshSublists() async {
        let scope = offlineScope
        async let albums = try? MusicAPI.likedAlbums()
        async let artists = try? MusicAPI.likedArtists()
        let (fetchedAlbums, fetchedArtists) = await (albums, artists)
        guard scope == offlineScope else { return }
        likedAlbums = fetchedAlbums ?? likedAlbums
        likedArtists = fetchedArtists ?? likedArtists
    }

    func isLiked(_ trackID: Int) -> Bool {
        // Locally liked tracks (guest favorites and imported files,
        // whose ids are negative hashes) count in every mode; the
        // account set only ever holds positive NetEase ids.
        if localLikedTrackIDs.contains(trackID) { return true }
        if isGuestMode { return false }
        return likedTrackIDs.contains(trackID)
    }

    /// Callers holding the `Track` itself use this, so a guest-mode favorite
    /// can be stored in full without a metadata round-trip.
    func toggleLike(track: Track) async {
        // An imported file has no NetEase identity to like against;
        // it favorites locally in every mode, like a guest track.
        guard isGuestMode || track.isLocalUpload else { await toggleLike(trackID: track.id); return }
        if localLikedTrackIDs.contains(track.id) {
            removeLocalLike(trackID: track.id)
        } else {
            addLocalLike(track)
        }
    }

    func toggleLike(trackID: Int) async {
        // Callers that only hold an id (lock screen, player bar): an
        // imported track favorites locally, never through NetEase.
        if let upload = LocalUploadStore.shared.records.first(where: { $0.track.id == trackID }) {
            if localLikedTrackIDs.contains(trackID) {
                removeLocalLike(trackID: trackID)
            } else {
                addLocalLike(upload.track)
            }
            return
        }
        if isGuestMode {
            if localLikedTrackIDs.contains(trackID) {
                removeLocalLike(trackID: trackID)
            } else if let response = try? await MusicAPI.songDetails(ids: [trackID]),
                      let track = response.songs.first {
                addLocalLike(track)
            }
            return
        }
        guard isLoggedIn else {
            ToastCenter.shared.show(String(localized: "登录后即可收藏歌曲"))
            return
        }
        let like = !likedTrackIDs.contains(trackID)
        let scope = offlineScope
        // Optimistic update
        if like { likedTrackIDs.insert(trackID) } else { likedTrackIDs.remove(trackID) }
        do {
            try await MusicAPI.likeTrack(id: trackID, like: like)
        } catch {
            guard scope == offlineScope else { return }
            if like { likedTrackIDs.remove(trackID) } else { likedTrackIDs.insert(trackID) }
            ToastCenter.shared.show(error.localizedDescription)
        }
        guard scope == offlineScope else { return }
        saveSnapshot()
        NowPlayingManager.shared.refreshLikeState()
    }

    // MARK: - Local library

    private func addLocalLike(_ track: Track) {
        guard !localLikedTrackIDs.contains(track.id) else { return }
        localLikedTracks.insert(track, at: 0)
        var addedAt = localLibrary.likedAddedAtByTrackID ?? [:]
        addedAt[track.id] = Date().timeIntervalSince1970
        localLibrary.likedAddedAtByTrackID = addedAt
        persistLocalLibrary()
        NowPlayingManager.shared.refreshLikeState()
    }

    private func removeLocalLike(trackID: Int) {
        guard localLikedTrackIDs.contains(trackID) else { return }
        localLikedTracks.removeAll { $0.id == trackID }
        localLibrary.likedAddedAtByTrackID?[trackID] = nil
        persistLocalLibrary()
        NowPlayingManager.shared.refreshLikeState()
    }

    @discardableResult
    func createLocalPlaylist(name: String) -> LocalPlaylist {
        let playlist = LocalPlaylist(id: localLibrary.nextPlaylistID, name: name,
                                     tracks: [], createdAt: .now, updatedAt: .now)
        localLibrary.nextPlaylistID -= 1
        localPlaylists.append(playlist)
        persistLocalLibrary()
        return playlist
    }

    func renameLocalPlaylist(id: Int, name: String) {
        updateLocalPlaylist(id: id) { $0.name = name }
    }

    func deleteLocalPlaylist(id: Int) {
        let coverFileName = localPlaylist(id: id)?.customCoverFileName
        localPlaylists.removeAll { $0.id == id }
        persistLocalLibrary()
        PlaylistCoverStore.remove(fileName: coverFileName)
    }

    /// False when the track is already in the playlist.
    @discardableResult
    func addTrack(_ track: Track, toLocalPlaylist id: Int) -> Bool {
        guard let playlist = localPlaylist(id: id), !playlist.tracks.contains(where: { $0.id == track.id })
        else { return false }
        updateLocalPlaylist(id: id) { playlist in
            playlist.tracks.append(track)
            var addedAt = playlist.addedAtByTrackID ?? [:]
            addedAt[track.id] = Date().timeIntervalSince1970
            playlist.addedAtByTrackID = addedAt
        }
        return true
    }

    /// Batch add for the multi-select move/copy: appends every
    /// track that is not already in the playlist, in the given
    /// order, and reports how many were added vs. skipped as
    /// duplicates (the import feature's dedupe rule: identity is
    /// the track id).
    @discardableResult
    func addTracks(_ tracks: [Track], toLocalPlaylist id: Int) -> (added: Int, skipped: Int) {
        guard let playlist = localPlaylist(id: id) else { return (0, tracks.count) }
        var existing = Set(playlist.tracks.map(\.id))
        var fresh: [Track] = []
        var skipped = 0
        for track in tracks {
            if existing.contains(track.id) {
                skipped += 1
            } else {
                existing.insert(track.id)
                fresh.append(track)
            }
        }
        guard !fresh.isEmpty else { return (0, skipped) }
        updateLocalPlaylist(id: id) { playlist in
            playlist.tracks.append(contentsOf: fresh)
            var addedAt = playlist.addedAtByTrackID ?? [:]
            let now = Date().timeIntervalSince1970
            for (offset, track) in fresh.enumerated() {
                addedAt[track.id] = now + TimeInterval(offset) / 1000
            }
            playlist.addedAtByTrackID = addedAt
        }
        return (fresh.count, skipped)
    }

    func removeTrack(_ track: Track, fromLocalPlaylist id: Int) {
        updateLocalPlaylist(id: id) { playlist in
            playlist.tracks.removeAll { $0.id == track.id }
            playlist.addedAtByTrackID?[track.id] = nil
        }
    }

    /// Batch removal from the detail page's multi-select mode.
    func removeTracks(withIDs ids: Set<Int>, fromLocalPlaylist id: Int) {
        guard !ids.isEmpty else { return }
        updateLocalPlaylist(id: id) { playlist in
            playlist.tracks.removeAll { ids.contains($0.id) }
            for trackID in ids { playlist.addedAtByTrackID?[trackID] = nil }
        }
    }

    /// Removes tracks from every local playlist and from favorites.
    /// Used when an imported file is deleted, so no playlist keeps a
    /// dead entry pointing at a file that no longer exists.
    func removeTracksEverywhere(ids: Set<Int>) {
        guard !ids.isEmpty else { return }
        var changed = false
        for playlist in localPlaylists where playlist.tracks.contains(where: { ids.contains($0.id) }) {
            updateLocalPlaylist(id: playlist.id) { playlist in
                playlist.tracks.removeAll { ids.contains($0.id) }
                for trackID in ids { playlist.addedAtByTrackID?[trackID] = nil }
            }
            changed = true
        }
        if localLikedTracks.contains(where: { ids.contains($0.id) }) {
            removeLocalLikedTracks(withIDs: ids)
            changed = true
        }
        if changed { persistLocalLibrary() }
    }

    /// Persists the detail page's sort choice on the playlist record.
    func setLocalPlaylistSort(id: Int, sort: LocalPlaylistSort) {
        updateLocalPlaylist(id: id) { $0.sortOrder = sort }
    }

    /// Manual drag-reorder: rewrites the stored order itself (the only
    /// sort operation that does), leaving any unmentioned tracks in
    /// their relative order at the end.
    func reorderLocalPlaylist(id: Int, orderedTrackIDs: [Int]) {
        updateLocalPlaylist(id: id) { playlist in
            let byID = Dictionary(playlist.tracks.map { ($0.id, $0) },
                                  uniquingKeysWith: { first, _ in first })
            var seen = Set<Int>()
            var reordered: [Track] = []
            for trackID in orderedTrackIDs where seen.insert(trackID).inserted {
                if let track = byID[trackID] { reordered.append(track) }
            }
            for track in playlist.tracks where !seen.contains(track.id) {
                reordered.append(track)
            }
            playlist.tracks = reordered
        }
    }

    /// Stores a user-picked cover image for the playlist. False when the
    /// data is not a readable image.
    @discardableResult
    func setLocalPlaylistCover(id: Int, imageData: Data) -> Bool {
        guard let fileName = PlaylistCoverStore.save(imageData: imageData, playlistID: id)
        else { return false }
        let oldFileName = localPlaylist(id: id)?.customCoverFileName
        updateLocalPlaylist(id: id) { $0.customCoverFileName = fileName }
        if oldFileName != fileName { PlaylistCoverStore.remove(fileName: oldFileName) }
        return true
    }

    /// Removes the custom cover, back to the first track's artwork.
    func removeLocalPlaylistCover(id: Int) {
        let oldFileName = localPlaylist(id: id)?.customCoverFileName
        updateLocalPlaylist(id: id) { $0.customCoverFileName = nil }
        PlaylistCoverStore.remove(fileName: oldFileName)
    }

    // MARK: - Local liked collection （我喜欢的音乐）

    var localLikedEffectiveSort: LocalPlaylistSort { localLikedSortOrder ?? .defaultOrder }

    /// 我喜欢的音乐 in the order its page should show (and play): the
    /// stored order, or the persisted sort order as a view over it —
    /// the same machinery as `LocalPlaylist.displayedTracks()`. Added
    /// time is when the song was liked; songs liked before timestamps
    /// existed fall back to their stored position (the collection is
    /// stored newest-first, so the synthetic keys run in reverse and
    /// stay far below any real timestamp).
    var localLikedDisplayedTracks: [Track] {
        let tracks = localLikedTracks
        let addedAt = localLibrary.likedAddedAtByTrackID
        return LocalPlaylist.sortedTracks(tracks, sort: localLikedEffectiveSort) { track, index in
            addedAt?[track.id] ?? TimeInterval(tracks.count - index)
        }
    }

    /// Persists the liked page's sort choice.
    func setLocalLikedSort(_ sort: LocalPlaylistSort) {
        localLikedSortOrder = sort
        persistLocalLibrary()
    }

    /// Manual drag-reorder of the liked collection: rewrites the
    /// stored order itself, like `reorderLocalPlaylist`.
    func reorderLocalLiked(orderedTrackIDs: [Int]) {
        let byID = Dictionary(localLikedTracks.map { ($0.id, $0) },
                              uniquingKeysWith: { first, _ in first })
        var seen = Set<Int>()
        var reordered: [Track] = []
        for trackID in orderedTrackIDs where seen.insert(trackID).inserted {
            if let track = byID[trackID] { reordered.append(track) }
        }
        for track in localLikedTracks where !seen.contains(track.id) {
            reordered.append(track)
        }
        localLikedTracks = reordered
        persistLocalLibrary()
    }

    /// Batch un-like from the liked page's multi-select mode.
    func removeLocalLikedTracks(withIDs ids: Set<Int>) {
        guard !ids.isEmpty else { return }
        localLikedTracks.removeAll { ids.contains($0.id) }
        if var addedAt = localLibrary.likedAddedAtByTrackID {
            for id in ids { addedAt[id] = nil }
            localLibrary.likedAddedAtByTrackID = addedAt
        }
        persistLocalLibrary()
        NowPlayingManager.shared.refreshLikeState()
    }

    /// The playlist import's landing spot in the liked collection:
    /// the same write as liking by hand. False when the track is
    /// already there.
    @discardableResult
    func addTrackToLocalLiked(_ track: Track) -> Bool {
        guard !localLikedTrackIDs.contains(track.id) else { return false }
        addLocalLike(track)
        return true
    }

    /// Batch version of `addTrackToLocalLiked` for the multi-select
    /// move/copy: the new tracks land at the top of the collection
    /// as one block, in the given order (the same spot a fresh like
    /// takes), and the result reports added vs. skipped duplicates.
    @discardableResult
    func addTracksToLocalLiked(_ tracks: [Track]) -> (added: Int, skipped: Int) {
        var existing = localLikedTrackIDs
        var fresh: [Track] = []
        var skipped = 0
        for track in tracks {
            if existing.contains(track.id) {
                skipped += 1
            } else {
                existing.insert(track.id)
                fresh.append(track)
            }
        }
        guard !fresh.isEmpty else { return (0, skipped) }
        localLikedTracks.insert(contentsOf: fresh, at: 0)
        var addedAt = localLibrary.likedAddedAtByTrackID ?? [:]
        let now = Date().timeIntervalSince1970
        for (offset, track) in fresh.enumerated() {
            addedAt[track.id] = now + TimeInterval(fresh.count - offset) / 1000
        }
        localLibrary.likedAddedAtByTrackID = addedAt
        persistLocalLibrary()
        NowPlayingManager.shared.refreshLikeState()
        return (fresh.count, skipped)
    }

    /// The liked collection's custom cover (as a file URL), when one
    /// is set; nil falls back to the heart tile / label art.
    var localLikedCoverURL: String? {
        localLikedCustomCoverFileName.map {
            PlaylistCoverStore.fileURL(for: $0).absoluteString
        }
    }

    /// Stores a user-picked cover image for the liked collection.
    /// False when the data is not a readable image.
    @discardableResult
    func setLocalLikedCover(imageData: Data) -> Bool {
        guard let fileName = PlaylistCoverStore.save(
            imageData: imageData, playlistID: PlaylistCoverStore.likedSongsCoverOwnerID)
        else { return false }
        let oldFileName = localLikedCustomCoverFileName
        localLikedCustomCoverFileName = fileName
        persistLocalLibrary()
        if oldFileName != fileName { PlaylistCoverStore.remove(fileName: oldFileName) }
        return true
    }

    /// Removes the liked collection's custom cover.
    func removeLocalLikedCover() {
        let oldFileName = localLikedCustomCoverFileName
        localLikedCustomCoverFileName = nil
        persistLocalLibrary()
        PlaylistCoverStore.remove(fileName: oldFileName)
    }

    private func updateLocalPlaylist(id: Int, _ mutate: (inout LocalPlaylist) -> Void) {
        guard let index = localPlaylists.firstIndex(where: { $0.id == id }) else { return }
        mutate(&localPlaylists[index])
        localPlaylists[index].updatedAt = .now
        persistLocalLibrary()
    }

    private func persistLocalLibrary() {
        localLibrary.playlists = localPlaylists
        localLibrary.likedTracks = localLikedTracks
        localLibrary.likedSortOrder = localLikedSortOrder
        localLibrary.likedCustomCoverFileName = localLikedCustomCoverFileName
        LocalLibraryStorage.shared.save(localLibrary)
    }

    /// Backup restore: replaces the entire local library in one write —
    /// playlists, liked tracks and the ID allocator — and republishes,
    /// so the UI, the in-memory state and the on-disk file move
    /// together. The caller clamps `nextPlaylistID` ahead of every
    /// restored playlist ID.
    func replaceLocalLibrary(playlists: [LocalPlaylist], likedTracks: [Track], nextPlaylistID: Int) {
        localLibrary.nextPlaylistID = nextPlaylistID
        localPlaylists = playlists
        localLikedTracks = likedTracks
        persistLocalLibrary()
        NowPlayingManager.shared.refreshLikeState()
    }

    /// Revoke by default. A login another device still offers is kept alive
    /// for it; sync still withdraws this device's record after sign-out.
    func logout() async throws {
        let cookies = MusicClient.shared.authenticationCookies()
        let revokeSession = SyncService.shared.shouldRevokeLoginSession(accountID: authenticatedAccountID)
        try MusicClient.shared.clearAuthCookies()
        bootstrapGeneration += 1
        AccountSnapshotStorage.shared.clear()
        applyProfile(nil, binding: nil)
        if revokeSession { try await MusicAPI.logout(detachedCookies: cookies) }
    }

    /// Verify a received session in isolation. A failed or superseded import must
    /// leave the current device's cookies, profile and library intact.
    func importLogin(accountID: Int, cookies: [String: String], authorization: () -> Bool) async throws {
        guard accountID > 0, cookies["MUSIC_U"]?.isEmpty == false else { throw SyncError.invalidRecord }
        try Task.checkCancellation()
        guard authorization() else { throw CancellationError() }
        let generation = bootstrapGeneration
        let binding = MusicClient.shared.authenticationFingerprint
        let candidate = MusicClient(configuration: .ephemeral, persistsCookies: false)
        candidate.setCookies(cookies)
        guard let verified = try await MusicAPI.userAccount(using: candidate),
              verified.userId == accountID else { throw MusicAPIError.needLogin }
        try installLogin(.init(profile: verified, cookies: candidate.authenticationCookies()),
                         generation: generation, binding: binding, authorization: authorization)
    }

    func importCookieLogin(_ header: String, authorization: () -> Bool) async throws {
        try Task.checkCancellation()
        guard authorization() else { throw CancellationError() }
        let generation = bootstrapGeneration
        let binding = MusicClient.shared.authenticationFingerprint
        let verified = try await MusicAPI.loginWithCookie(header)
        try installLogin(verified, generation: generation, binding: binding, authorization: authorization)
    }

    private func installLogin(_ verified: MusicAPI.VerifiedLogin, generation: Int, binding: String?,
                              authorization: () -> Bool) throws {
        try Task.checkCancellation()
        guard authorization(), generation == bootstrapGeneration,
              binding == MusicClient.shared.authenticationFingerprint else { throw CancellationError() }
        try MusicClient.shared.replaceAuthentication(with: verified.cookies)
        bootstrapGeneration += 1
        PlayerService.shared.suspendForAccountChange()
        UserDefaults.standard.removeObject(forKey: "auth.lastCookieRefresh")
        applyProfile(verified.profile, binding: MusicClient.shared.authenticationFingerprint)
        saveSnapshot()
    }

    private func applyProfile(_ value: UserProfile?, binding: String?) {
        let oldID = profile?.userId
        profile = value
        profileBinding = binding
        if oldID != value?.userId {
            cancelPlaylistSync()
            likedTrackIDs = []
            userPlaylists = []
            likedAlbums = []
            likedArtists = []
            PlayerService.shared.activateAccount(scope: offlineScope)
        }
        DownloadManager.shared.activate(accountScope: offlineScope)
    }

    private func saveSnapshot() {
        guard let profile, let binding = profileBinding, binding == MusicClient.shared.authenticationFingerprint else { return }
        try? AccountSnapshotStorage.shared.save(.init(authenticationFingerprint: binding, profile: profile,
                                                      likedTrackIDs: likedTrackIDs, playlists: userPlaylists, savedAt: Date()))
    }

    /// Refresh the login cookie at most once per calendar day.
    private func refreshCookieIfNeeded() async {
        let key = "auth.lastCookieRefresh"
        let today = Calendar.current.startOfDay(for: .now).timeIntervalSince1970
        guard UserDefaults.standard.double(forKey: key) < today else { return }
        UserDefaults.standard.set(today, forKey: key)
        await MusicAPI.refreshLogin()
    }
}

// MARK: - Toasts

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let message: String
}

@MainActor
final class ToastCenter: ObservableObject {
    static let shared = ToastCenter()

    @Published var current: Toast?
    private var dismissTask: Task<Void, Never>?

    private init() {}

    func show(_ message: String) {
        current = Toast(message: message)
        dismissTask?.cancel()
        dismissTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            current = nil
        }
    }
}
