import Foundation

/// Resolves playback URLs through the user's imported LX custom sources
/// (Settings → LX 自定义音源). Works for every platform: the track's own
/// platform id is handed to the script, which is how LX sources resolve
/// NetEase tracks too — not just the foreign ones from multi-platform
/// search.
struct LXAudioSourceProvider: AudioSourceProvider {
    let id: AudioSourceID = .lx
    let displayName = AudioSourceID.lx.displayName

    /// LX quality tiers, lowest to highest.
    static let qualityLadder = ["128k", "320k", "flac", "flac24bit"]

    static func quality(for audioQuality: AudioQuality) -> String {
        switch audioQuality {
        case .standard, .higher: return "128k"
        case .exhigh: return "320k"
        case .lossless: return "flac"
        case .hires: return "flac24bit"
        }
    }

    func resolve(track: Track) async throws -> ResolvedAudioSource? {
        let source = track.platform.rawValue
        let musicInfo = track.lxMusicInfo()
        let requested = await MainActor.run {
            Self.quality(for: SettingsManager.shared.audioQuality)
        }
        // Try the requested tier, then walk down — the same downgrade
        // ladder KMusic's PlaybackResolver applies.
        let startIndex = Self.qualityLadder.firstIndex(of: requested) ?? 1
        let declared = await LXEngineManager.shared.registeredSources()[source]?.qualitys ?? []
        for index in stride(from: startIndex, through: 0, by: -1) {
            let quality = Self.qualityLadder[index]
            if !declared.isEmpty, !declared.contains(quality) { continue }
            guard !Task.isCancelled else { return nil }
            if let urlString = await LXEngineManager.shared.resolveMusicURL(
                source: source, musicInfo: musicInfo, quality: quality
            ), let url = URL(string: urlString) {
                return ResolvedAudioSource(id: .lx, displayName: displayName, url: url)
            }
        }
        return nil
    }
}

extension Track {
    /// The `musicInfo` object LX scripts expect for a `musicUrl` request.
    func lxMusicInfo() -> [String: Any] {
        let nativeID = platformID ?? String(id)
        var info: [String: Any] = [
            "id": nativeID,
            "songmid": nativeID,
            "name": name,
            "singer": artistNames,
            "albumName": album.name,
            "albumId": String(album.id),
            "interval": String(format: "%d:%02d", durationMS / 60_000, (durationMS / 1_000) % 60),
            "duration": durationMS / 1_000,
        ]
        if let picUrl = album.picUrl { info["picUrl"] = picUrl; info["img"] = picUrl }
        switch platform {
        case .kugou:
            info["hash"] = nativeID
        case .qq:
            info["strMediaMid"] = platformExtraID ?? nativeID
        case .migu:
            info["copyrightId"] = nativeID
        case .netease, .kuwo:
            break
        }
        return info
    }
}
