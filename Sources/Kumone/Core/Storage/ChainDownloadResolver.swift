import Foundation

/// Download resolution for the offline library. (Build bisect stub: the
/// full playback-chain implementation is being reintroduced in stages.)
enum ChainDownloadResolver {
    static func resource(track: Track, level: String, accountScope: String) async throws -> OfflineAudioResource {
        try await MusicAPI.songDownloadResource(track: track, level: level, accountScope: accountScope)
    }
}
