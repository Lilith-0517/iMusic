import Foundation

struct KugouAudioSourceProvider: AudioSourceProvider {
    let id: AudioSourceID = .kugou
    let displayName = AudioSourceID.kugou.displayName

    private let httpClient: AudioSourceClient

    init(httpClient: AudioSourceClient = .shared) {
        self.httpClient = httpClient
    }

    func resolve(track: Track) async throws -> ResolvedAudioSource? {
        let query = AudioSourceTrackMatcher.keyword(for: track)
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let searchURL = "http://mobilecdn.kugou.com/api/v3/search/song?format=json&keyword=\(query)&page=1&pagesize=10"
        let data = try await httpClient.data(
            from: searchURL,
            source: id,
            operation: "search"
        )
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataObject = object["data"] as? [String: Any],
              let info = dataObject["info"] as? [[String: Any]]
        else { throw AudioSourceProviderError.invalidResponse }

        let matches = info.prefix(5).compactMap { item -> Song? in
            guard let hash = item["hash"] as? String,
                  let title = item["songname"] as? String,
                  let artist = item["singername"] as? String,
                  let duration = item["duration"] as? Int,
                  AudioSourceTrackMatcher.matches(
                    track: track,
                    title: title,
                    artist: artist,
                    durationMS: duration * 1_000
                  )
            else { return nil }
            let albumID = (item["album_id"] as? String) ?? String(item["album_id"] as? Int ?? 0)
            return Song(hash: hash, albumID: albumID)
        }
        guard let match = matches.first else { return nil }
        return try await resolveDirect(hash: match.hash, albumID: match.albumID)
    }

    /// The outcome of asking KuGou's own anonymous flow for one file
    /// hash. `.paid` is a definitive answer (the platform sells this
    /// track and serves nothing anonymously), distinct from an
    /// ordinary failure.
    enum DirectOutcome {
        case resolved(ResolvedAudioSource)
        case paid
        case unavailable
    }

    /// The native path for KuGou-platform tracks, whose `platformID`
    /// already is the file hash, so no name search is needed.
    func resolveDirect(hash: String, albumID: String) async throws -> ResolvedAudioSource? {
        // The album id belonged to the tracker-CDN request this flow
        // replaced; the playInfo flow keys on the hash alone.
        _ = albumID
        if case .resolved(let source) = try await resolveDirectOutcome(hash: hash) {
            return source
        }
        return nil
    }

    /// KuGou's `getSongInfo.php?cmd=playInfo` flow, verified live from
    /// a plain anonymous request: a free track (privilege 0) answers
    /// with the real 128k stream URL and full file size; a paid track
    /// (privilege 10) answers with an empty `url` and the refusal
    /// 「需要付费」. The tracker-CDN flow used before is dead — it
    /// answers errcode 20028 (fail_process "pkg") to every anonymous
    /// request — and the wwwapi getdata flow refuses anonymous
    /// callers with err 30020 (device-fingerprint risk control).
    func resolveDirectOutcome(hash: String) async throws -> DirectOutcome {
        let infoURL = "https://m.kugou.com/app/i/getSongInfo.php?cmd=playInfo&hash=\(hash)"
        let data = try await httpClient.data(
            from: infoURL,
            source: id,
            operation: "resolve-native"
        )
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw AudioSourceProviderError.invalidResponse }
        if let urlString = object["url"] as? String, !urlString.isEmpty,
           let url = URL(string: urlString) {
            return .resolved(ResolvedAudioSource(id: id, displayName: displayName, url: url))
        }
        let privilege = (object["privilege"] as? Int) ?? 0
        let payType = (object["pay_type"] as? Int) ?? 0
        if privilege > 0 || payType > 0 {
            return .paid
        }
        return .unavailable
    }

    private struct Song {
        let hash: String
        let albumID: String
    }
}
