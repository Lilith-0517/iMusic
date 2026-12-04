import Foundation

/// Playlist import for local playlists: take a shared NetEase/QQ
/// playlist (or a pasted text list), find the best playable copy of
/// every song across the app's platforms, and add those copies to a
/// local playlist. The matcher is deliberately boring — deterministic
/// scoring, hard time budgets — because an import can run to a hundred
/// songs and must always finish with an answer per song.

/// One song to import, as named by the source. Only title + artists are
/// known up front; the playable copy is what the matcher finds.
struct PlaylistImportSourceTrack: Hashable {
var title: String
var artists: [String]

var primaryArtist: String { artists.first ?? ""}
var artistDisplay: String { artists.joined(separator: " / ")}
}

struct PlaylistImportOutcome {
var imported: [Track] = []
var skippedCount = 0
/// Songs no enabled platform could serve a playable copy of, in
/// source order — the result sheet lists every one by name.
var failures: [PlaylistImportSourceTrack] = []
}

enum PlaylistImportError: LocalizedError {
case unrecognizedLink
case emptySource
case fetchFailed(String)

var errorDescription: String? {
switch self {
case.unrecognizedLink:
return String(localized: "无法识别这个链接，请粘贴网易云或 QQ 音乐的歌单链接")
case.emptySource:
return String(localized: "没有可导入的歌曲")
case.fetchFailed(let message):
return message
}
}
}

/// A playlist reference parsed out of whatever the user pasted (share
/// text wraps the link in prose, so parsing starts by finding the URL).
enum PlaylistImportLink {
case netease(Int)
case qq(String)
/// A bare numeric ID with no platform marker: tried as NetEase
/// first, then as QQ (both use numeric playlist ids).
case bareID(String)
}

// MARK: - Source fetching

enum PlaylistImportFetcher {
    /// Extracts the playlist reference from pasted text. Returns nil
    /// when nothing playlist-shaped is in there.
    ///
    /// The link parsing is deliberately plain substring work (no
    /// NSRegularExpression / NSRange bridging): find the marker,
    /// read the run of digits behind it.
    static func parseLink(_ raw: String) -> PlaylistImportLink? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.allSatisfy(\.isNumber) { return .bareID(text) }
        guard let urlString = firstURL(in: text) else { return nil }
        let lowered = urlString.lowercased()
        if lowered.contains("163.com") || lowered.contains("music.126.net") {
            guard let digits = digitsAfter("id=", in: urlString, needsSeparator: true),
                  let intID = Int(digits) else { return nil }
            return .netease(intID)
        }
        if lowered.contains("qq.com") {
            if let diss = digitsAfter("disstid=", in: urlString, needsSeparator: true) {
                return .qq(diss)
            }
            if let byID = digitsAfter("id=", in: urlString, needsSeparator: true) {
                return .qq(byID)
            }
            if let byPath = digitsAfter("/playlist/", in: urlString, needsSeparator: false) {
                return .qq(byPath)
            }
            if let byAlt = digitsAfter("__=", in: urlString, needsSeparator: true) {
                return .qq(byAlt)
            }
            return nil
        }
        return nil
    }

    /// NetEase short links (163cn.tv) redirect to the real playlist
    /// URL; following the redirect once is enough to parse the id out
    /// of the final address.
    static func resolveShortLink(_ raw: String) async -> PlaylistImportLink? {
        guard let urlString = firstURL(in: raw), let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let final = response.url?.absoluteString else { return nil }
        return parseLink(final)
    }

    /// The full track list of a NetEase playlist, in playlist order.
    /// The detail response embeds only part of the tracks on large
    /// playlists, so the remainder is filled in by id (the same
    /// paging `PlaylistContent` uses).
    static func fetchNetEase(id: Int) async throws -> (name: String, tracks: [PlaylistImportSourceTrack]) {
        let response: MusicAPI.PlaylistDetailResponse
        do {
            response = try await MusicAPI.playlistDetail(id: id)
        } catch {
            throw PlaylistImportError.fetchFailed(
                String(localized: "读取网易云歌单失败：\(error.localizedDescription)"))
        }
        let detail = response.playlist
        var tracks = detail.tracks
        let allIDs = detail.trackIds.map(\.id)
        if tracks.count < allIDs.count {
            let have = Set(tracks.map(\.id))
            let remaining = allIDs.filter { !have.contains($0) }
            for chunkStart in stride(from: 0, to: remaining.count, by: 500) {
                let chunk = Array(remaining.dropFirst(chunkStart).prefix(500))
                let part = try await MusicAPI.songDetails(ids: chunk)
                tracks += part.songs
            }
            var byID: [Int: Track] = [:]
            for track in tracks where byID[track.id] == nil {
                byID[track.id] = track
            }
            var ordered: [Track] = []
            ordered.reserveCapacity(allIDs.count)
            for wantedID in allIDs {
                if let track = byID[wantedID] {
                    ordered.append(track)
                }
            }
            tracks = ordered
        }
        var sourceTracks: [PlaylistImportSourceTrack] = []
        sourceTracks.reserveCapacity(tracks.count)
        for track in tracks {
            var artistNames: [String] = []
            for artist in track.artists {
                artistNames.append(artist.name)
            }
            sourceTracks.append(PlaylistImportSourceTrack(title: track.name, artists: artistNames))
        }
        return (detail.name, sourceTracks)
    }

    /// The full track list of a QQ Music playlist via the public
    /// `fcg_ucc_getcdinfo_byids_cp` endpoint (verified live: plain
    /// JSON with `format=json`, `cdlist[0].songlist` carries
    /// `songname` + `singer[].name` for the whole playlist at once).
    static func fetchQQ(id: String) async throws -> (name: String, tracks: [PlaylistImportSourceTrack]) {
        let url = "https://c.y.qq.com/qzone/fcg-bin/fcg_ucc_getcdinfo_byids_cp.fcg"
            + "?type=1&json=1&utf8=1&onlysong=0&disstid=\(id)&format=json&g_tk=5381"
            + "&loginUin=0&hostUin=0&inCharset=utf8&outCharset=utf-8&notice=0"
            + "&platform=yqq&needNewCode=0"
        var request = URLRequest(url: URL(string: url)!)
        request.timeoutInterval = 20
        request.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let object: [String: Any]
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            guard let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw PlaylistImportError.fetchFailed(String(localized: "读取 QQ 歌单失败：返回内容无法解析"))
            }
            object = parsed
        } catch let error as PlaylistImportError {
            throw error
        } catch {
            throw PlaylistImportError.fetchFailed(
                String(localized: "读取 QQ 歌单失败：\(error.localizedDescription)"))
        }
        guard let cdlist = object["cdlist"] as? [[String: Any]],
              let cd = cdlist.first,
              let songlist = cd["songlist"] as? [[String: Any]]
        else {
            throw PlaylistImportError.fetchFailed(
                String(localized: "读取 QQ 歌单失败：歌单不存在或未公开"))
        }
        var tracks: [PlaylistImportSourceTrack] = []
        tracks.reserveCapacity(songlist.count)
        for item in songlist {
            guard let name = item["songname"] as? String, !name.isEmpty else { continue }
            var singers: [String] = []
            if let singerList = item["singer"] as? [[String: Any]] {
                for singer in singerList {
                    if let singerName = singer["name"] as? String {
                        singers.append(singerName)
                    }
                }
            }
            tracks.append(PlaylistImportSourceTrack(title: name, artists: singers))
        }
        let playlistName = cd["dissname"] as? String ?? ""
        return (playlistName, tracks)
    }

    /// Text mode: one song per line, `歌名 - 歌手` or a bare `歌名`.
    /// The first separator splits title from artist; anything after it
    /// (including further separators) belongs to the artist side.
    static func parseText(_ raw: String) -> [PlaylistImportSourceTrack] {
        let separators = [" - ", " – ", " — ", " － ", "－"]
        return raw.components(separatedBy: .newlines).compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return nil }
            for separator in separators {
                if let range = trimmed.range(of: separator) {
                    let title = String(trimmed[..<range.lowerBound])
                        .trimmingCharacters(in: .whitespaces)
                    let artist = String(trimmed[range.upperBound...])
                        .trimmingCharacters(in: .whitespaces)
                    guard !title.isEmpty else { return nil }
                    return PlaylistImportSourceTrack(
                        title: title,
                        artists: artist.isEmpty ? [] : [artist])
                }
            }
            return PlaylistImportSourceTrack(title: trimmed, artists: [])
        }
    }

    // MARK: Parsing helpers

    /// The first http(s) URL in the text, cut at the first character
    /// that cannot appear in a pasted share link; falls back to the
    /// scheme-less host form ("music.163.com/playlist?id=…").
    private static func firstURL(in text: String) -> String? {
        for scheme in ["https://", "http://"] {
            if let start = text.range(of: scheme) {
                let tail = text[start.lowerBound...]
                var end = tail.endIndex
                for index in tail.indices {
                    let character = tail[index]
                    if character.isWhitespace || character == "\"" || character == "'"
                        || character == "<" || character == ">" {
                        end = index
                        break
                    }
                }
                return String(tail[..<end])
            }
        }
        for host in ["music.163.com", "y.qq.com"] {
            if let range = text.range(of: host) {
                let tail = text[range.lowerBound...].prefix { !$0.isWhitespace }
                return "https://" + String(tail)
            }
        }
        return nil
    }

    /// The run of digits immediately after `marker` ("id=48151623"
    /// yields "48151623"). With `needsSeparator`, the marker only
    /// counts as a query parameter when the character in front of it
    /// is `?`, `&` or `#`, so "disstid=" never satisfies an "id="
    /// lookup.
    private static func digitsAfter(_ marker: String, in text: String, needsSeparator: Bool) -> String? {
        var searchFrom = text.startIndex
        while let range = text.range(of: marker, range: searchFrom..<text.endIndex) {
            if needsSeparator {
                let before = range.lowerBound
                if before == text.startIndex {
                    searchFrom = range.upperBound
                    continue
                }
                let previous = text[text.index(before: before)]
                guard previous == "?" || previous == "&" || previous == "#" else {
                    searchFrom = range.upperBound
                    continue
                }
            }
            let digits = text[range.upperBound...].prefix { $0.isNumber }
            if !digits.isEmpty {
                return String(digits)
            }
            searchFrom = range.upperBound
        }
        return nil
    }
}

// MARK: - Text normalization

/// The comparisons behind matching and dedup. Everything funnels
/// through `key` (case/width/diacritic-folded, letters and digits
/// only), so "晴天（Live）", "晴天 (live)" and "晴天" compare the way a
/// human expects.
enum PlaylistTextNormalizer {
static func key(_ value: String) -> String {
let folded = value
.folding(options: [.caseInsensitive,.widthInsensitive,.diacriticInsensitive],
locale: nil)
.lowercased()
let keep = CharacterSet.letters.union(.decimalDigits)
return folded.unicodeScalars.filter { keep.contains($0)}.map(String.init).joined()
}

/// Title with bracketed suffixes removed — （Live）、(伴奏）、 are
/// packaging, not the song's name. Version *words* outside brackets
/// are handled by `versionTags` instead.
static func baseTitleKey(_ title: String) -> String {
let stripped = title.replacingOccurrences(
of: "\\([^)]*\\)|（[^）]*）|\\[[^\\]]*\\]|【[^】]*】",
with: "", options:.regularExpression)
return key(stripped)
}

/// Canonical non-original-version markers found in a title/album
/// string. A candidate carrying a marker the source doesn't have
/// is a different version of the song (live take, cover, backing
/// track…), not the original recording.
static func versionTags(of text: String) -> Set<String> {
let lowered = text.lowercased()
var tags = Set<String>()
let markers: [(needle: String, tag: String)] = [
("live", "live"), ("现场", "live"),
("翻唱", "cover"), ("cover", "cover"),
("伴奏", "backing"), ("纯音乐", "instrumental"), ("instrumental", "instrumental"),
("dj", "dj"), ("remix", "remix"), ("混音版", "remix"),
("加速", "altered"), ("降调", "altered"), ("升调", "altered"), ("慢摇", "altered"),
("钢琴版", "arranged"), ("吉他版", "arranged"), ("不插电", "arranged"),
("acoustic", "arranged"), ("demo", "demo"), ("片段", "snippet"), ("铃声", "snippet"),
]
for marker in markers where lowered.contains(marker.needle) {
tags.insert(marker.tag)
}
return tags
}
}

// MARK: - Matching

/// Settings snapshot taken once at import start, so a long import
/// scores every song against the same configuration.
struct PlaylistImportConfig {
/// Platforms to search, in preference order (NetEase first).
var platforms: [TrackPlatform]
var enabledSources: Set<AudioSourceID>
var enableUnblock: Bool
/// The user's playback quality setting (`AudioQuality.rawValue`),
/// asked of NetEase directly and used as the LX requested tier.
var qualityLevel: String
}

enum PlaylistImportMatcher {
/// Per-song wall-clock budget for the verification phase. The
/// searches and per-stage races below are all bounded well inside
/// it; the deadline is the backstop that keeps a pathological
/// song (dead backends everywhere) from stalling the whole import.
private static var perSongBudget: TimeInterval { 75}

/// Finds the best playable copy of one source song, or nil when no
/// enabled platform can serve one.
///
/// Scoring, in the user's priority order:
/// 1. **Playable** — a gate, not a score: candidates are
/// test-resolved through the same chain playback uses
/// (LX → native → providers for foreign tracks, songURL →
/// unblock for NetEase); only a real, non-trial URL counts.
/// 2. **原唱** — version tags first (a candidate with a Live/翻唱/
/// Cover/伴奏/纯音乐/DJ/Remix tag the source lacks is excluded
/// outright), then exact artist match over any-artist match
/// over no match.
/// 3. **Has lyrics** — checked through the app's lyric services,
/// but only among playable candidates (max 3), so it costs at
/// most a few requests per song.
/// 4. **Quality** — the tier the resolution actually delivered
/// (NetEase's reported level; for other sources the delivered
/// file format as a proxy: flac > m4a > mp3).
/// Remaining ties break by search order (platform preference,
/// then the platform's own ranking), so results are deterministic.
static func match(_ source: PlaylistImportSourceTrack,
config: PlaylistImportConfig) async -> Track? {
let deadline = Date().addingTimeInterval(perSongBudget)
let query = source.artists.isEmpty
? source.title
: "\(source.title) \(source.primaryArtist)"

// Search every enabled platform; a platform that errors simply
// contributes no candidates.
var candidates: [Candidate] = []
for (platformIndex, platform) in config.platforms.enumerated() {
guard !Task.isCancelled else { return nil}
let results = (try? await PlatformSearchService.searchSongs(
platform: platform, keywords: query, limit: 8)) ?? []
for (searchIndex, track) in results.enumerated() {
if let candidate = Candidate(track: track, source: source,
platformIndex: platformIndex,
searchIndex: searchIndex) {
candidates.append(candidate)
}
}
}
let ranked = candidates.sorted(by: Candidate.rankedBefore)
guard !ranked.isEmpty else { return nil}
let bestArtistScore = ranked.map(\.artistScore).max() ?? 0

// Verification phase: walk the ranking, test-resolving until
// three playable candidates are known (or the ranking runs
// out). Lyrics are fetched per playable candidate so the
// final pick can prefer one that has them.
var verified: [(candidate: Candidate, tier: Int, hasLyrics: Bool)] = []
for candidate in ranked.prefix(6) {
if verified.count >= 3 || Date() > deadline || Task.isCancelled { break}
guard let tier = await testResolve(candidate.track, config: config) else { continue}
let lyrics = await hasLyrics(candidate.track)
verified.append((candidate, tier, lyrics))
// Early exit: a top-artist-match candidate that is
// playable AND has lyrics cannot be beaten — higher
// priorities are already maxed, and quality only breaks
// ties among equals on both.
if lyrics, candidate.artistScore == bestArtistScore,
candidate.tagsMatch, verified.count == 1 {
break
}
}
guard let best = verified.sorted(by: { a, b in
if a.candidate.artistScore != b.candidate.artistScore {
return a.candidate.artistScore > b.candidate.artistScore
}
if a.hasLyrics != b.hasLyrics { return a.hasLyrics}
if a.tier != b.tier { return a.tier > b.tier}
return Candidate.rankedBefore(a.candidate, b.candidate)
}).first else { return nil}
return best.candidate.track
}

/// A search result that survived the cheap filters, with its
/// pre-resolution scores.
private struct Candidate {
let track: Track
/// 2 = primary artist matches, 1 = some artist matches (or the
/// source names no artist), 0 = no artist in common.
let artistScore: Int
/// The candidate's version tags equal the source's.
let tagsMatch: Bool
/// Normalized full titles identical (not just the base title).
let titleExact: Bool
let platformIndex: Int
let searchIndex: Int

init?(track: Track, source: PlaylistImportSourceTrack,
platformIndex: Int, searchIndex: Int) {
// The song itself must match: same base title.
guard PlaylistTextNormalizer.baseTitleKey(track.name)
== PlaylistTextNormalizer.baseTitleKey(source.title) else { return nil}
// A version the source doesn't claim to be is not the
// original recording — exclude, don't just penalize.
let sourceTags = PlaylistTextNormalizer.versionTags(of: source.title)
let candidateTags = PlaylistTextNormalizer.versionTags(
of: track.name + " " + track.album.name)
guard candidateTags.isSubset(of: sourceTags) else { return nil}
self.track = track
self.tagsMatch = candidateTags == sourceTags
self.titleExact = PlaylistTextNormalizer.key(track.name)
== PlaylistTextNormalizer.key(source.title)
if source.artists.isEmpty {
self.artistScore = 1
} else {
let sourceKeys = source.artists.map(PlaylistTextNormalizer.key)
let candidateKeys = track.artists.map { PlaylistTextNormalizer.key($0.name)}
if let first = candidateKeys.first, first == sourceKeys.first {
self.artistScore = 2
} else if candidateKeys.contains(where: { sourceKeys.contains($0)}) {
self.artistScore = 1
} else {
self.artistScore = 0
}
}
self.platformIndex = platformIndex
self.searchIndex = searchIndex
}

static func rankedBefore(_ a: Candidate, _ b: Candidate) -> Bool {
if a.artistScore != b.artistScore { return a.artistScore > b.artistScore}
if a.tagsMatch != b.tagsMatch { return a.tagsMatch}
if a.titleExact != b.titleExact { return a.titleExact}
if a.platformIndex != b.platformIndex { return a.platformIndex < b.platformIndex}
return a.searchIndex < b.searchIndex
}
}

// MARK: Playability (test-resolve)

/// Runs the candidate through the player's own resolution chain
/// and returns the delivered quality tier, or nil when nothing in
/// the chain can serve it. Every slow stage is raced — the LX
/// engine alone allows 60 s per request, far too long to leave
/// unbounded inside an import.
private static func testResolve(_ track: Track,
config: PlaylistImportConfig) async -> Int? {
if track.platform == .netease {
if let data = try? await MusicAPI.songURLRetrying(ids: [track.id], level: config.qualityLevel).first,
let urlString = data.url, URL(string: urlString) != nil,
data.freeTrialInfo == nil {
return neteaseTier(level: data.level, br: data.br)
}
guard config.enableUnblock else { return nil}
let resolved = await ResolutionRace.run(seconds: 20) {
await UnblockService.resolve(track, enabledSources: config.enabledSources,
excluding: []).source
}
return resolved.map { foreignTier(url: $0.url)}
}
// Foreign tracks mirror the players' order (Migu native-first,
// everything else LX-first), then the provider chain.
if track.platform == .migu {
if let native = await PlatformAudioResolver.resolveNative(track) {
return foreignTier(url: native.url)
}
if let lx = await ResolutionRace.run(seconds: 30, operation: {
try? await LXAudioSourceProvider().resolve(track: track)
}) {
return foreignTier(url: lx.url)
}
} else {
if let lx = await ResolutionRace.run(seconds: 20, operation: {
try? await LXAudioSourceProvider().resolve(track: track)
}) {
return foreignTier(url: lx.url)
}
if let native = await ResolutionRace.run(seconds: 30, operation: {
await PlatformAudioResolver.resolveNative(track)
}) {
return foreignTier(url: native.url)
}
}
let resolved = await ResolutionRace.run(seconds: 20) {
await UnblockService.resolve(
track,
enabledSources: config.enabledSources.union([.lx]),
excluding: [.lx]).source
}
return resolved.map { foreignTier(url: $0.url)}
}

/// Quality tier from what NetEase actually served: its reported
/// level, with bitrate as the fallback signal.
private static func neteaseTier(level: String?, br: Int) -> Int {
switch level {
case "jymaster": return 7
case "hires": return 6
case "lossless": return 5
case "exhigh": return 4
case "higher": return 3
case "standard": return 2
default:
if br >= 900_000 { return 5 }
if br >= 320_000 { return 4 }
if br >= 192_000 { return 3 }
return 2
}
}

/// Quality tier for non-NetEase resolutions, where the chain
/// reports only a URL: the delivered format is the honest proxy
/// (flac ≈ lossless tier, m4a above plain mp3).
private static func foreignTier(url: URL) -> Int {
switch url.pathExtension.lowercased() {
case "flac": return 5
case "m4a", "aac": return 3
default: return 2
}
}

// MARK: Lyrics

/// Whether the app's lyric services return usable lyrics for this
/// track — the same gate the lyric view applies (a response that
/// parses to zero timed lines counts as no lyrics).
private static func hasLyrics(_ track: Track) async -> Bool {
if track.platform == .netease {
let found = await ResolutionRace.run(seconds: 12) { () async -> Bool? in
guard let response = try? await MusicAPI.lyric(id: track.id),
let body = response.lrc?.lyric,
!LyricsParser.parseLRC(body).isEmpty
else { return nil}
return true
}
return found ?? false
}
let found = await ResolutionRace.run(seconds: 15) { () async -> Bool? in
await PlatformLyricService.lyric(for: track) != nil ? true : nil
}
return found ?? false
}
}

// MARK: - Import runner

enum PlaylistImportRunner {
/// Imports `sources` one by one (sequentially — the platforms and
/// the LX engine are shared resources, and sequential progress is
/// honest progress). `onImported` fires per added track so the
/// caller can write it to the store immediately; a cancelled
/// import keeps whatever already landed.
static func run(
sources: [PlaylistImportSourceTrack],
existingTracks: [Track],
config: PlaylistImportConfig,
progress: @MainActor (Int, Int, PlaylistImportSourceTrack) -> Void,
onImported: @MainActor (Track) -> Void
) async -> PlaylistImportOutcome {
var outcome = PlaylistImportOutcome()
// Dedup table over (base title, primary artist). A source
// matches an entry when the titles match and either side
// names no artist or the primary artists match.
var known: [(titleKey: String, artistKey: String)] = existingTracks.map {
(PlaylistTextNormalizer.baseTitleKey($0.name),
PlaylistTextNormalizer.key($0.artists.first?.name ?? ""))
}
func isDuplicate(of source: PlaylistImportSourceTrack) -> Bool {
let titleKey = PlaylistTextNormalizer.baseTitleKey(source.title)
let artistKey = PlaylistTextNormalizer.key(source.primaryArtist)
return known.contains { entry in
entry.titleKey == titleKey
&& (artistKey.isEmpty || entry.artistKey.isEmpty || entry.artistKey == artistKey)
}
}

for (index, source) in sources.enumerated() {
guard !Task.isCancelled else { break}
await progress(index, sources.count, source)
if isDuplicate(of: source) {
outcome.skippedCount += 1
continue
}
if let track = await PlaylistImportMatcher.match(source, config: config) {
outcome.imported.append(track)
known.append((PlaylistTextNormalizer.baseTitleKey(track.name),
PlaylistTextNormalizer.key(track.artists.first?.name ?? "")))
await onImported(track)
} else {
outcome.failures.append(source)
}
}
return outcome
}
}
