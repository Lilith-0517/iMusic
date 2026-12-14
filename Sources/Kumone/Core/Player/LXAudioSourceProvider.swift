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
                // Record successes too: when the script hands back a
                // URL but the player then cannot load it, the settings
                // page and the failure toast must be able to say the
                // script did its part (the player overwrites this note
                // with the load failure in that case).
                LXPlaybackDiagnostics.recordSuccess(
                    "LX 脚本解析成功（\(url.host ?? url.absoluteString)）",
                    trackID: track.id
                )
                return ResolvedAudioSource(id: .lx, displayName: displayName, url: url)
            }
        }
        await recordFailure(source: source, trackID: track.id)
        return nil
    }

    /// LX failures used to be invisible: the provider returned nil and
    /// the chain fell through, so the user saw whatever error an
    /// unrelated provider produced last. Keep the reason for the
    /// players' foreign-track error message instead.
    private func recordFailure(source: String, trackID: Int) async {
        if let engineError = await LXEngineManager.shared.lastFailureReason() {
            LXPlaybackDiagnostics.record(engineError, trackID: trackID)
            return
        }
        let registered = await LXEngineManager.shared.registeredSources()
        if registered.isEmpty {
            LXPlaybackDiagnostics.record("LX 脚本未注册任何音源（初始化失败或未启用）", trackID: trackID)
        } else if registered[source] == nil {
            LXPlaybackDiagnostics.record("LX 脚本未注册 \(source) 平台音源", trackID: trackID)
        } else {
            LXPlaybackDiagnostics.record("LX 脚本未能解析这首歌的播放地址", trackID: trackID)
        }
    }
}

/// The LX stage's most recent outcome — a failure reason or a success
/// note — scoped to the track it belongs to, so one track's attempt
/// can never be quoted as another's. Kept briefly so a foreign track's
/// failure toast can name what the LAST chain stage actually did, and
/// so the LX settings page can show the latest attempt's result.
enum LXPlaybackDiagnostics {
    private static let lock = NSLock()
    private static var stored: (note: String, isFailure: Bool, trackID: Int, at: Date)?

    static func record(_ reason: String, trackID: Int) {
        store(note: reason, isFailure: true, trackID: trackID)
    }

    static func recordSuccess(_ note: String, trackID: Int) {
        store(note: note, isFailure: false, trackID: trackID)
    }

    private static func store(note: String, isFailure: Bool, trackID: Int) {
        lock.lock()
        defer { lock.unlock() }
        stored = (note, isFailure, trackID, Date())
    }

    /// The latest LX outcome for one track, while it is still fresh.
    static func recentOutcome(for trackID: Int) -> (note: String, isFailure: Bool)? {
        lock.lock()
        defer { lock.unlock() }
        guard let stored, stored.trackID == trackID,
              Date().timeIntervalSince(stored.at) < 120 else { return nil }
        return (stored.note, stored.isFailure)
    }

    /// The latest LX failure reason for one track; nil when the stage
    /// resolved (or was never attempted for it).
    static func recentFailure(for trackID: Int) -> String? {
        guard let outcome = recentOutcome(for: trackID), outcome.isFailure else { return nil }
        return outcome.note
    }

    /// The most recent outcome on any track, for the settings page —
    /// kept longer than the toast window, since the user typically
    /// opens settings after the fact to see what happened.
    static func latestOutcome() -> (note: String, isFailure: Bool)? {
        lock.lock()
        defer { lock.unlock() }
        guard let stored, Date().timeIntervalSince(stored.at) < 600 else { return nil }
        return (stored.note, stored.isFailure)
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
        case .netease, .kuwo, .local:
            break
        }
        return info
    }
}
