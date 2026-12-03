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
        // Ask at the requested tier, then once at the next tier down.
        // The old per-tier ladder restarted the script for every tier,
        // but LX scripts receive the requested tier as `info.type` and
        // degrade internally — aggregate sources walk their whole
        // backend/quality ladder inside a single request (lx-music's
        // own client also asks once) — so restarts only multiplied the
        // wait against the engine timeout (four calls × the cap for a
        // track the script was still working on). The single lower
        // retry covers strict scripts that answer only an exact tier.
        let startIndex = Self.qualityLadder.firstIndex(of: requested) ?? 1
        let declared = await LXEngineManager.shared.registeredSources()[source]?.qualitys ?? []
        var attempts: [String] = []
        if declared.isEmpty || declared.contains(requested) { attempts.append(requested) }
        for index in stride(from: startIndex - 1, through: 0, by: -1) {
            let tier = Self.qualityLadder[index]
            if declared.isEmpty || declared.contains(tier) { attempts.append(tier); break }
        }
        if attempts.isEmpty { attempts = [requested] }
        for quality in attempts {
            guard !Task.isCancelled else { return nil }
            if let urlString = await LXEngineManager.shared.resolveMusicURL(
                source: source, musicInfo: musicInfo, quality: quality
            ), let url = URL(string: urlString) {
                return ResolvedAudioSource(id: .lx, displayName: displayName, url: url)
            }
        }
        await recordFailure(source: source)
        return nil
    }

    /// LX failures used to be invisible: the provider returned nil and
    /// the chain fell through, so the user saw whatever error an
    /// unrelated provider produced last. Keep the reason for the
    /// players' foreign-track error message instead.
    private func recordFailure(source: String) async {
        if let engineError = await LXEngineManager.shared.lastFailureReason() {
            LXPlaybackDiagnostics.record(engineError)
            return
        }
        let registered = await LXEngineManager.shared.registeredSources()
        if registered.isEmpty {
            LXPlaybackDiagnostics.record("LX 脚本未注册任何音源（初始化失败或未启用）")
        } else if registered[source] == nil {
            LXPlaybackDiagnostics.record("LX 脚本未注册 \(source) 平台音源")
        } else {
            LXPlaybackDiagnostics.record("LX 脚本未能解析这首歌的播放地址")
        }
    }
}

/// The most recent LX resolution failure, kept briefly so a foreign
/// track's failure toast can name the actual cause.
enum LXPlaybackDiagnostics {
    private static let lock = NSLock()
    private static var stored: (reason: String, at: Date)?

    static func record(_ reason: String) {
        lock.lock()
        defer { lock.unlock() }
        stored = (reason, Date())
    }

    static func recentFailure() -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard let stored, Date().timeIntervalSince(stored.at) < 120 else { return nil }
        return stored.reason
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
