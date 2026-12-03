import Foundation

/// Native playback-URL resolution for tracks that came from another
/// platform's search (Stage C). These platforms' own public flows are
/// always attempted before the unblock chain: the built-in providers in
/// `UnblockService` are NetEase-unlock oriented (name matching, LX
/// scripts), which left e.g. QQ tracks with no working path at all when
/// no LX source was configured.
///
/// - QQ Music: the classic `vkey.GetVkeyServer` (CgiGetVkey) flow used
///   across the LX ecosystem — anonymous, keyed by songmid + media mid.
///   VIP-only songs answer with an empty `purl` and fall through.
/// - KuWo: the long-standing `antiserver/convert_url` endpoint, keyed by
///   the track's own rid.
/// - KuGou: the tracker-CDN request with the track's own file hash (see
///   `KugouAudioSourceProvider.resolveDirect`).
/// - Migu: no verified public direct flow (findings §5 only infers the
///   trackmedia templates), so Migu tracks keep the LX path.
enum PlatformAudioResolver {
    static func resolveNative(_ track: Track) async -> ResolvedAudioSource? {
        switch track.platform {
        case .qq: return await resolveQQ(track)
        case .kuwo: return await resolveKuwo(track)
        case .kugou: return await resolveKugou(track)
        case .netease, .migu: return nil
        }
    }

    // MARK: - QQ Music (vkey)

    /// QQ filename prefixes per LX quality tier.
    private static func qqFilename(mediaMid: String, quality: String) -> String {
        switch quality {
        case "320k": return "M800\(mediaMid).mp3"
        case "flac", "flac24bit": return "F000\(mediaMid).flac"
        default: return "M500\(mediaMid).mp3"
        }
    }

    private static func resolveQQ(_ track: Track) async -> ResolvedAudioSource? {
        guard let songmid = track.platformID, !songmid.isEmpty else { return nil }
        let mediaMid = track.platformExtraID ?? songmid
        let requested = await MainActor.run {
            LXAudioSourceProvider.quality(for: SettingsManager.shared.audioQuality)
        }
        // Same downgrade ladder as the LX provider: a tier the account
        // cannot serve answers with an empty purl, so walk down.
        let startIndex = LXAudioSourceProvider.qualityLadder.firstIndex(of: requested) ?? 1
        let guid = String(Int.random(in: 1_000_000_000...9_999_999_999))
        for index in stride(from: startIndex, through: 0, by: -1) {
            guard !Task.isCancelled else { return nil }
            let filename = qqFilename(
                mediaMid: mediaMid,
                quality: LXAudioSourceProvider.qualityLadder[index]
            )
            if let url = await qqPlayURL(songmid: songmid, filename: filename, guid: guid) {
                return ResolvedAudioSource(id: .qq, displayName: AudioSourceID.qq.displayName, url: url)
            }
        }
        return nil
    }

    private static func qqPlayURL(songmid: String, filename: String, guid: String) async -> URL? {
        let body: [String: Any] = [
            "comm": [
                "ct": 24, "cv": 0, "format": "json",
                "inCharset": "utf-8", "outCharset": "utf-8",
                "notice": 0, "platform": "yqq.json", "needNewCode": 1, "uin": 0,
            ],
            "req_0": [
                "module": "vkey.GetVkeyServer",
                "method": "CgiGetVkey",
                "param": [
                    "filename": [filename],
                    "guid": guid,
                    "songmid": [songmid],
                    "songtype": [0],
                    "uin": "0",
                    "loginflag": 1,
                    "platform": "20",
                ],
            ],
        ]
        var request = URLRequest(url: URL(string: "https://u.y.qq.com/cgi-bin/musicu.fcg")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("QQMusic 14090508(android 12)", forHTTPHeaderField: "User-Agent")
        request.setValue("https://y.qq.com", forHTTPHeaderField: "Referer")
        guard let httpBody = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        request.httpBody = httpBody
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let req = object["req_0"] as? [String: Any],
              let dataObject = req["data"] as? [String: Any],
              let info = (dataObject["midurlinfo"] as? [[String: Any]])?.first,
              let purl = info["purl"] as? String, !purl.isEmpty
        else { return nil }
        let sip = (dataObject["sip"] as? [String])?.first ?? "https://dl.stream.qqmusic.qq.com/"
        return URL(string: (sip + purl).replacingOccurrences(of: "http://", with: "https://"))
    }

    // MARK: - KuWo (antiserver)

    private static func resolveKuwo(_ track: Track) async -> ResolvedAudioSource? {
        guard let rid = track.platformID, !rid.isEmpty else { return nil }
        let urlString = "https://antiserver.kuwo.cn/anti.s?type=convert_url&format=mp3"
            + "&response=url&rid=MUSIC_\(rid)"
        guard let data = try? await AudioSourceClient.shared.data(
            from: urlString,
            source: .kuwo,
            operation: "resolve-native"
        ) else { return nil }
        let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard text.hasPrefix("http"), let url = URL(string: text) else { return nil }
        return ResolvedAudioSource(id: .kuwo, displayName: AudioSourceID.kuwo.displayName, url: url)
    }

    // MARK: - KuGou (direct hash)

    private static func resolveKugou(_ track: Track) async -> ResolvedAudioSource? {
        guard let hash = track.platformID, !hash.isEmpty else { return nil }
        return try? await KugouAudioSourceProvider()
            .resolveDirect(hash: hash, albumID: String(track.album.id))
    }
}
