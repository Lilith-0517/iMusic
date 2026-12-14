import Compression
import Foundation

/// Native lyric fetching for the non-NetEase platforms, mirroring the
/// endpoints KMusic uses (findings §7) and the public LX implementations:
///
/// - QQ: `fcg_query_lyric_new` with `nobase64=1` returns plain LRC.
/// - KuGou: the two-step lyrics.kugou.com search → download flow; the
///   download is base64, either plain LRC or KRC (XOR + zlib, converted
///   to LRC here, including the `[language:]` translation block).
/// - KuWo: the kuwo.cn openapi `lyric/getlyric` JSON (signed with the
///   same cookie + `secret` pair as the web playback flow) carries
///   timed lines; the newh5 `songinfoandlrc` JSON is the fallback.
///   Repeated timestamps are original/translation pairs (lx-music's
///   sortLrcArr).
/// - Migu: search results carry a plain-LRC `lrcUrl` (kept in
///   `Track.platformExtraID`); tracks saved before that fall back to the
///   MIGUM2.0 resourceinfo lookup by copyright id.
///
/// Every failure path returns nil; callers settle the lyric view on its
/// empty state instead of spinning.
enum PlatformLyricService {
    static func lyric(for track: Track) async -> LyricResponse? {
        guard track.platform != .netease, track.platformID != nil else { return nil }
        // Every request carries a 15 s timeout (see `data(for:)`), so a
        // hung platform settles as "no lyric" instead of spinning.
        let response: LyricResponse?
        do {
            switch track.platform {
            case .qq: response = try await qqLyric(track)
            case .kugou: response = try await kugouLyric(track)
            case .kuwo: response = try await kuwoLyric(track)
            case .migu: response = try await miguLyric(track)
            case .netease, .local: response = nil
            }
        } catch {
            return nil
        }
        // A body that parses to zero timed lines is no lyric at all.
        guard let response, let body = response.lrc?.lyric,
              !LyricsParser.parseLRC(body).isEmpty
        else { return nil }
        return response
    }

    // MARK: - QQ

    private static func qqLyric(_ track: Track) async throws -> LyricResponse? {
        guard let mid = track.platformID else { return nil }
        let url = "https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg"
            + "?songmid=\(mid)&format=json&nobase64=1&g_tk=5381"
        var request = URLRequest(url: URL(string: url)!)
        request.setValue("https://y.qq.com/portal/player.html", forHTTPHeaderField: "Referer")
        var body = try await text(for: request)
        // Some edges answer JSONP instead of JSON.
        if body.hasPrefix("MusicJsonCallback"),
           let open = body.firstIndex(of: "("), let close = body.lastIndex(of: ")") {
            body = String(body[body.index(after: open)..<close])
        }
        guard let data = body.data(using: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let lyric = object["lyric"] as? String, !lyric.isEmpty
        else { return nil }
        let trans = object["trans"] as? String
        return makeResponse(lrc: lyric, tlyric: trans?.isEmpty == false ? trans : nil)
    }

    // MARK: - KuGou

    private static func kugouLyric(_ track: Track) async throws -> LyricResponse? {
        guard let hash = track.platformID else { return nil }
        let searchURL = "http://lyrics.kugou.com/search?ver=1&man=yes&client=pc"
            + "&keyword=\(encode(track.name))&hash=\(hash)"
            + "&timelength=\(track.durationMS)&lrctxt=1"
        let search = try await json(for: kugouRequest(searchURL))
        let candidates = search["candidates"] as? [[String: Any]] ?? []
        // The first candidate is usually the official proposal, but not
        // always the right recording: prefer the candidate whose
        // duration is closest to the track's (candidates report
        // milliseconds), falling back to the first.
        let candidate = candidates.min { lhs, rhs in
            let lhsDelta = abs((intValue(lhs["duration"]) ?? 0) - track.durationMS)
            let rhsDelta = abs((intValue(rhs["duration"]) ?? 0) - track.durationMS)
            return lhsDelta < rhsDelta
        } ?? candidates.first
        guard let candidate,
              let id = stringValue(candidate["id"]),
              let accessKey = candidate["accesskey"] as? String
        else { return nil }
        let krctype = intValue(candidate["krctype"]) ?? 0
        let contenttype = intValue(candidate["contenttype"]) ?? 0
        let wantsKRC = krctype == 1 && contenttype != 1
        if wantsKRC,
           let raw = try await kugouLyricDownload(id: id, accessKey: accessKey, format: "krc"),
           let decoded = decodeKRC(raw),
           !LyricsParser.parseLRC(decoded.lyric).isEmpty {
            return makeResponse(lrc: decoded.lyric, tlyric: decoded.tlyric, romalrc: decoded.romaji)
        }
        // The same candidate also serves a plain-LRC download. It is
        // both the normal path for non-KRC candidates and the fallback
        // when a KRC payload decodes to nothing usable — the KRC
        // inflate has already silently failed on device once while
        // every off-device check passed, so no KuGou lyric should ever
        // depend on it alone.
        guard let raw = try await kugouLyricDownload(id: id, accessKey: accessKey, format: "lrc"),
              let lrc = String(data: raw, encoding: .utf8)
        else { return nil }
        return makeResponse(lrc: lrc)
    }

    private static func kugouLyricDownload(id: String, accessKey: String, format: String) async throws -> Data? {
        let url = "http://lyrics.kugou.com/download?ver=1&client=pc"
            + "&id=\(id)&accesskey=\(accessKey)&fmt=\(format)&charset=utf8"
        let download = try await json(for: kugouRequest(url))
        guard let content = download["content"] as? String else { return nil }
        return Data(base64Encoded: content, options: .ignoreUnknownCharacters)
    }

    private static func kugouRequest(_ url: String) -> URLRequest {
        var request = URLRequest(url: URL(string: url)!)
        request.setValue("1", forHTTPHeaderField: "KG-RC")
        request.setValue("expand_search_manager.cpp:852736169:451", forHTTPHeaderField: "KG-THash")
        request.setValue("KuGou2012-9020-ExpandSearchManager", forHTTPHeaderField: "User-Agent")
        return request
    }

    /// KRC payload: base64 → 4-byte "krc1" magic → XOR with the fixed
    /// 16-byte key → zlib inflate → `[start,dur]<off,dur,0>word…` lines.
    private static func decodeKRC(_ raw: Data) -> (lyric: String, tlyric: String?, romaji: String?)? {
        guard raw.count > 4 else { return nil }
        let key: [UInt8] = [0x40, 0x47, 0x61, 0x77, 0x5e, 0x32, 0x74, 0x47,
                            0x51, 0x36, 0x31, 0x2d, 0xce, 0xd2, 0x6e, 0x69]
        var bytes = [UInt8](raw.dropFirst(4))
        for index in bytes.indices { bytes[index] ^= key[index % 16] }
        guard let inflated = inflateKRC(Data(bytes)),
              let text = String(data: inflated, encoding: .utf8)
        else { return nil }
        return convertKRC(text)
    }

    /// The XORed KRC payload is a true RFC 1950 zlib stream (it starts
    /// `78 9c`, verified live against KuGou's servers), so the
    /// format-correct decode is raw DEFLATE past the 2-byte header
    /// (the trailing Adler-32 is simply never read by the raw decoder)
    /// — try that FIRST. The earlier order asked NSData and the raw
    /// decoder to fail on the headed stream before reaching it; every
    /// off-device replay said they fail cleanly, yet on device no
    /// KuGou lyric ever survived, so a headed-stream attempt returning
    /// a non-nil but wrong/empty result and being accepted as
    /// "decoded" is the standing explanation. The headed attempts stay
    /// as fallbacks for payloads that turn out not to be zlib-headed
    /// after all. The raw form is the Compression framework's ZLIB
    /// codec, the same one LXJSEngine.rawInflate uses.
    private static func inflateKRC(_ data: Data) -> Data? {
        if data.count > 2, data[data.startIndex] == 0x78,
           let output = rawInflateKRC(data.dropFirst(2)) {
            return output
        }
        if let output = try? (data as NSData).decompressed(using: .zlib) {
            return output as Data
        }
        return rawInflateKRC(data)
    }

    private static func rawInflateKRC(_ data: Data) -> Data? {
        for multiplier in [10, 40, 160] {
            let capacity = data.count * multiplier + 65_536
            guard capacity <= 64 * 1024 * 1024 else { return nil }
            var output = Data(count: capacity)
            let decoded = output.withUnsafeMutableBytes { outPtr -> Int in
                data.withUnsafeBytes { inPtr -> Int in
                    guard let outBase = outPtr.baseAddress, let inBase = inPtr.baseAddress else { return 0 }
                    return compression_decode_buffer(
                        outBase.assumingMemoryBound(to: UInt8.self), capacity,
                        inBase.assumingMemoryBound(to: UInt8.self), data.count,
                        nil, COMPRESSION_ZLIB)
                }
            }
            if decoded > 0, decoded < capacity {
                output.count = decoded
                return output
            }
        }
        return nil
    }

    /// KRC text → LRC, plus the `[language:]` block's translation and
    /// romaji lines (arrays of per-word strings, one entry per timed
    /// line), following lx-music's parseLyric.
    private static func convertKRC(_ rawText: String) -> (lyric: String, tlyric: String?, romaji: String?) {
        var text = rawText.replacingOccurrences(of: "\r", with: "")
        var translation: [String]?
        var romaji: [String]?
        let languagePattern = #"\[language:([\w=+\/]+)\]"#
        if let regex = try? NSRegularExpression(pattern: languagePattern),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let base64Range = Range(match.range(at: 1), in: text),
           let data = Data(base64Encoded: String(text[base64Range])),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let content = object["content"] as? [[String: Any]] {
            for item in content {
                guard let perLine = item["lyricContent"] as? [[String]] else { continue }
                let joined = perLine.map { $0.joined() }
                if (item["type"] as? Int) == 1 { translation = joined }
                if (item["type"] as? Int) == 0 { romaji = joined }
            }
            if let fullRange = Range(match.range, in: text) {
                text.removeSubrange(fullRange)
            }
        }

        var lrcLines: [String] = []
        var tLines: [String] = []
        var rLines: [String] = []
        var timedIndex = 0
        for line in text.components(separatedBy: "\n") {
            // Timed lines open with `[<startMs>,<durationMs>]`; metadata
            // (`[ti:]`, `[id:$…]`) and anything else is skipped.
            guard line.hasPrefix("["),
                  let comma = line.firstIndex(of: ","),
                  let close = line.firstIndex(of: "]"),
                  let startMS = Int(line[line.index(after: line.startIndex)..<comma])
            else { continue }
            let tag = timeTag(milliseconds: startMS)
            let body = String(line[line.index(after: close)...])
                .replacingOccurrences(of: #"<\d+,\d+,\d+>"#, with: "", options: .regularExpression)
            lrcLines.append(tag + decodeEntities(body))
            if let translation, timedIndex < translation.count, !translation[timedIndex].isEmpty {
                tLines.append(tag + decodeEntities(translation[timedIndex]))
            }
            if let romaji, timedIndex < romaji.count, !romaji[timedIndex].isEmpty {
                rLines.append(tag + decodeEntities(romaji[timedIndex]))
            }
            timedIndex += 1
        }
        return (lrcLines.joined(separator: "\n"),
                tLines.isEmpty ? nil : tLines.joined(separator: "\n"),
                rLines.isEmpty ? nil : rLines.joined(separator: "\n"))
    }

    // MARK: - KuWo

    private static func kuwoLyric(_ track: Track) async throws -> LyricResponse? {
        guard let rid = track.platformID else { return nil }
        if let response = await kuwoOpenAPILyric(rid: rid) { return response }
        return try await kuwoNewH5Lyric(rid: rid)
    }

    /// Primary: the kuwo.cn web player's own lyric endpoint, signed
    /// with the same cookie + `secret` pair as its playback flow
    /// (KuwoWebSession). Verified live against eight studio tracks
    /// across eras: every one returned its full timed lrclist, and
    /// repeat runs were deterministic.
    private static func kuwoOpenAPILyric(rid: String) async -> LyricResponse? {
        guard let credentials = await KuwoWebSession.shared.credentials(rid: rid) else { return nil }
        let url = "https://www.kuwo.cn/openapi/v1/www/lyric/getlyric?musicId=\(rid)"
        var request = URLRequest(url: URL(string: url)!)
        request.setValue(KuwoWebSession.desktopUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(credentials.cookie, forHTTPHeaderField: "Cookie")
        request.setValue(credentials.secret, forHTTPHeaderField: "secret")
        request.setValue("https://www.kuwo.cn/play_detail/\(rid)", forHTTPHeaderField: "Referer")
        guard let object = try? await json(for: request),
              let data = object["data"] as? [String: Any],
              let list = data["lrclist"] as? [[String: Any]], !list.isEmpty
        else { return nil }
        return kuwoResponse(fromLRCList: list)
    }

    /// Fallback: the newh5 endpoint this service used to rely on
    /// alone. Its edge pool answers 音乐查询失败 at random for valid
    /// rids — measured live, the same rid flips between that failure
    /// and a full lrclist across identical requests — so as the only
    /// stage it left practically every KuWo track without lyrics on
    /// device. Two attempts bound the cost while rescuing most of
    /// the flips; it stays only behind the openapi stage.
    private static func kuwoNewH5Lyric(rid: String) async throws -> LyricResponse? {
        for _ in 0 ..< 2 {
            let url = "http://m.kuwo.cn/newh5/singles/songinfoandlrc?musicId=\(rid)"
            guard let object = try? await json(for: URLRequest(url: URL(string: url)!)),
                  let data = object["data"] as? [String: Any],
                  let list = data["lrclist"] as? [[String: Any]], !list.isEmpty
            else { continue }
            if let response = kuwoResponse(fromLRCList: list) { return response }
        }
        return nil
    }

    /// Both KuWo lyric endpoints answer with the same timed-line
    /// list; the conversion lives here so the stages share it.
    private static func kuwoResponse(fromLRCList list: [[String: Any]]) -> LyricResponse? {
        let items: [(time: Double, text: String)] = list.compactMap { item in
            guard let text = item["lineLyric"] as? String else { return nil }
            let time = (item["time"] as? String).flatMap { Double($0) }
                ?? (item["time"] as? NSNumber)?.doubleValue
            return time.map { ($0, text) }
        }
        guard !items.isEmpty else { return nil }

        // lx-music's sortLrcArr: when a timestamp repeats, the pair is an
        // original line and its translation; the earlier line moves to
        // the translation list, retimed to the line before it.
        var main: [(time: Double, text: String)] = []
        var trans: [(time: Double, text: String)] = []
        var seen = Set<Double>()
        for item in items {
            if seen.contains(item.time) {
                guard main.count >= 2, let previous = main.popLast() else { continue }
                trans.append((time: main[main.count - 1].time, text: previous.text))
                main.append(item)
            } else {
                main.append(item)
                seen.insert(item.time)
            }
        }
        if !trans.isEmpty, main.count > trans.count, let last = main.popLast() {
            trans.append((time: main.last?.time ?? last.time, text: last.text))
        }
        // A split that flags a third of the song as "translation" without
        // the counts to back it up is a misread — trust the raw list.
        if Double(trans.count) > Double(main.count) * 0.3, main.count - trans.count > 6 {
            main = items
            trans = []
        }

        func lrcText(_ lines: [(time: Double, text: String)]) -> String {
            lines.map { timeTag(seconds: $0.time) + decodeEntities($0.text) }
                .joined(separator: "\n")
        }
        return makeResponse(lrc: lrcText(main), tlyric: trans.isEmpty ? nil : lrcText(trans))
    }

    // MARK: - Migu

    private static func miguLyric(_ track: Track) async throws -> LyricResponse? {
        var lrcUrl = track.platformExtraID
        // Search now packs the content id the playback resolver needs
        // ahead of the lyric URL, separated by U+0001 (see
        // PlatformSearchService.searchMigu); tracks saved before that
        // carry the bare URL.
        if let extra = lrcUrl, let separator = extra.firstIndex(of: "\u{1}") {
            lrcUrl = String(extra[extra.index(after: separator)...])
        }
        if lrcUrl?.hasPrefix("http") != true {
            lrcUrl = try await miguLyricURL(copyrightId: track.platformID)
        }
        guard let lrcUrl, let url = URL(string: lrcUrl) else { return nil }
        var request = URLRequest(url: url)
        request.setValue("https://app.c.nf.migu.cn/", forHTTPHeaderField: "Referer")
        request.setValue("0146921", forHTTPHeaderField: "channel")
        let body = try await text(for: request)
        guard body.contains("[") else { return nil }
        return makeResponse(lrc: body)
    }

    /// Fallback for tracks saved before search stored the lyric URL:
    /// MIGUM2.0 resourceinfo by copyright id carries `lrcUrl`.
    private static func miguLyricURL(copyrightId: String?) async throws -> String? {
        guard let copyrightId else { return nil }
        var request = URLRequest(
            url: URL(string: "https://c.musicapp.migu.cn/MIGUM2.0/v1.0/content/resourceinfo.do?resourceType=2")!
        )
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("resourceId=\(copyrightId)".utf8)
        let object = try await json(for: request)
        let resource = (object["resource"] as? [[String: Any]])?.first
        return (resource?["lrcUrl"] as? String) ?? (resource?["lyricUrl"] as? String)
    }

    // MARK: - Helpers

    private static func makeResponse(lrc: String, tlyric: String? = nil, romalrc: String? = nil) -> LyricResponse {
        LyricResponse(
            lrc: LyricResponse.LyricBody(lyric: lrc),
            tlyric: tlyric.map { LyricResponse.LyricBody(lyric: $0) },
            romalrc: romalrc.map { LyricResponse.LyricBody(lyric: $0) },
            yrc: nil, ytlrc: nil, yromalrc: nil,
            lyricUser: nil, transUser: nil, nolyric: nil, uncollected: nil
        )
    }

    private static func data(for request: URLRequest) async throws -> Data {
        var request = request
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw PlatformLyricError.http(http.statusCode)
        }
        return data
    }

    private static func json(for request: URLRequest) async throws -> [String: Any] {
        let data = try await data(for: request)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw PlatformLyricError.invalidResponse
        }
        return object
    }

    private static func text(for request: URLRequest) async throws -> String {
        let data = try await data(for: request)
        guard let text = String(data: data, encoding: .utf8) else {
            throw PlatformLyricError.invalidResponse
        }
        return text
    }

    private static func timeTag(milliseconds: Int) -> String {
        String(format: "[%02d:%02d.%03d]", milliseconds / 60_000, (milliseconds / 1_000) % 60, milliseconds % 1_000)
    }

    private static func timeTag(seconds: Double) -> String {
        let centis = Int(max(0, seconds) * 100 + 0.5)
        return String(format: "[%02d:%02d.%02d]", centis / 6_000, (centis / 100) % 60, centis % 100)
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

    /// Platform lyric bodies occasionally arrive HTML-escaped.
    private static func decodeEntities(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
    }
}

private enum PlatformLyricError: Error {
    case invalidResponse
    case http(Int)
}
