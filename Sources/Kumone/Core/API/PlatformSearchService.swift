import CryptoKit
import Foundation

/// Song search against the other platforms KMusic covers natively
/// (findings §3): KuWo, KuGou, QQ Music and Migu, all through their
/// public, unsigned web endpoints. Results are normalized into `Track`
/// with the platform's native id kept in `platformID`, so playback can
/// go through the LX engine and local playlists/favorites can store
/// them like any other track.
enum PlatformSearchService {
    static func searchSongs(platform: TrackPlatform, keywords: String, limit: Int = 30) async throws -> [Track] {
        switch platform {
        case .netease:
            let result = try await MusicAPI.search(keywords, type: .songs, limit: limit)
            return result.songs ?? []
        case .kuwo: return try await searchKuwo(keywords, limit: limit)
        case .kugou: return try await searchKugou(keywords, limit: limit)
        case .qq: return try await searchQQ(keywords, limit: limit)
        case .migu: return try await searchMigu(keywords, limit: limit)
        case .local: return await LocalUploadStore.shared.search(keywords)
        }
    }

    // MARK: - KuWo

    private static func searchKuwo(_ keywords: String, limit: Int) async throws -> [Track] {
        let url = "https://search.kuwo.cn/r.s?client=kt&all=\(encode(keywords))"
            + "&uid=794762570&ver=kwplayer_ar_9.2.2.1&vipver=1&show_copyright_off=1&newver=1"
            + "&ft=music&cluster=0&strategy=2012&encoding=utf8&rformat=json&vermerge=1&mobi=1"
            + "&issubtitle=1&pn=0&rn=\(limit)"
        let object = try await jsonObject(url: url, userAgent: "okhttp/3.10.0")
        guard let list = object["abslist"] as? [[String: Any]] else {
            throw AudioSourceProviderError.invalidResponse
        }
        return list.compactMap { item in
            guard let musicRID = item["MUSICRID"] as? String,
                  let rid = musicRID.components(separatedBy: "_").last, !rid.isEmpty,
                  let name = item["SONGNAME"] as? String
            else { return nil }
            let artists = (item["ARTIST"] as? String ?? "")
                .components(separatedBy: "&")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .map { ArtistRef(id: 0, name: cleaned($0)) }
            var picUrl: String?
            if let pic = item["web_albumpic_short"] as? String, !pic.isEmpty {
                picUrl = "https://img1.kuwo.cn/star/albumcover/\(pic)"
            }
            return Track(
                id: Track.foreignID(platform: .kuwo, platformID: rid),
                name: cleaned(name),
                artists: artists,
                album: AlbumRef(
                    id: Int(item["ALBUMID"] as? String ?? "") ?? 0,
                    name: cleaned(item["ALBUM"] as? String ?? ""),
                    picUrl: picUrl
                ),
                durationMS: (intValue(item["DURATION"]) ?? 0) * 1_000,
                platform: .kuwo,
                platformID: rid
            )
        }
    }

    // MARK: - KuGou

    private static func searchKugou(_ keywords: String, limit: Int) async throws -> [Track] {
        let url = "https://songsearch.kugou.com/song_search_v2?keyword=\(encode(keywords))"
            + "&page=1&pagesize=\(limit)&userid=0&clientver=&platform=WebFilter"
            + "&filter=2&iscorrection=1&privilege_filter=0&area_code=1"
        let object = try await jsonObject(url: url, userAgent: nil)
        guard let data = object["data"] as? [String: Any],
              let list = data["lists"] as? [[String: Any]]
        else { throw AudioSourceProviderError.invalidResponse }
        return list.compactMap { item in
            guard let hash = item["FileHash"] as? String, !hash.isEmpty,
                  let name = item["SongName"] as? String
            else { return nil }
            var picUrl = item["Image"] as? String
            picUrl = picUrl?.replacingOccurrences(of: "{size}", with: "500")
                .replacingOccurrences(of: "http://", with: "https://")
            if picUrl?.isEmpty == true { picUrl = nil }
            return Track(
                id: Track.foreignID(platform: .kugou, platformID: hash),
                name: cleaned(name),
                artists: [ArtistRef(id: 0, name: cleaned(item["SingerName"] as? String ?? ""))],
                album: AlbumRef(
                    id: Int(item["AlbumID"] as? String ?? "") ?? 0,
                    name: cleaned(item["AlbumName"] as? String ?? ""),
                    picUrl: picUrl
                ),
                durationMS: (intValue(item["Duration"]) ?? 0) * 1_000,
                platform: .kugou,
                platformID: hash,
                platformPaid: (intValue(item["Privilege"]) ?? intValue(item["privilege"]))
                    .map { $0 > 0 }
            )
        }
    }

    // MARK: - QQ Music

    /// QQ's anonymous mobile search is risk-controlled: verified live
    /// on 2026-12-04 (100+ probe requests), requests from a flagged
    /// egress are answered probabilistically — genuine answers arrive
    /// in runs (~1.3–2.0 s, full result sets), while refused requests
    /// are short-circuited fast (~0.7–1.0 s) with a fabricated empty
    /// body that is structurally identical to a real response: HTTP
    /// 200, every item array empty, `meta.sum` 0, and `estimate_sum`
    /// replaced by a random value. The refusal wears two flavors —
    /// `req.code` 2001, or code 0 — and the code-0 flavor can zero
    /// its estimate too, so an empty primary answer can never be
    /// fully trusted. Request rate aggravates the refusals (rapid
    /// fire: 0/10 through; 6 s spacing: 6/8); UA, cookies/session
    /// reuse and keyword choice do not materially matter. The refusal
    /// used to flow through the parser as an empty list, so the UI
    /// claimed "no results" for songs that plainly exist. Strategy:
    /// retry the primary a few times (a mildly rate-limited client
    /// does get through), then let the smartbox suggestion endpoint —
    /// which answers anonymously and was 10/10 under the same probe
    /// load — arbitrate: its hits (enriched to full song metadata via
    /// `fcg_play_single_song`) are the results, its own empty answer
    /// confirms a genuine no-hit, and only a refusal it cannot rescue
    /// throws, so the UI can show an honest failure.
    private enum QQSearchOutcome {
        case results([Track])
        case empty
        case refused
    }

    private static func searchQQ(_ keywords: String, limit: Int) async throws -> [Track] {
        var sawRefusal = false
        attempts: for attempt in 0 ..< 3 {
            if attempt > 0 {
                try? await Task.sleep(nanoseconds: 600_000_000)
            }
            guard let outcome = try? await searchQQPrimary(keywords, limit: limit) else {
                sawRefusal = true
                continue
            }
            switch outcome {
            case .results(let tracks):
                return tracks
            case .empty:
                // The primary answered empty — but the code-0 refusal
                // flavor can look exactly like this, so the answer is
                // only believed once the fallback agrees below.
                break attempts
            case .refused:
                sawRefusal = true
            }
        }
        let fallback = try? await searchQQSmartbox(keywords, limit: limit)
        if let fallback, !fallback.isEmpty { return fallback }
        if fallback == nil, sawRefusal { throw AudioSourceProviderError.invalidResponse }
        return []
    }

    private static func searchQQPrimary(_ keywords: String, limit: Int) async throws -> QQSearchOutcome {
        let body: [String: Any] = [
            "comm": ["ct": "19", "cv": "1859", "uin": "0"],
            "req": [
                "method": "DoSearchForQQMusicMobile",
                "module": "music.search.SearchCgiService",
                "param": [
                    "grp": 1,
                    "num_per_page": limit,
                    "page_num": 1,
                    "query": keywords,
                    "search_type": 0,
                ],
            ],
        ]
        var request = URLRequest(url: URL(string: "https://u.y.qq.com/cgi-bin/musicu.fcg")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("QQMusic 14090508(android 12)", forHTTPHeaderField: "User-Agent")
        request.setValue("https://y.qq.com", forHTTPHeaderField: "Referer")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let object = try await jsonObject(request: request)
        guard let req = object["req"] as? [String: Any],
              let data = req["data"] as? [String: Any],
              let bodyObject = data["body"] as? [String: Any],
              let list = bodyObject["item_song"] as? [[String: Any]]
        else { throw AudioSourceProviderError.invalidResponse }
        if !list.isEmpty {
            return .results(list.compactMap { qqTrack(from: $0) })
        }
        // Empty item list: a refusal usually carries a non-zero code,
        // or an estimate claiming matches exist that were not
        // returned. The code-0 flavor with a zeroed estimate is
        // indistinguishable from a genuine no-hit at this level —
        // the caller lets the fallback arbitrate those.
        let code = intValue(req["code"]) ?? 0
        let meta = data["meta"] as? [String: Any]
        let estimate = intValue(meta?["estimate_sum"]) ?? 0
        return (code != 0 || estimate > 0) ? .refused : .empty
    }

    /// Fallback for when the primary search stays refused: QQ's
    /// smartbox suggestion endpoint still answers anonymously
    /// (verified live 2026-12-04), but its song hits carry only
    /// mid/name/singer, so each one is enriched through the same
    /// `fcg_play_single_song` payload the playback resolver and the
    /// comment service already rely on.
    private static func searchQQSmartbox(_ keywords: String, limit: Int) async throws -> [Track] {
        let url = "https://c.y.qq.com/splcloud/fcgi-bin/smartbox_new.fcg"
            + "?key=\(encode(keywords))&format=json"
        let object = try await jsonObject(url: url, userAgent: "Mozilla/5.0", referer: "https://y.qq.com")
        guard let data = object["data"] as? [String: Any],
              let song = data["song"] as? [String: Any],
              let items = song["itemlist"] as? [[String: Any]]
        else { return [] }
        var seen = Set<String>()
        let mids = items.compactMap { $0["mid"] as? String }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
        var tracks: [Track] = []
        for mid in mids.prefix(limit) {
            if let track = await qqEnrichedTrack(mid: mid) {
                tracks.append(track)
            }
        }
        return tracks
    }

    private static func qqEnrichedTrack(mid: String) async -> Track? {
        let urlString = "https://c.y.qq.com/v8/fcg-bin/fcg_play_single_song.fcg"
            + "?songmid=\(mid)&format=json&g_tk=5381&loginUin=0&hostUin=0"
            + "&inCharset=utf8&outCharset=utf-8&notice=0&platform=yqq&needNewCode=0"
        var request = URLRequest(url: URL(string: urlString)!)
        request.timeoutInterval = 10
        request.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
        guard let object = try? await jsonObject(request: request),
              let song = (object["data"] as? [[String: Any]])?.first
        else { return nil }
        return qqTrack(from: song)
    }

    /// One QQ song payload → Track. The search response's `item_song`
    /// entries and the `fcg_play_single_song` payload share this shape.
    private static func qqTrack(from item: [String: Any]) -> Track? {
        guard let mid = item["mid"] as? String, !mid.isEmpty,
              let name = (item["title"] as? String) ?? (item["name"] as? String)
        else { return nil }
        let singers = (item["singer"] as? [[String: Any]] ?? []).compactMap { singer in
            (singer["name"] as? String).map { ArtistRef(id: 0, name: cleaned($0)) }
        }
        let album = item["album"] as? [String: Any]
        let albumMid = album?["mid"] as? String
        let picUrl = albumMid.map {
            "https://y.gtimg.cn/music/photo_new/T002R300x300M000\($0).jpg"
        }
        let mediaMid = (item["file"] as? [String: Any])?["media_mid"] as? String
        let payPlay = (item["pay"] as? [String: Any]).flatMap { intValue($0["pay_play"]) }
        return Track(
            id: Track.foreignID(platform: .qq, platformID: mid),
            name: cleaned(name),
            artists: singers,
            album: AlbumRef(
                id: intValue(album?["id"]) ?? 0,
                name: cleaned(album?["name"] as? String ?? ""),
                picUrl: picUrl
            ),
            durationMS: (intValue(item["interval"]) ?? 0) * 1_000,
            platform: .qq,
            platformID: mid,
            platformExtraID: mediaMid,
            platformPaid: payPlay.map { $0 != 0 }
        )
    }

    // MARK: - Migu

    private static func searchMigu(_ keywords: String, limit: Int) async throws -> [Track] {
        // The jadeite v3 gateway rejects unsigned requests outright
        // (HTTP 403 with a `{"code":"403"}` body, which parses as JSON
        // and used to masquerade as "no results"). The signed request
        // below is the one lx-music uses (and the three hex constants
        // are the same ones sitting next to KMusic's Migu service in
        // the binary, findings §3.5): an MD5 over
        // keyword + signature salt + "yyapp2" + app salt + device id +
        // millisecond timestamp, sent as headers. Verified live from
        // this machine: unsigned → 403, signed → code "000000" with a
        // real `songResultData` payload.
        let deviceId = "963B7AA0D21511ED807EE5846EC87D20"
        let timestamp = String(Int(Date().timeIntervalSince1970 * 1_000))
        let signSource = keywords
            + "6cdc72a439cef99a3418d2a78aa28c73"
            + "yyapp2d16148780a1dcc7408e06336b98cfd50"
            + deviceId + timestamp
        let sign = Insecure.MD5.hash(data: Data(signSource.utf8))
            .map { String(format: "%02x", $0) }.joined()
        let searchSwitch = encode("{\"song\":1,\"album\":0,\"singer\":0,\"tagSong\":1,\"mvSong\":0,\"bestShow\":1,\"songlist\":0,\"lyricSong\":0}")
        let url = "https://jadeite.migu.cn/music_search/v3/search/searchAll"
            + "?isCorrect=0&isCopyright=1&searchSwitch=\(searchSwitch)"
            + "&pageSize=\(limit)&text=\(encode(keywords))&pageNo=1&sort=0&sid=USS"
        var request = URLRequest(url: URL(string: url)!)
        request.setValue("A_music_3.6.1", forHTTPHeaderField: "uiVersion")
        request.setValue(deviceId, forHTTPHeaderField: "deviceId")
        request.setValue(timestamp, forHTTPHeaderField: "timestamp")
        request.setValue(sign, forHTTPHeaderField: "sign")
        request.setValue("0146921", forHTTPHeaderField: "channel")
        request.setValue(
            "Mozilla/5.0 (Linux; U; Android 11.0.0; zh-cn; MI 11 Build/OPR1.170623.032) AppleWebKit/534.30 (KHTML, like Gecko) Version/4.0 Mobile Safari/534.30",
            forHTTPHeaderField: "User-Agent"
        )
        let object = try await jsonObject(request: request)
        // Response shape (verified live): `songResultData.resultList`
        // is an array of song *groups*, each itself an array; songs
        // carry `singerList`, a string `album`, relative `img1/2/3`
        // cover paths and a plain-LRC `lrcUrl`.
        guard (object["code"] as? String) == "000000",
              let resultData = object["songResultData"] as? [String: Any],
              let groups = resultData["resultList"] as? [[[String: Any]]]
        else { throw AudioSourceProviderError.invalidResponse }
        var seen = Set<String>()
        return groups.flatMap { $0 }.compactMap { item in
            guard let copyrightId = item["copyrightId"] as? String,
                  !copyrightId.isEmpty,
                  seen.insert(copyrightId).inserted,
                  let name = item["name"] as? String
            else { return nil }
            let singers = (item["singerList"] as? [[String: Any]] ?? []).compactMap { singer in
                (singer["name"] as? String).map { ArtistRef(id: 0, name: cleaned($0)) }
            }
            var picUrl = (item["img3"] as? String) ?? (item["img2"] as? String) ?? (item["img1"] as? String)
            if let pic = picUrl, !pic.hasPrefix("http") {
                picUrl = "https://d.musicapp.migu.cn" + pic
            }
            return Track(
                id: Track.foreignID(platform: .migu, platformID: copyrightId),
                name: cleaned(name),
                artists: singers,
                album: AlbumRef(
                    id: intValue(item["albumId"]) ?? 0,
                    name: cleaned(item["album"] as? String ?? ""),
                    picUrl: picUrl
                ),
                durationMS: durationMS(item["duration"]),
                platform: .migu,
                platformID: copyrightId,
                // The extra id packs two things the follow-up flows
                // need: the `contentId` (Migu's native playback flow
                // refuses requests without it) and the plain-LRC URL
                // (so the lyric loader needs no second lookup), joined
                // by U+0001 — a character that cannot appear in either
                // value. Consumers split on it; tracks saved before
                // this carry the bare lyric URL and still parse.
                platformExtraID: miguExtraID(item)
            )
        }
    }

    /// Migu extra-id packing: `contentId` + U+0001 + `lrcUrl`, either
    /// side optional; without a content id the bare lyric URL is kept.
    private static func miguExtraID(_ item: [String: Any]) -> String? {
        let contentId = item["contentId"] as? String
        let lrcUrl = item["lrcUrl"] as? String
        if let contentId, !contentId.isEmpty {
            return contentId + "\u{1}" + (lrcUrl ?? "")
        }
        return lrcUrl
    }

    // MARK: - Helpers

    private static func jsonObject(url: String, userAgent: String?, referer: String? = nil) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: url)!)
        if let userAgent { request.setValue(userAgent, forHTTPHeaderField: "User-Agent") }
        if let referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
        return try await jsonObject(request: request)
    }

    private static func jsonObject(request: URLRequest) async throws -> [String: Any] {
        let (data, _) = try await URLSession.shared.data(for: request)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AudioSourceProviderError.invalidResponse
        }
        return object
    }

    private static func encode(_ value: String) -> String {
        value.addingPercentEncoding(
            withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+="))
        ) ?? value
    }

    /// Platform responses mix `Int`, `Double` and numeric strings.
    private static func intValue(_ value: Any?) -> Int? {
        switch value {
        case let int as Int: return int
        case let double as Double: return Int(double)
        case let string as String: return Int(string)
        case let number as NSNumber: return number.intValue
        default: return nil
        }
    }

    /// Migu reports durations inconsistently: seconds, or an "mm:ss" string.
    private static func durationMS(_ value: Any?) -> Int {
        if let seconds = intValue(value) { return seconds * 1_000 }
        if let text = value as? String {
            let parts = text.split(separator: ":").compactMap { Int($0) }
            if parts.count == 2 { return (parts[0] * 60 + parts[1]) * 1_000 }
        }
        return 0
    }

    /// Search results from these endpoints arrive with light HTML escaping,
    /// and QQ (and occasionally KuWo) wraps the matched keywords in
    /// `<em>…</em>` highlight tags. Strip markup first — before entity
    /// decoding, so an escaped `&lt;em&gt;` still decodes to literal text —
    /// then decode the common entities.
    private static func cleaned(_ value: String) -> String {
        value
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
            .trimmingCharacters(in: .whitespaces)
    }
}
