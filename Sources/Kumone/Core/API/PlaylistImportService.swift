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
    // Bisect E stubs: the real fetch/parse bodies are removed to
    // isolate the exit-65 build failure inside the import service.
    static func parseLink(_ raw: String) -> PlaylistImportLink? { nil }

    static func resolveShortLink(_ raw: String) async -> PlaylistImportLink? { nil }

    static func fetchNetEase(id: Int) async throws -> (name: String, tracks: [PlaylistImportSourceTrack]) {
        throw PlaylistImportError.fetchFailed("bisect")
    }

    static func fetchQQ(id: String) async throws -> (name: String, tracks: [PlaylistImportSourceTrack]) {
        throw PlaylistImportError.fetchFailed("bisect")
    }

    static func parseText(_ raw: String) -> [PlaylistImportSourceTrack] { [] }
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
of: "\\([^)]*\\)|（[^）]*）|\\[[^\\]]*\\]|]*】",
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
    /// Bisect C stub: the real matcher is removed to isolate the
    /// exit-65 build failure inside PlaylistImportService.swift.
    static func match(_ source: PlaylistImportSourceTrack,
                      config: PlaylistImportConfig) async -> Track? {
        nil
    }
}

// MARK: - Import runner

enum PlaylistImportRunner {
    /// Bisect D stub: the real runner is removed to isolate the
    /// exit-65 build failure inside PlaylistImportService.swift.
    static func run(
        sources: [PlaylistImportSourceTrack],
        existingTracks: [Track],
        config: PlaylistImportConfig,
        progress: @MainActor (Int, Int, PlaylistImportSourceTrack) -> Void,
        onImported: @MainActor (Track) -> Void
    ) async -> PlaylistImportOutcome {
        PlaylistImportOutcome()
    }
}
