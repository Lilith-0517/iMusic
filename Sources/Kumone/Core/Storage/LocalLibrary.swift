import Foundation

/// A playlist that lives only on this device — the KMusic-style local
/// library. Full `Track` objects are kept in a Codable JSON file, so local
/// playlists and favorites work with no NetEase account at all.
struct LocalPlaylist: Codable, Hashable, Identifiable {
    var id: Int
    var name: String
    var tracks: [Track]
    var createdAt: Date
    var updatedAt: Date

    var trackCount: Int { tracks.count }
    var coverURL: String? { tracks.first?.album.picUrl }

    /// The sidebar/list shape, so local playlists render anywhere account
    /// playlists do.
    var summary: PlaylistSummary {
        PlaylistSummary(id: id, name: name, coverURL: coverURL, playCount: 0,
                        trackCount: tracks.count,
                        updateTime: Int(updatedAt.timeIntervalSince1970 * 1000),
                        copywriter: nil,
                        creator: PlaylistCreator(userId: 0, nickname: "", avatarUrl: nil),
                        specialType: 0, privacy: 0, subscribed: false)
    }
}

struct LocalLibraryData: Codable {
    var playlists: [LocalPlaylist] = []
    /// Favorite tracks, newest first.
    var likedTracks: [Track] = []
    /// Next local playlist ID, allocated downward from -1 so a local ID can
    /// never collide with a NetEase playlist ID.
    var nextPlaylistID: Int = -1
}

/// The on-disk home of the local library: one JSON file in Application
/// Support, mirroring `AccountSnapshotStorage`'s pattern.
struct LocalLibraryStorage {
    static let shared = LocalLibraryStorage(
        url: KumonePaths.applicationSupport.appendingPathComponent("local-library.json"))
    let url: URL

    func load() -> LocalLibraryData {
        guard let data = try? Data(contentsOf: url),
              let library = try? JSONDecoder().decode(LocalLibraryData.self, from: data)
        else { return LocalLibraryData() }
        return library
    }

    func save(_ library: LocalLibraryData) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? JSONEncoder().encode(library).write(to: url, options: .atomic)
    }
}
