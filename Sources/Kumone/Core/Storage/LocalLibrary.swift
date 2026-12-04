import Foundation
import ImageIO
import UniformTypeIdentifiers

/// How a local playlist's tracks are ordered on screen. Only the stored
/// order (`.defaultOrder`) is real data; every other case is a view over
/// it, recomputed on display, so sorting can never destroy the order the
/// user arranged by hand. Manual drag-reordering writes the stored order
/// itself and then displays as `.defaultOrder`.
enum LocalPlaylistSort: String, Codable, Hashable, CaseIterable {
    case defaultOrder
    case titleAsc, titleDesc
    case artistAsc, artistDesc
    case albumAsc
    case addedNewest, addedOldest
    case durationAsc, durationDesc

    var title: String {
        switch self {
        case .defaultOrder: return String(localized: "默认顺序")
        case .titleAsc: return String(localized: "标题 A–Z")
        case .titleDesc: return String(localized: "标题 Z–A")
        case .artistAsc: return String(localized: "歌手 A–Z")
        case .artistDesc: return String(localized: "歌手 Z–A")
        case .albumAsc: return String(localized: "专辑 A–Z")
        case .addedNewest: return String(localized: "加入时间：最新在前")
        case .addedOldest: return String(localized: "加入时间：最早在前")
        case .durationAsc: return String(localized: "时长：短→长")
        case .durationDesc: return String(localized: "时长：长→短")
        }
    }

    /// The string key the alphabetical sorts order by — the very key
    /// `LocalPlaylist.sortedTracks` compares — or nil when the sort is
    /// not alphabetical (and so shows no A–Z index bar).
    var indexKey: ((Track) -> String)? {
        switch self {
        case .titleAsc, .titleDesc: return { $0.name }
        case .artistAsc, .artistDesc: return { $0.artists.first?.name ?? "" }
        case .albumAsc: return { $0.album.name }
        default: return nil
        }
    }

    /// Whether an alphabetical sort runs Z→A (the index strip follows
    /// the displayed order).
    var isAlphabeticalDescending: Bool {
        self == .titleDesc || self == .artistDesc
    }
}

/// Text comparison for the alphabetical sorts and the A–Z index,
/// over a Latin transliteration of the whole field (ICU
/// `Any-Latin; Latin-ASCII` via CFStringTransform): Chinese
/// characters read as pinyin, Japanese kana as romaji, Korean
/// Hangul and Cyrillic romanized, accented Latin folded to its
/// base letters. Every language with a Latin reading takes part
/// in the A–Z order. (A raw unicode comparison would order by
/// codepoint — stroke/radical order for Han — which reads as
/// random; and the previous first-character-only reading sent
/// every title that wasn't Chinese or English to "#".)
enum TransliteratedTextCompare {
    /// The transliterated form of a field — the string the
    /// alphabetical sorts actually order by, and the one the
    /// index letter is read from, so the two can never disagree.
    static func transliteratedKey(for key: String) -> String {
        key.applyingTransform(StringTransform("Any-Latin; Latin-ASCII"), reverse: false) ?? key
    }

    /// Ordering over two already-transliterated keys: a plain
    /// lexicographic comparison of the folded (diacritic-stripped,
    /// lowercased) keys — one merged order over the whole key,
    /// every title taking its place by the letters of its reading
    /// whatever its original script, ties falling through to the
    /// key's later characters. This deliberately avoids a locale
    /// collator. The previous implementation compared through the
    /// `en_US_POSIX` collator, whose primary weights follow
    /// codepoint order, and the case-insensitive option does not
    /// change those weights: every key starting with an uppercase
    /// letter — an untouched Latin title — sorted before every
    /// key starting with a lowercase one, and transliteration
    /// output is lowercase, so Latin-script titles formed one
    /// block and the transliterated titles another, each ordered
    /// internally but never interleaved. (Reproduced against
    /// ICU: its `en_US_POSIX` collator orders the sample titles
    /// exactly as the device did.)
    static func compareKeys(_ a: String, _ b: String) -> ComparisonResult {
        let foldedA = a.folding(options: .diacriticInsensitive, locale: nil).lowercased()
        let foldedB = b.folding(options: .diacriticInsensitive, locale: nil).lowercased()
        if foldedA == foldedB { return .orderedSame }
        return foldedA < foldedB ? .orderedAscending : .orderedDescending
    }

    static func compare(_ a: String, _ b: String) -> ComparisonResult {
        compareKeys(transliteratedKey(for: a), transliteratedKey(for: b))
    }

    static func ascending(_ a: String, _ b: String) -> Bool {
        compare(a, b) == .orderedAscending
    }

    /// The A–Z index letter for a sort key: the first Latin
    /// letter of its transliteration — leading digits or
    /// punctuation don't hide a letter that comes later. Only a
    /// key whose transliteration contains no letters at all
    /// (symbols, emoji, digits alone) groups under "#".
    static func indexLetter(for key: String) -> String {
        for character in transliteratedKey(for: key).uppercased() {
            if ("A"..."Z").contains(character) { return String(character) }
        }
        return "#"
    }
}

/// The A–Z index bar model for alphabetically sorted track lists:
/// which letters the strip shows, which have entries, and where a
/// letter jump lands.
enum AlphabetIndex {
    /// The strip in display order — A→Z, or Z→A for descending sorts
    /// so it matches the on-screen order — with "#" always last; nil
    /// when the sort is not alphabetical.
    static func strip(for sort: LocalPlaylistSort) -> [String]? {
        guard sort.indexKey != nil else { return nil }
        let letters = (UInt8(ascii: "A")...UInt8(ascii: "Z")).map { String(UnicodeScalar($0)) }
        return (sort.isAlphabeticalDescending ? Array(letters.reversed()) : letters) + ["#"]
    }

    /// The letters that have at least one track in `tracks`.
    static func presentLetters(in tracks: [Track], sort: LocalPlaylistSort) -> Set<String> {
        guard let key = sort.indexKey else { return [] }
        return Set(tracks.map { TransliteratedTextCompare.indexLetter(for: key($0)) })
    }

    /// The first track in displayed order whose sort-key initial is
    /// `letter` — the jump target for that index entry.
    static func firstTrack(in tracks: [Track], sort: LocalPlaylistSort, letter: String) -> Track? {
        guard let key = sort.indexKey else { return nil }
        return tracks.first { TransliteratedTextCompare.indexLetter(for: key($0)) == letter }
    }
}

/// A local track collection the detail-page machinery (sorting,
/// reorder, import) can target: a user-created playlist, or the
/// 我喜欢的音乐 collection, which is not a playlist record.
enum LocalCollectionTarget: Hashable {
    case playlist(Int)
    case likedSongs
}

/// On-disk storage for user-picked playlist covers: the picked image is
/// decoded, downscaled and re-encoded as JPEG here, so the playlist
/// record only carries a file name and the original (possibly a 20 MB
/// photo) is never copied into the library.
enum PlaylistCoverStore {
    /// Cover-store owner id for 我喜欢的音乐's custom cover. Real
    /// playlist ids are negative and NetEase's positive, so 0 can
    /// never collide with a playlist's cover files.
    static let likedSongsCoverOwnerID = 0
    static var directory: URL {
        KumonePaths.applicationSupport.appendingPathComponent("playlist-covers", isDirectory: true)
    }

    static func fileURL(for fileName: String) -> URL {
        directory.appendingPathComponent(fileName)
    }

    /// Stores `imageData` as the cover for `playlistID`; returns the file
    /// name to keep on the record, or nil when the data is not a readable
    /// image. Each save gets a fresh file name so image caches keyed by
    /// URL can never serve the previous cover for the new one.
    static func save(imageData: Data, playlistID: Int) -> String? {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil) else { return nil }
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 800,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary)
            ?? CGImageSourceCreateImageAtIndex(source, 0, nil)
        guard let image else { return nil }
        let fileName = "cover-\(playlistID)-\(UUID().uuidString.prefix(8)).jpg"
        let url = fileURL(for: fileName)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.jpeg.identifier as CFString, 1, nil
        ) else { return nil }
        CGImageDestinationAddImage(destination, image,
                                   [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return fileName
    }

    static func remove(fileName: String?) {
        guard let fileName else { return }
        try? FileManager.default.removeItem(at: fileURL(for: fileName))
    }
}

/// A playlist that lives only on this device — the KMusic-style local
/// library. Full `Track` objects are kept in a Codable JSON file, so local
/// playlists and favorites work with no NetEase account at all.
struct LocalPlaylist: Codable, Hashable, Identifiable {
    var id: Int
    var name: String
    var tracks: [Track]
    var createdAt: Date
    var updatedAt: Date
    /// File name (inside `PlaylistCoverStore.directory`) of the user's
    /// custom cover image. Optional so library files written before
    /// custom covers existed decode unchanged.
    var customCoverFileName: String? = nil
    /// When each track was added, keyed by track id (seconds since
    /// 1970). Optional for the same backward-compatibility reason:
    /// entries without a timestamp fall back to their stored position
    /// when sorting by added time (see `addedAtValue`).
    var addedAtByTrackID: [Int: TimeInterval]? = nil
    /// The sort order chosen on the detail page; nil means 默认顺序.
    var sortOrder: LocalPlaylistSort? = nil

    var trackCount: Int { tracks.count }

    /// The cover to display: the custom cover (as a file URL) when one
    /// is set, otherwise the first track's artwork.
    var coverURL: String? {
        if let customCoverFileName {
            return PlaylistCoverStore.fileURL(for: customCoverFileName).absoluteString
        }
        return tracks.first?.album.picUrl
    }

    var effectiveSort: LocalPlaylistSort { sortOrder ?? .defaultOrder }

    /// The effective added-at key for a track. Entries recorded before
    /// timestamps existed get a small synthetic key from their stored
    /// position, so they keep their relative order in both directions
    /// and sort as "older" than anything added since (real timestamps
    /// are ~1.7e9, positions are tiny by construction).
    func addedAtValue(for track: Track, storedIndex: Int) -> TimeInterval {
        addedAtByTrackID?[track.id] ?? TimeInterval(storedIndex + 1)
    }

    /// The tracks in the order the detail page should show (and play):
    /// the stored order for `.defaultOrder`, a sorted view otherwise.
    /// Every comparison ends with the stored index as tie-breaker, so
    /// the result is deterministic and stable.
    func displayedTracks() -> [Track] {
        Self.sortedTracks(tracks, sort: effectiveSort) { track, index in
            addedAtValue(for: track, storedIndex: index)
        }
    }

    /// The ordering machinery behind `displayedTracks()`, shared with
    /// the 我喜欢的音乐 collection (which is not a playlist record):
    /// the stored order for `.defaultOrder`, a sorted view over it
    /// otherwise — sorting never rewrites the stored order.
    /// `addedAtValue` supplies each track's added-at key: its real
    /// timestamp, or a synthetic fallback for entries that predate
    /// timestamps.
    static func sortedTracks(_ tracks: [Track], sort: LocalPlaylistSort,
                             addedAtValue: (Track, Int) -> TimeInterval) -> [Track] {
        guard sort != .defaultOrder else { return tracks }
        let indexed = Array(tracks.enumerated())
        func byString(_ key: @escaping (Track) -> String, ascending: Bool) -> [Track] {
            // Transliterate each key once, up front: the sort
            // compares the Latin readings, and transliterating
            // inside the comparator would redo the ICU work on
            // every one of the O(n log n) comparisons.
            let keyed = indexed.map { entry in
                (element: entry.element, offset: entry.offset,
                 sortKey: TransliteratedTextCompare.transliteratedKey(for: key(entry.element)))
            }
            return keyed.sorted { a, b in
                let order = TransliteratedTextCompare.compareKeys(a.sortKey, b.sortKey)
                if order != .orderedSame { return ascending ? order == .orderedAscending : order == .orderedDescending }
                return a.offset < b.offset
            }.map { $0.element }
        }
        switch sort {
        case .defaultOrder:
            return tracks
        case .titleAsc:
            return byString({ $0.name }, ascending: true)
        case .titleDesc:
            return byString({ $0.name }, ascending: false)
        case .artistAsc:
            return byString({ $0.artists.first?.name ?? "" }, ascending: true)
        case .artistDesc:
            return byString({ $0.artists.first?.name ?? "" }, ascending: false)
        case .albumAsc:
            return byString({ $0.album.name }, ascending: true)
        case .addedNewest, .addedOldest:
            let ascending = sort == .addedOldest
            return indexed.sorted { a, b in
                let ka = addedAtValue(a.element, a.offset)
                let kb = addedAtValue(b.element, b.offset)
                if ka != kb { return ascending ? ka < kb : ka > kb }
                return a.offset < b.offset
            }.map(\.element)
        case .durationAsc, .durationDesc:
            let ascending = sort == .durationAsc
            return indexed.sorted { a, b in
                if a.element.durationMS != b.element.durationMS {
                    return ascending ? a.element.durationMS < b.element.durationMS
                                     : a.element.durationMS > b.element.durationMS
                }
                return a.offset < b.offset
            }.map(\.element)
        }
    }

    /// The sidebar/list shape, so local playlists render anywhere account
    /// playlists do.
    var summary: PlaylistSummary {
        PlaylistSummary(id: id, name: name, coverURL: coverURL, playCount: 0,
                        trackCount: tracks.count,
                        updateTime: Int(updatedAt.timeIntervalSince1970 * 1000),
                        copywriter: nil,
                        creator: PlaylistCreator(userId: 0, nickname: "", avatarUrl: nil),
                        specialType: 0, privacy: 0, subscribed: false)
    }
}

struct LocalLibraryData: Codable {
    var playlists: [LocalPlaylist] = []
    /// Favorite tracks, newest first.
    var likedTracks: [Track] = []
    /// Next local playlist ID, allocated downward from -1 so a local ID can
    /// never collide with a NetEase playlist ID.
    var nextPlaylistID: Int = -1
    /// 我喜欢的音乐's own display state, kept beside its tracks so the
    /// liked page can offer the same sorting and custom cover as a
    /// playlist. All optional: library files written before these
    /// existed decode with nils, exactly like `LocalPlaylist`'s later
    /// fields.
    /// The sort order chosen on the liked page; nil means 默认顺序.
    var likedSortOrder: LocalPlaylistSort? = nil
    /// When each liked track was liked, keyed by track id (seconds
    /// since 1970). Entries without a timestamp fall back to their
    /// stored position when sorting by liked time.
    var likedAddedAtByTrackID: [Int: TimeInterval]? = nil
    /// File name (inside `PlaylistCoverStore.directory`) of the liked
    /// collection's custom cover image.
    var likedCustomCoverFileName: String? = nil
}

/// The on-disk home of the local library: one JSON file in Application
/// Support, mirroring `AccountSnapshotStorage`'s pattern.
struct LocalLibraryStorage {
    static let shared = LocalLibraryStorage(
        url: KumonePaths.applicationSupport.appendingPathComponent("local-library.json"))
    let url: URL

    func load() -> LocalLibraryData {
        guard let data = try? Data(contentsOf: url),
              let library = try? JSONDecoder().decode(LocalLibraryData.self, from: data)
        else { return LocalLibraryData() }
        return library
    }

    func save(_ library: LocalLibraryData) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? JSONEncoder().encode(library).write(to: url, options: .atomic)
    }
}
