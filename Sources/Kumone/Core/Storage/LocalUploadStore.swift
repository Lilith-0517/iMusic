import AVFoundation
import Combine
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// One audio file the user imported from the Files app ("自己上传音频").
/// The file itself is copied into the app container under
/// `LocalUploadStore.directory`; this record is the durable metadata
/// the track list, playlists and favorites are built from. Playlists
/// store the derived `Track` (platform `.local`, `platformID` = this
/// record's `id`), so a playlist entry keeps working as long as the
/// record and its file exist.
struct LocalUploadRecord: Codable, Hashable, Identifiable {
    /// Stable identity, also the track's `platformID`.
    var id: String
    /// Audio file name inside `LocalUploadStore.directory`.
    var fileName: String
    /// Cover image file name inside the same directory, when the audio
    /// file carried embedded artwork.
    var coverFileName: String?
    var title: String
    var artist: String
    var album: String
    var durationMS: Int
    /// Embedded lyrics text, when the file carried any.
    var lyrics: String?
    /// The name the file had in the Files app, for dedupe and display.
    var originalFileName: String
    var fileSize: Int64
    var addedAt: Date

    /// The `Track` every other surface (queue, playlists, liked,
    /// search) sees. The cover travels as a relative marker resolved
    /// against the current container in `String.resizedImageURL`, so
    /// stored tracks survive the container path changing (reinstall,
    /// LiveContainer) — an absolute file URL would not.
    var track: Track {
        Track(
            id: Track.foreignID(platform: .local, platformID: id),
            name: title,
            artists: artist.isEmpty ? [] : [ArtistRef(id: 0, name: artist)],
            album: AlbumRef(
                id: 0,
                name: album,
                picUrl: coverFileName.map { LocalCoverRef.markerPrefix + $0 }
            ),
            durationMS: durationMS,
            platform: .local,
            platformID: id
        )
    }
}

/// Relative reference to an imported track's cover image, stored in
/// `AlbumRef.picUrl` in place of a URL. `String.resizedImageURL`
/// resolves it against the current container.
enum LocalCoverRef {
    static let markerPrefix = "imusic-local-cover:"

    static var directory: URL {
        KumonePaths.applicationSupport.appendingPathComponent("local-uploads", isDirectory: true)
    }

    static func fileURL(for fileName: String) -> URL {
        directory.appendingPathComponent(fileName)
    }
}

/// The imported-audio library: records in one JSON file beside the
/// audio files, both under Application Support. Independent of the
/// account/guest state — an uploaded file is the user's own, whichever
/// mode the app is in.
@MainActor
final class LocalUploadStore: ObservableObject {
    static let shared = LocalUploadStore()

    @Published private(set) var records: [LocalUploadRecord] = []
    @Published private(set) var isImporting = false

    static var directory: URL { LocalCoverRef.directory }
    private static var indexURL: URL {
        KumonePaths.applicationSupport.appendingPathComponent("local-uploads.json")
    }

    /// File extensions the importer accepts. AVFoundation decides what
    /// actually plays; anything it cannot open is rejected at import
    /// with the file left out, rather than stored as a dead entry.
    static let supportedExtensions: Set<String> = [
        "mp3", "m4a", "aac", "wav", "wave", "flac", "aiff", "aif",
        "caf", "mp4", "mov", "opus", "ogg", "wma", "ape", "alac",
    ]

    var tracks: [Track] { records.map(\.track) }

    private init() {
        if let data = try? Data(contentsOf: Self.indexURL),
           let decoded = try? JSONDecoder().decode([LocalUploadRecord].self, from: data) {
            // A record whose file vanished (container pruned, partial
            // restore) is a dead entry; drop it instead of showing a
            // song that can never play.
            records = decoded.filter {
                FileManager.default.fileExists(atPath: Self.fileURL(for: $0).path)
            }
        }
    }

    static func fileURL(for record: LocalUploadRecord) -> URL {
        directory.appendingPathComponent(record.fileName)
    }

    func record(for track: Track) -> LocalUploadRecord? {
        guard track.platform == .local, let id = track.platformID else { return nil }
        return records.first { $0.id == id }
    }

    /// The on-disk audio file for a `.local` track, or nil when the
    /// record (or the file) is gone.
    func fileURL(for track: Track) -> URL? {
        guard let record = record(for: track) else { return nil }
        let url = Self.fileURL(for: record)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func search(_ query: String) -> [Track] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return records.filter { record in
            record.title.localizedCaseInsensitiveContains(trimmed)
                || record.artist.localizedCaseInsensitiveContains(trimmed)
                || record.album.localizedCaseInsensitiveContains(trimmed)
                || record.originalFileName.localizedCaseInsensitiveContains(trimmed)
        }.map(\.track)
    }

    struct ImportResult {
        var imported: Int = 0
        var skippedDuplicates: Int = 0
        var failed: Int = 0
    }

    /// Copies picked files into the container and indexes them.
    /// Duplicates (same original name and byte size as an existing
    /// record) are skipped, so re-picking a folder does not double
    /// the library.
    @discardableResult
    func importFiles(_ urls: [URL]) async -> ImportResult {
        var result = ImportResult()
        guard !urls.isEmpty else { return result }
        isImporting = true
        defer { isImporting = false }
        try? FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)

        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let originalName = url.lastPathComponent
            let size = Self.fileSize(at: url)
            if records.contains(where: { $0.originalFileName == originalName && $0.fileSize == size && size > 0 }) {
                result.skippedDuplicates += 1
                continue
            }
            do {
                let record = try await Self.copyAndDescribe(url, originalName: originalName, fileSize: size)
                records.insert(record, at: 0)
                result.imported += 1
            } catch {
                result.failed += 1
            }
        }
        if result.imported > 0 { persist() }
        return result
    }

    /// Deletes records and their files, and purges the tracks from
    /// local playlists and favorites so no dead entry is left behind.
    func delete(records toDelete: [LocalUploadRecord]) {
        guard !toDelete.isEmpty else { return }
        let ids = Set(toDelete.map(\.id))
        let trackIDs = Set(toDelete.map { $0.track.id })
        records.removeAll { ids.contains($0.id) }
        persist()
        for record in toDelete {
            try? FileManager.default.removeItem(at: Self.fileURL(for: record))
            if let cover = record.coverFileName {
                try? FileManager.default.removeItem(at: LocalCoverRef.fileURL(for: cover))
            }
        }
        AccountStore.shared.removeTracksEverywhere(ids: trackIDs)
    }

    /// Replaces the whole library (backup restore): writes the given
    /// records' files first, then swaps the index, then removes files
    /// the restore orphaned.
    func replaceAll(with restored: [(record: LocalUploadRecord, audio: Data, cover: Data?)]) {
        try? FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
        var kept: [LocalUploadRecord] = []
        for entry in restored {
            let audioURL = Self.fileURL(for: entry.record)
            guard (try? entry.audio.write(to: audioURL, options: .atomic)) != nil else { continue }
            if let cover = entry.cover, let coverName = entry.record.coverFileName {
                try? cover.write(to: LocalCoverRef.fileURL(for: coverName), options: .atomic)
            }
            kept.append(entry.record)
        }
        let oldRecords = records
        records = kept
        persist()
        let keptFiles = Set(kept.map(\.fileName) + kept.compactMap(\.coverFileName))
        for record in oldRecords {
            if !keptFiles.contains(record.fileName) {
                try? FileManager.default.removeItem(at: Self.fileURL(for: record))
            }
            if let cover = record.coverFileName, !keptFiles.contains(cover) {
                try? FileManager.default.removeItem(at: LocalCoverRef.fileURL(for: cover))
            }
        }
        // Playlist/liked entries pointing at uploads the restore did
        // not bring back would be dead; purge them like a deletion.
        let keptTrackIDs = Set(kept.map { $0.track.id })
        let orphaned = Set(oldRecords.map { $0.track.id }).subtracting(keptTrackIDs)
        if !orphaned.isEmpty {
            AccountStore.shared.removeTracksEverywhere(ids: orphaned)
        }
    }

    private func persist() {
        try? FileManager.default.createDirectory(
            at: Self.indexURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(records).write(to: Self.indexURL, options: .atomic)
    }

    // MARK: - Import plumbing

    private enum ImportError: Error {
        case unreadableAudio
    }

    /// Copies one picked file into the container, reads its metadata,
    /// and returns the record. Throws (leaving nothing behind) when
    /// AVFoundation cannot open the file as audio.
    private nonisolated static func copyAndDescribe(_ source: URL, originalName: String,
                                        fileSize: Int64) async throws -> LocalUploadRecord {
        let id = UUID().uuidString
        let ext = source.pathExtension.lowercased()
        let fileName = ext.isEmpty ? id : "\(id).\(ext)"
        let destination = LocalCoverRef.directory.appendingPathComponent(fileName)
        do {
            try FileManager.default.copyItem(at: source, to: destination)
        } catch {
            // asCopy picks can also be read as data when a direct copy
            // is refused (cross-volume, provider quirks).
            let data = try Data(contentsOf: source)
            try data.write(to: destination, options: .atomic)
        }

        let asset = AVURLAsset(url: destination)
        let duration = try? await asset.load(.duration)
        let durationSeconds = duration.map { CMTimeGetSeconds($0) } ?? 0
        let audioTracks = try? await asset.loadTracks(withMediaType: .audio)
        guard let audioTracks, !audioTracks.isEmpty, durationSeconds.isFinite, durationSeconds > 0 else {
            try? FileManager.default.removeItem(at: destination)
            throw ImportError.unreadableAudio
        }

        let metadata = (try? await asset.load(.commonMetadata)) ?? []
        func stringValue(_ key: AVMetadataKey) async -> String? {
            let items = AVMetadataItem.metadataItems(from: metadata, withKey: key, keySpace: .common)
            for item in items {
                if let value = try? await item.load(.stringValue),
                   !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return value.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            return nil
        }

        let fallbackTitle = source.deletingPathExtension().lastPathComponent
        let title = await stringValue(.commonKeyTitle) ?? fallbackTitle
        let artist = await stringValue(.commonKeyArtist) ?? ""
        let album = await stringValue(.commonKeyAlbumName) ?? ""
        // Lyrics are not a common key: ID3 carries them as USLT,
        // iTunes metadata as ©lyr. Scan every format's items.
        var lyrics: String?
        let allMetadata = (try? await asset.load(.metadata)) ?? []
        for item in allMetadata {
            guard let identifier = item.identifier?.rawValue.lowercased(),
                  identifier.contains("lyr") || identifier.contains("uslt")
            else { continue }
            if let value = try? await item.load(.stringValue),
               !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lyrics = value
                break
            }
        }

        var coverFileName: String?
        let artworkItems = AVMetadataItem.metadataItems(
            from: metadata, withKey: AVMetadataKey.commonKeyArtwork, keySpace: .common)
        for item in artworkItems {
            if let data = try? await item.load(.dataValue),
               let saved = saveCover(data, id: id) {
                coverFileName = saved
                break
            }
        }

        let size = fileSize > 0 ? fileSize : Self.fileSize(at: destination)
        return LocalUploadRecord(
            id: id,
            fileName: fileName,
            coverFileName: coverFileName,
            title: title,
            artist: artist,
            album: album,
            durationMS: Int(durationSeconds * 1000),
            lyrics: lyrics,
            originalFileName: originalName,
            fileSize: size,
            addedAt: Date()
        )
    }

    private nonisolated static func fileSize(at url: URL) -> Int64 {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }

    /// Downscales embedded artwork to a JPEG beside the audio file,
    /// mirroring `PlaylistCoverStore` so a multi-megabyte embedded
    /// cover is never kept at full size.
    private nonisolated static func saveCover(_ data: Data, id: String) -> String? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 800,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            ?? CGImageSourceCreateImageAtIndex(source, 0, nil)
        guard let image else { return nil }
        let fileName = "\(id)-cover.jpg"
        let url = LocalCoverRef.fileURL(for: fileName)
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.jpeg.identifier as CFString, 1, nil
        ) else { return nil }
        CGImageDestinationAddImage(destination, image,
                                   [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return fileName
    }
}
