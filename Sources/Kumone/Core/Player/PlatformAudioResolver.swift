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
/// - KuWo: the kuwo.cn web player's `playUrl` flow (cookie + `secret`
///   header), keyed by the track's own rid; the long-standing
///   `antiserver/convert_url` endpoint is the fallback. KuWo refuses
///   paid-catalog tracks on both anonymous paths (a placeholder clip
///   from convert_url, an explicit paid-content refusal from playUrl),
///   so those tracks fall through to the LX/provider chain.
/// - KuGou: the tracker-CDN request with the track's own file hash (see
///   `KugouAudioSourceProvider.resolveDirect`).
/// - Migu: the MIGUM3.0 PC listen flow (`strategy/pc/listen`), keyed by
///   the copyright id + content id the search parser stores. (The
///   trackmedia templates the REA findings inferred for Migu turned
///   out to be KuWo's CDN layout, not Migu's.)
enum PlatformAudioResolver {
    static func resolveNative(_ track: Track) async -> ResolvedAudioSource? {
        switch track.platform {
        case .qq: return await resolveQQ(track)
        case .kuwo: return await resolveKuwo(track)
        case .kugou: return await resolveKugou(track)
        case .migu: return await resolveMigu(track)
        case .netease: return nil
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

    // MARK: - KuWo (web playUrl, then antiserver)

    private static func resolveKuwo(_ track: Track) async -> ResolvedAudioSource? {
        guard let rid = track.platformID, !rid.isEmpty else { return nil }
        if let url = await kuwoWebPlayURL(rid: rid) {
            return ResolvedAudioSource(id: .kuwo, displayName: AudioSourceID.kuwo.displayName, url: url)
        }
        let urlString = "https://antiserver.kuwo.cn/anti.s?type=convert_url&format=mp3"
            + "&response=url&rid=MUSIC_\(rid)"
        guard let data = try? await AudioSourceClient.shared.data(
            from: urlString,
            source: .kuwo,
            operation: "resolve-native"
        ) else { return nil }
        let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard text.hasPrefix("http"), let url = URL(string: text),
              // A track KuWo won't serve anonymously still gets a link
              // from convert_url: the 11-second "use Kuwo Music" clip.
              // Never hand that to the player as if it were the song.
              !KuwoAudioSourceProvider.isPlaceholder(url)
        else { return nil }
        return ResolvedAudioSource(id: .kuwo, displayName: AudioSourceID.kuwo.displayName, url: url)
    }

    /// The kuwo.cn web player's own flow, the one yt-dlp and the
    /// open-source audio-get project implement: load any kuwo.cn page
    /// to receive the `Hm_Iuvt_…` cookie, derive the `secret` header
    /// from it, then ask `api/v1/www/music/playUrl`. Verified live:
    /// free tracks return a real URL; paid-catalog tracks (e.g. 晴天）
    /// answer with an explicit paid-content refusal, and no anonymous
    /// path serves them — the caller then falls through honestly.
    private static func kuwoWebPlayURL(rid: String) async -> URL? {
        guard let credentials = await KuwoWebSession.shared.credentials(rid: rid) else { return nil }
        var components = URLComponents(string: "https://www.kuwo.cn/api/v1/www/music/playUrl")!
        components.queryItems = [
            URLQueryItem(name: "mid", value: rid),
            URLQueryItem(name: "type", value: "music"),
            URLQueryItem(name: "httpsStatus", value: "1"),
            URLQueryItem(name: "reqId", value: UUID().uuidString),
            URLQueryItem(name: "plat", value: "web_www"),
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue(KuwoWebSession.desktopUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(credentials.cookie, forHTTPHeaderField: "Cookie")
        request.setValue(credentials.secret, forHTTPHeaderField: "secret")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataObject = object["data"] as? [String: Any],
              let urlString = dataObject["url"] as? String, !urlString.isEmpty,
              let playURL = URL(string: urlString),
              !KuwoAudioSourceProvider.isPlaceholder(playURL)
        else { return nil }
        return playURL
    }

    // MARK: - Migu (MIGUM3.0 PC listen)

    private static func resolveMigu(_ track: Track) async -> ResolvedAudioSource? {
        guard let copyrightId = track.platformID, !copyrightId.isEmpty else { return nil }
        // The listen flow refuses requests without the content id; the
        // search parser packs it into the extra id ahead of the lyric
        // URL (U+0001-separated). Tracks saved before that have no
        // content id and cannot use this flow.
        guard let extra = track.platformExtraID,
              let separator = extra.firstIndex(of: "\u{1}"),
              separator != extra.startIndex
        else { return nil }
        let contentId = String(extra[..<separator])
        let requested = await MainActor.run {
            LXAudioSourceProvider.quality(for: SettingsManager.shared.audioQuality)
        }
        let toneFlags: [String]
        switch requested {
        case "320k": toneFlags = ["HQ", "PQ"]
        case "flac": toneFlags = ["SQ", "HQ", "PQ"]
        case "flac24bit": toneFlags = ["ZQ", "SQ", "HQ", "PQ"]
        default: toneFlags = ["PQ"]
        }
        for toneFlag in toneFlags {
            guard !Task.isCancelled else { return nil }
            if let url = await miguListenURL(copyrightId: copyrightId, contentId: contentId, toneFlag: toneFlag) {
                return ResolvedAudioSource(id: .migu, displayName: AudioSourceID.migu.displayName, url: url)
            }
        }
        return nil
    }

    private static func miguListenURL(copyrightId: String, contentId: String, toneFlag: String) async -> URL? {
        var components = URLComponents(string: "https://app.c.nf.migu.cn/MIGUM3.0/strategy/pc/listen/v1.0")!
        components.queryItems = [
            URLQueryItem(name: "scene", value: ""),
            URLQueryItem(name: "netType", value: "01"),
            URLQueryItem(name: "resourceType", value: "2"),
            URLQueryItem(name: "copyrightId", value: copyrightId),
            URLQueryItem(name: "contentId", value: contentId),
            URLQueryItem(name: "toneFlag", value: toneFlag),
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("0146951", forHTTPHeaderField: "channel")
        request.setValue("1234", forHTTPHeaderField: "uid")
        request.setValue("https://m.music.migu.cn/", forHTTPHeaderField: "Referer")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataObject = object["data"] as? [String: Any],
              var urlString = (dataObject["url"] as? String) ?? (dataObject["playUrl"] as? String),
              !urlString.isEmpty
        else { return nil }
        if urlString.hasPrefix("//") { urlString = "https:" + urlString }
        // As in listen1's implementation: a literal "+" in the signed
        // path is misread downstream, so percent-encode it.
        return URL(string: urlString.replacingOccurrences(of: "+", with: "%2B"))
    }

    // MARK: - KuGou (direct hash)

    private static func resolveKugou(_ track: Track) async -> ResolvedAudioSource? {
        guard let hash = track.platformID, !hash.isEmpty else { return nil }
        return try? await KugouAudioSourceProvider()
            .resolveDirect(hash: hash, albumID: String(track.album.id))
    }
}

/// Races an async operation against a deadline, returning nil when the
/// deadline wins. The losing operation is cancelled at the Swift level;
/// work it already handed to shared engines keeps its own timeouts.
/// Used to keep a slow resolution stage (the LX ladder, whose engine
/// allows 25 s per quality tier) from stalling a whole playback chain.
enum ResolutionRace {
    static func run<T: Sendable>(
        seconds: TimeInterval,
        operation: @escaping @Sendable () async -> T?
    ) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { await operation() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}

/// The kuwo.cn cookie + `secret` pair the web playUrl flow needs,
/// fetched once and reused for a few minutes: every track resolution
/// would otherwise cost an extra page load.
private actor KuwoWebSession {
    static let shared = KuwoWebSession()
    static let desktopUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
        + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36"

    private var cached: (cookie: String, secret: String, fetchedAt: Date)?

    func credentials(rid: String) async -> (cookie: String, secret: String)? {
        if let cached, Date().timeIntervalSince(cached.fetchedAt) < 600 {
            return (cached.cookie, cached.secret)
        }
        guard let pageURL = URL(string: "https://www.kuwo.cn/play_detail/\(rid)") else { return nil }
        var request = URLRequest(url: pageURL)
        request.timeoutInterval = 10
        request.setValue(Self.desktopUserAgent, forHTTPHeaderField: "User-Agent")
        // URLSession stores the response's cookies in the shared
        // storage; the Hm_Iuvt cookie is the one the secret derives from.
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              let url = http.url
        else { return nil }
        let cookies = HTTPCookieStorage.shared.cookies(for: url) ?? []
        guard let token = cookies.first(where: { $0.name.hasPrefix("Hm_Iuvt") }),
              let secret = KuwoWebSecret.makeSecret(cookieName: token.name, cookieValue: token.value)
        else { return nil }
        let header = cookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
        cached = (header, secret, Date())
        return (header, secret)
    }
}

/// Port of the kuwo.cn web player's request-signing cipher (the same
/// algorithm yt-dlp and the open-source audio-get project implement):
/// the `secret` header is derived from the `Hm_Iuvt_…` cookie value,
/// keyed by the cookie's own name, with a random salt appended as hex.
/// All arithmetic is float64, mirroring the original JavaScript —
/// including its parseInt-style reduction of the long numeric key.
private enum KuwoWebSecret {
    static func makeSecret(cookieName: String, cookieValue: String) -> String? {
        let numericKey = cookieName.unicodeScalars.map { String($0.value) }.joined()
        let step = numericKey.count / 5
        guard step > 0 else { return nil }
        var hashDigits = ""
        var i = 1
        while i <= 5, step * i < numericKey.count {
            let index = numericKey.index(numericKey.startIndex, offsetBy: step * i)
            hashDigits.append(numericKey[index])
            i += 1
        }
        guard let keyHash = Double(hashDigits) else { return nil }
        let addend = (Double(cookieName.count) / 2.0).rounded(.up)
        let modulus = 2_147_483_647.0 // 2^31 - 1
        let salt = (Double.random(in: 0..<1) * 1e9).rounded()
            .truncatingRemainder(dividingBy: 1e8)
        var n = (calculateBaseNumber(numericKey, salt: salt) * keyHash + addend)
            .truncatingRemainder(dividingBy: modulus)
        var secret = ""
        for scalar in cookieValue.unicodeScalars {
            let mixed = Int(scalar.value) ^ Int((n / modulus * 255).rounded(.down))
            secret += String(format: "%02x", mixed)
            n = (keyHash * n + addend).truncatingRemainder(dividingBy: modulus)
        }
        secret += String(format: "%08x", Int(salt))
        return secret
    }

    /// JS `parseInt` over a digit string: the leading digits as a
    /// float64 (correctly rounded, like the original).
    private static func jsParseInt(_ string: String) -> Double {
        Double(String(string.prefix { $0.isNumber })) ?? 0
    }

    private static func calculateBaseNumber(_ base: String, salt: Double) -> Double {
        var string = base + String(Int(salt))
        while string.count > 10 {
            let sum = jsParseInt(String(string.prefix(10)))
                + jsParseInt(String(string.dropFirst(10)))
            if sum >= 1e21 {
                // JS switches to exponential notation at this magnitude;
                // Swift's shortest round-trip description has the same
                // shape ("1e+100"), and either parses back to `sum`.
                string = String(describing: sum)
            } else {
                string = String(format: "%.0f", sum)
            }
        }
        return Double(string) ?? 0
    }
}
