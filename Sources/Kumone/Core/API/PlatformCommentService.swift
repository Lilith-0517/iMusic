import CryptoKit
import Foundation

/// Comments for the non-NetEase platforms, mapped into the shared
/// `SongComment` model so the existing comments UI renders them
/// unchanged. Every endpoint below was verified live from the build
/// machine on 2026-12-04 with 周杰伦《晴天》 as the test track:
///
/// - QQ: two steps. The comment module keys threads by *numeric* song
///   id and refuses the songmid (code 10000), so
///   `fcg_play_single_song` converts mid → id first; then musicu.fcg
///   `music.globalComment.CommentReadServer/GetHotCommentList`
///   returns hot comments with avatar, nickname, praise count and
///   unix-second timestamps.
/// - KuWo: `ncomment.kuwo.cn/com.s?f=web&type=get_rec_comment`
///   returns the recommended (hot) comments keyed by rid, with a
///   total count.
/// - Migu: `MIGUM3.0/user/comment/stack` with `resourceType=2` and
///   `resourceId` = the track's contentId (packed into
///   `Track.platformExtraID` by search) returns `hotComments`,
///   `comments` and `commentNums`. Tracks saved before the packing
///   carry no contentId and report unsupported.
/// - KuGou: the comment list (`gateway.kugou.com/mcomment/v1/cmtlist`)
///   is keyed by `mixsongid` (= `album_audio_id`), not by the file
///   hash the app stores, so the hash is first matched through the
///   mobilecdn v3 search; the list call itself is an Android-signed
///   gateway request (MD5 over the sorted parameters between the
///   public client salt, the scheme KugouMusicApi documents).
///
/// A platform (or a single track) with no usable key reports
/// `.unsupported`, so the UI can say 该平台暂不支持评论 instead of
/// failing — or worse, showing another platform's thread. A platform
/// outage settles as an empty page, mirroring how
/// `PlatformLyricService` failures settle as "no lyric".
enum PlatformCommentService {
    enum Outcome {
        case page(SongCommentsPage)
        case unsupported
    }

    static func comments(for track: Track, limit: Int = 20) async -> Outcome {
        guard track.platform != .netease, track.platformID != nil else {
            return .unsupported
        }
        do {
            switch track.platform {
            case .qq:
                return .page(try await qqComments(mid: track.platformID!, limit: limit))
            case .kuwo:
                return .page(try await kuwoComments(rid: track.platformID!, limit: limit))
            case .migu:
                guard let contentID = miguContentID(for: track) else { return .unsupported }
                return .page(try await miguComments(contentID: contentID, limit: limit))
            case .kugou:
                return await kugouComments(track: track, limit: limit)
            case .netease, .local:
                return .unsupported
            }
        } catch {
            return .page(SongCommentsPage())
        }
    }

    // MARK: - QQ

    private static func qqComments(mid: String, limit: Int) async throws -> SongCommentsPage {
        let detailURL = "https://c.y.qq.com/v8/fcg-bin/fcg_play_single_song.fcg"
            + "?songmid=\(mid)&format=json&g_tk=5381&loginUin=0&hostUin=0"
            + "&inCharset=utf8&outCharset=utf-8&notice=0&platform=yqq&needNewCode=0"
        var detailRequest = URLRequest(url: URL(string: detailURL)!)
        detailRequest.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
        let detail = try await json(for: detailRequest)
        guard let song = (detail["data"] as? [[String: Any]])?.first,
              let songID = intValue(song["id"]), songID > 0
        else { throw PlatformCommentError.invalidResponse }

        let body: [String: Any] = [
            "comm": ["ct": 24, "cv": 4747474],
            "req_0": [
                "method": "GetHotCommentList",
                "module": "music.globalComment.CommentReadServer",
                "param": [
                    "BizId": String(songID), "BizType": 1, "LastCommentSeqNo": "",
                    "PageSize": limit, "PageNum": 0, "HotType": 1,
                    "WithAirborne": 0, "PicEnable": 1,
                ],
            ],
        ]
        var request = URLRequest(url: URL(string: "https://u.y.qq.com/cgi-bin/musicu.fcg")!)
        request.httpMethod = "POST"
        request.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let response = try await json(for: request)
        guard let module = response["req_0"] as? [String: Any],
              (intValue(module["code"]) ?? -1) == 0,
              let data = module["data"] as? [String: Any],
              let list = data["CommentList"] as? [String: Any],
              let comments = list["Comments"] as? [[String: Any]]
        else { throw PlatformCommentError.invalidResponse }
        let total = intValue(data["TotalCmNum"]) ?? intValue(list["Total"]) ?? comments.count
        return SongCommentsPage(hot: comments.map(mapQQComment), latest: [],
                                total: total, more: false)
    }

    private static func mapQQComment(_ raw: [String: Any]) -> SongComment {
        SongComment(
            id: stableID(stringValue(raw["CmId"]) ?? ""),
            nickname: raw["Nick"] as? String ?? "",
            avatarURL: (raw["Avatar"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            content: raw["Content"] as? String ?? "",
            time: intValue(raw["PubTime"]).map { Date(timeIntervalSince1970: TimeInterval($0)) },
            likedCount: intValue(raw["PraiseNum"]) ?? 0
        )
    }

    // MARK: - KuWo

    private static func kuwoComments(rid: String, limit: Int) async throws -> SongCommentsPage {
        let url = "http://ncomment.kuwo.cn/com.s?f=web&type=get_rec_comment"
            + "&uid=0&digest=15&page=1&rows=\(limit)&sid=\(encode(rid))"
        var request = URLRequest(url: URL(string: url)!)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let object = try await json(for: request)
        guard (object["result"] as? String) == "ok",
              let rows = object["rows"] as? [[String: Any]]
        else { throw PlatformCommentError.invalidResponse }
        let total = intValue(object["total"]) ?? rows.count
        return SongCommentsPage(hot: rows.map(mapKuwoComment), latest: [],
                                total: total, more: false)
    }

    private static func mapKuwoComment(_ raw: [String: Any]) -> SongComment {
        SongComment(
            id: stableID(stringValue(raw["id"]) ?? ""),
            nickname: raw["u_name"] as? String ?? "",
            avatarURL: (raw["u_pic"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            content: raw["msg"] as? String ?? "",
            time: (raw["time"] as? String).flatMap { wallClockDate($0, format: "yyyy-MM-dd HH:mm:ss") },
            likedCount: intValue(raw["like_num"]) ?? 0
        )
    }

    // MARK: - Migu

    /// The contentId search packed at the head of `platformExtraID`
    /// (before the U+0001 separator). Tracks saved before the packing
    /// carry the bare lyric URL there instead — that is not an id.
    private static func miguContentID(for track: Track) -> String? {
        guard let extra = track.platformExtraID, !extra.isEmpty else { return nil }
        let head = extra.components(separatedBy: "\u{1}").first ?? extra
        guard !head.isEmpty, !head.contains("/"), !head.contains(":") else { return nil }
        return head
    }

    private static func miguComments(contentID: String, limit: Int) async throws -> SongCommentsPage {
        let url = "https://app.c.nf.migu.cn/MIGUM3.0/user/comment/stack/v1.0"
            + "?pageSize=\(limit)&pageNum=1&resourceId=\(encode(contentID))&resourceType=2"
        var request = URLRequest(url: URL(string: url)!)
        request.setValue("Mozilla/5.0 (Linux; Android 11) AppleWebKit/534.30",
                         forHTTPHeaderField: "User-Agent")
        let object = try await json(for: request)
        guard (object["code"] as? String) == "000000",
              let data = object["data"] as? [String: Any]
        else { throw PlatformCommentError.invalidResponse }
        let hot = (data["hotComments"] as? [[String: Any]] ?? []).map(mapMiguComment)
        let latest = (data["comments"] as? [[String: Any]] ?? []).map(mapMiguComment)
        let total = intValue(data["commentNums"]) ?? (hot.count + latest.count)
        return SongCommentsPage(hot: hot, latest: latest, total: total, more: false)
    }

    private static func mapMiguComment(_ raw: [String: Any]) -> SongComment {
        let user = raw["user"] as? [String: Any]
        let avatar = (user?["middleIcon"] as? String)
            ?? (user?["smallIcon"] as? String)
            ?? (user?["bigIcon"] as? String)
        let likes = (raw["opNumItem"] as? [String: Any]).flatMap { intValue($0["thumbNum"]) } ?? 0
        return SongComment(
            id: stableID(stringValue(raw["commentId"]) ?? ""),
            nickname: user?["nickName"] as? String ?? "",
            avatarURL: avatar.flatMap { $0.isEmpty ? nil : $0 },
            content: raw["commentInfo"] as? String ?? "",
            time: (raw["commentTime"] as? String).flatMap { wallClockDate($0, format: "yyyy-MM-dd HH:mm") },
            likedCount: likes
        )
    }

    // MARK: - KuGou

    private static func kugouComments(track: Track, limit: Int) async -> Outcome {
        guard let hash = track.platformID else { return .unsupported }
        do {
            // Without a mixsongid the comment list cannot be keyed; a
            // track the v3 search cannot find by hash has no readable
            // thread, which is the honest unsupported state.
            guard let mixsongID = try await kugouMixSongID(for: track, hash: hash) else {
                return .unsupported
            }
            return .page(try await kugouCommentList(mixsongID: mixsongID, limit: limit))
        } catch {
            return .page(SongCommentsPage())
        }
    }

    /// The app stores KuGou's file hash, but the comment service keys
    /// on `album_audio_id` (the mixsongid). The mobilecdn v3 search —
    /// a public unsigned endpoint, verified live — carries both, so
    /// the track's own hash picks its row out of the results.
    private static func kugouMixSongID(for track: Track, hash: String) async throws -> String? {
        let keyword = encode(track.name + " " + (track.artists.first?.name ?? ""))
        let url = "http://mobilecdnbj.kugou.com/api/v3/search/song?format=json"
            + "&keyword=\(keyword)&page=1&pagesize=10&showtype=1"
        var request = URLRequest(url: URL(string: url)!)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let object = try await json(for: request)
        guard let data = object["data"] as? [String: Any],
              let info = data["info"] as? [[String: Any]]
        else { throw PlatformCommentError.invalidResponse }
        for item in info {
            guard let itemHash = item["hash"] as? String,
                  itemHash.caseInsensitiveCompare(hash) == .orderedSame
            else { continue }
            return stringValue(item["album_audio_id"])
        }
        return nil
    }

    /// The Android-signed comment list. The fixed `mid`/`code` values
    /// are the public client constants KMusic ships (findings §3.2);
    /// the signature is MD5(salt + sorted "k=v" pairs + salt) with
    /// the public Android salt, over an empty body.
    private static func kugouCommentList(mixsongID: String, limit: Int) async throws -> SongCommentsPage {
        var params: [String: String] = [
            "appid": "1005",
            "clientver": "20489",
            "clienttime": String(Int(Date().timeIntervalSince1970)),
            "code": "fc4be23b4e972707f36b8a828a93ba8a",
            "dfid": "-",
            "extdata": "0",
            "mid": "16249512204336365674023395779019",
            "mixsongid": mixsongID,
            "need_show_image": "1",
            "p": "1",
            "pagesize": String(limit),
            "show_classify": "1",
            "show_hotword_list": "1",
            "uuid": "-",
            "ver": "6",
        ]
        let salt = "OIlwieks28dk2k092lksi2UIkp"
        let joined = params.keys.sorted().map { "\($0)=\(params[$0]!)" }.joined()
        params["signature"] = Insecure.MD5.hash(data: Data((salt + joined + salt).utf8))
            .map { String(format: "%02x", $0) }.joined()
        let query = params.keys.sorted().map { "\($0)=\(encode(params[$0]!))" }
            .joined(separator: "&")
        var request = URLRequest(url: URL(string: "https://gateway.kugou.com/mcomment/v1/cmtlist?\(query)")!)
        request.httpMethod = "POST"
        request.setValue("Android15-1070-11083-46-0-DiscoveryDRADProtocol-wifi",
                         forHTTPHeaderField: "User-Agent")
        request.setValue("-", forHTTPHeaderField: "dfid")
        request.setValue(params["mid"]!, forHTTPHeaderField: "mid")
        request.setValue(params["clienttime"]!, forHTTPHeaderField: "clienttime")
        request.setValue("1", forHTTPHeaderField: "kg-rc")
        request.setValue("5d816a0", forHTTPHeaderField: "kg-thash")
        let object = try await json(for: request)
        guard intValue(object["status"]) == 1,
              let list = object["list"] as? [[String: Any]]
        else { throw PlatformCommentError.invalidResponse }
        let total = intValue(object["count"]) ?? list.count
        return SongCommentsPage(hot: list.map(mapKugouComment), latest: [],
                                total: total, more: false)
    }

    private static func mapKugouComment(_ raw: [String: Any]) -> SongComment {
        let like = raw["like"] as? [String: Any]
        return SongComment(
            id: intValue(raw["id"]) ?? stableID(stringValue(raw["id"]) ?? ""),
            userID: intValue(raw["user_id"]) ?? 0,
            nickname: raw["user_name"] as? String ?? "",
            avatarURL: (raw["user_pic"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            content: raw["content"] as? String ?? "",
            time: (raw["addtime"] as? String).flatMap { wallClockDate($0, format: "yyyy-MM-dd HH:mm:ss") },
            likedCount: like.flatMap { intValue($0["count"]) } ?? 0,
            ipLocation: (raw["location"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        )
    }

    // MARK: - Helpers

    /// Comment ids arrive as numbers on some platforms and as opaque
    /// strings on others (QQ's `CmId`); the shared model wants an Int.
    /// Numeric strings keep their value, anything else gets a stable
    /// FNV-1a hash so the same comment keeps the same id across loads.
    private static func stableID(_ raw: String) -> Int {
        if let numeric = Int(raw), numeric > 0 { return numeric }
        var hash: UInt32 = 2_166_136_261
        for byte in raw.utf8 {
            hash ^= UInt32(byte)
            hash &*= 16_777_619
        }
        return Int(hash % 2_000_000_000) + 1
    }

    /// KuWo and Migu report wall-clock times in Beijing time with no
    /// zone marker.
    private static func wallClockDate(_ value: String, format: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 8 * 3600)
        formatter.dateFormat = format
        return formatter.date(from: value)
    }

    private static func data(for request: URLRequest) async throws -> Data {
        var request = request
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw PlatformCommentError.http(http.statusCode)
        }
        return data
    }

    private static func json(for request: URLRequest) async throws -> [String: Any] {
        let data = try await data(for: request)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw PlatformCommentError.invalidResponse
        }
        return object
    }

    private static func encode(_ value: String) -> String {
        value.addingPercentEncoding(
            withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+="))
        ) ?? value
    }

    private static func intValue(_ value: Any?) -> Int? {
        switch value {
        case let int as Int: return int
        case let double as Double: return Int(double)
        case let string as String: return Int(string)
        case let number as NSNumber: return number.intValue
        default: return nil
        }
    }

    private static func stringValue(_ value: Any?) -> String? {
        switch value {
        case let string as String: return string
        case let number as NSNumber: return number.stringValue
        default: return nil
        }
    }
}

private enum PlatformCommentError: Error {
    case invalidResponse
    case http(Int)
}
