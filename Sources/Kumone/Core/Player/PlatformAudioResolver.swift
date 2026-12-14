import Foundation

/// Native playback-URL resolution for tracks that came from another
/// platform's search (Stage C): each platform's own anonymous public
/// flow. Since 1.10.0 this is the FIRST stage of every foreign track's
/// resolution chain (native → cross-platform match → LX script): the
/// platforms' own interfaces answer immediately when they can serve a
/// track at all, while an LX script's pooled backends are the slowest
/// and least reliable stage. A track its platform marks paid is
/// skipped (or refused) here and the chain moves on at once.
///
/// - QQ Music: the `vkey.GetVkeyServer` (CgiGetVkey) flow — anonymous,
///   keyed by songmid + the file's media mid. Anonymous issuance is
///   capped at 128k (320k/flac are refused even for free tracks), so
///   the fallback asks only for `M500` mp3, then `C400` m4a. Paid
///   tracks are refused with result 104003 at every quality. Filenames
///   must be built from the media mid: a songmid-built filename earns
///   a vkey for a file that does not exist and 404s on every CDN host.
/// - KuWo: the kuwo.cn web player's `playUrl` flow (cookie + `secret`
///   header), keyed by the track's own rid; the long-standing
///   `antiserver/convert_url` endpoint is the fallback. KuWo refuses
///   paid-catalog tracks on both anonymous paths (a placeholder clip
///   from convert_url, an explicit paid-content refusal from playUrl),
///   so those tracks fall through to the next stages.
/// - KuGou: the `getSongInfo.php?cmd=playInfo` flow keyed by the
///   track's own file hash (see `KugouAudioSourceProvider`): free
///   tracks get a real 128k stream URL, paid tracks an explicit
///   refusal. (The tracker-CDN flow it replaced answers errcode 20028
///   to anonymous requests and is dead.)
/// - Migu: the MIGUM3.0 PC listen flow (`strategy/pc/listen`), keyed by
///   the copyright id + content id the search parser stores. (The
///   trackmedia templates the REA findings inferred for Migu turned
///   out to be KuWo's CDN layout, not Migu's.)
enum PlatformAudioResolver {
    static func resolveNative(_ track: Track) async -> ResolvedAudioSource? {
        switch track.platform {
        case .qq: return await resolveQQ(track)
        case .kuwo:
            let resolved = await resolveKuwo(track)
            if resolved != nil {
                NativePlaybackDiagnostics.record("酷我原生解析成功", trackID: track.id)
            }
            return resolved
        case .kugou: return await resolveKugou(track)
        case .migu:
            let resolved = await resolveMigu(track)
            if resolved != nil {
                NativePlaybackDiagnostics.record("咪咕原生解析成功", trackID: track.id)
            }
            return resolved
        case .netease, .local: return nil
        }
    }

    // MARK: - QQ Music (vkey)

    private enum QQVkeyOutcome {
        case resolved(URL)
        case paid
        case failed
    }

    private static func resolveQQ(_ track: Track) async -> ResolvedAudioSource? {
        guard let songmid = track.platformID, !songmid.isEmpty else { return nil }
        // A track QQ already marks paid in its search metadata never
        // gets an anonymous vkey; don't spend the round trip.
        if track.platformPaid == true {
            NativePlaybackDiagnostics.record("QQ 原生解析失败：该歌曲需付费", trackID: track.id)
            return nil
        }
        var mediaMid = track.platformExtraID.flatMap { $0.isEmpty ? nil : $0 }
        if mediaMid == nil {
            // Tracks saved before the search parser stored the media
            // mid (or built by an import match that lacked it) fetch
            // the single-song info, which carries both the media mid
            // and the pay flags.
            let info = await qqSongInfo(songmid: songmid)
            if info?.payPlay == true {
                NativePlaybackDiagnostics.record("QQ 原生解析失败：该歌曲需付费", trackID: track.id)
                return nil
            }
            mediaMid = info?.mediaMid
        }
        guard let mediaMid else { return nil }
        let guid = String(Int.random(in: 1_000_000_000...9_999_999_999))
        // Anonymous issuance caps at 128k: M500 mp3 first, C400 m4a as
        // the alternate container. Higher tiers are refused even for
        // free tracks, so the old quality ladder only wasted requests.
        for filename in ["M500\(mediaMid).mp3", "C400\(mediaMid).aac"] {
            guard !Task.isCancelled else { return nil }
            switch await qqVkey(songmid: songmid, filename: filename, guid: guid) {
            case .resolved(let url):
                NativePlaybackDiagnostics.record("QQ 原生解析成功（128k）", trackID: track.id)
                return ResolvedAudioSource(id: .qq, displayName: AudioSourceID.qq.displayName, url: url)
            case .paid:
                NativePlaybackDiagnostics.record("QQ 原生解析失败：该歌曲需付费", trackID: track.id)
                return nil
            case .failed:
                continue
            }
        }
        return nil
    }

    /// The single-song info the comment service also uses: its payload
    /// carries the file's media mid and the track's pay flags.
    private static func qqSongInfo(songmid: String) async -> (mediaMid: String, payPlay: Bool)? {
        let urlString = "https://c.y.qq.com/v8/fcg-bin/fcg_play_single_song.fcg"
            + "?songmid=\(songmid)&format=json&g_tk=5381&loginUin=0&hostUin=0"
            + "&inCharset=utf8&outCharset=utf-8&notice=0&platform=yqq&needNewCode=0"
        var request = URLRequest(url: URL(string: urlString)!)
        request.timeoutInterval = 10
        request.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let song = (object["data"] as? [[String: Any]])?.first
        else { return nil }
        let mediaMid = (song["file"] as? [String: Any])?["media_mid"] as? String
        guard let mediaMid, !mediaMid.isEmpty else { return nil }
        let payPlay = ((song["pay"] as? [String: Any])?["pay_play"] as? Int) ?? 0
        return (mediaMid, payPlay != 0)
    }

    private static func qqVkey(songmid: String, filename: String, guid: String) async -> QQVkeyOutcome {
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
        guard let httpBody = try? JSONSerialization.data(withJSONObject: body) else { return .failed }
        request.httpBody = httpBody
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let req = object["req_0"] as? [String: Any],
              let dataObject = req["data"] as? [String: Any],
              let info = (dataObject["midurlinfo"] as? [[String: Any]])?.first
        else { return .failed }
        // 104003 is QQ's refusal for a track anonymous issuance may not
        // serve — in practice, a paid track. Any other non-zero result
        // (or an empty purl) is an ordinary failure.
        if let result = info["result"] as? Int, result == 104003 { return .paid }
        let sip = (dataObject["sip"] as? [String])?.first ?? "https://dl.stream.qqmusic.qq.com/"
        guard let purl = info["purl"] as? String, !purl.isEmpty,
              let url = URL(string: (sip + purl).replacingOccurrences(of: "http://", with: "https://"))
        else { return .failed }
        return .resolved(url)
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
        if track.platformPaid == true {
            NativePlaybackDiagnostics.record("酷狗原生解析失败：该歌曲需付费", trackID: track.id)
            return nil
        }
        guard let outcome = try? await KugouAudioSourceProvider().resolveDirectOutcome(hash: hash)
        else { return nil }
        switch outcome {
        case .resolved(let source):
            NativePlaybackDiagnostics.record("酷狗原生解析成功（128k）", trackID: track.id)
            return source
        case .paid:
            NativePlaybackDiagnostics.record("酷狗原生解析失败：该歌曲需付费", trackID: track.id)
            return nil
        case .unavailable:
            return nil
        }
    }
}

/// The native stage's most recent notable outcome, kept briefly in the
/// same spirit as `LXPlaybackDiagnostics` and scoped to its track: when
/// a foreign track fails everywhere, the players' message can name
/// what the native stage established — most importantly that the track
/// is paid on its own platform. Only definitive outcomes are recorded
/// (a success, or a paid refusal/skip); ordinary network failures stay
/// silent so they never mask a later stage's more specific reason.
/// The players consult this only after the LAST stage's (LX) outcome,
/// so a native note never masks what the later stages did.
enum NativePlaybackDiagnostics {
    private static let lock = NSLock()
    private static var stored: (note: String, trackID: Int, at: Date)?

    static func record(_ note: String, trackID: Int) {
        lock.lock()
        defer { lock.unlock() }
        stored = (note, trackID, Date())
    }

    static func recentNote(for trackID: Int) -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard let stored, stored.trackID == trackID,
              Date().timeIntervalSince(stored.at) < 120 else { return nil }
        return stored.note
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
/// would otherwise cost an extra page load. Shared with the KuWo
/// lyric fetch (PlatformLyricService), which signs its openapi
/// request with the same pair.
actor KuwoWebSession {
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
