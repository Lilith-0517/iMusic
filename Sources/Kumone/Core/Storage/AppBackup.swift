import Foundation
import SwiftUI

/// Global backup & restore （设置 → 数据 → 备份与恢复）.
///
/// One JSON file carries the user's portable state: the app settings
/// (`SettingsBackup`), the local library (`LibraryBackup` — playlists,
/// liked songs, custom covers, local uploads), and/or imported LX custom
/// audio source scripts (`lxSources`), each portion independently
/// selectable at export and at restore time. Restoring a portion
/// replaces the current data of that kind wholesale.
///
/// Downloaded audio lives in `Library/Application Support/iMusic/Offline/`
/// and is migrated via folder export/import so large FLAC libraries never
/// inflate JSON memory.
struct AppBackup: Codable {
    static let formatName = "iMusic Backup"
    static let currentVersion = 1

    var format: String
    var version: Int
    var createdAt: Date
    /// The app version that wrote the file; informational only.
    var appVersion: String?
    var settings: SettingsBackup?
    var library: LibraryBackup?
    /// Imported LX custom-source scripts (`lx-sources.json`). Optional so
    /// backups written by older builds decode cleanly with nil.
    var lxSources: [LXSourceScript]?
}

/// A snapshot of `SettingsManager`'s persisted values (plus the theme
/// accent, which lives in `AppThemeStore`). Every field is optional:
/// a missing field restores as "leave the current value alone", which
/// keeps files written by other builds readable.
struct SettingsBackup: Codable {
    var audioQuality: String?
    var appearance: String?
    var nowPlayingMode: String?
    var landscapeNowPlayingStyle: String?
    var openAlbumOnArtworkClick: Bool?
    var swipeToComments: Bool?
    var showLyricsTranslation: Bool?
    var lyricsAnnotation: String?
    var verbatimLyrics: Bool?
    var enableUnblock: Bool?
    var enabledAudioSourceIDs: [String]?
    var autoCheckUpdates: Bool?
    var showDesktopLyrics: Bool?
    var desktopLyricsCentered: Bool?
    var showMainWindowAmbientBackground: Bool?
    var mainWindowAmbientBackgroundIntensity: Double?
    var enableAudioCache: Bool?
    var audioCacheAutomatic: Bool?
    var audioCacheSizeMB: Int?
    // Theme accent: `accentIsCustom == false` restores the default
    // accent; `true` restores the components.
    var accentIsCustom: Bool?
    var accentRed: Double?
    var accentGreen: Double?
    var accentBlue: Double?
    // iOS sound effects.
    var soundEffectPreset: String?
    var customEqualizerGains: [Double]?
    // macOS-only values; captured and applied only on macOS, but part
    // of the one file format so a backup is complete on either OS.
    var automixEnabled: Bool?
    var automixTransitionsEnabled: Bool?
    var automixOrderEnabled: Bool?
    var automixStemsEnabled: Bool?
    var loudnessCompensationEnabled: Bool?
    var audioCacheLimit: Int64?
    var outputDeviceUID: String?
    var showMenuBarPlayer: Bool?
}

/// The local library portion: full `LocalPlaylist` / `Track` records
/// (title, artists, album, platform + platform IDs, duration, artwork
/// URL), so a restore re-creates the same tracks from stored metadata
/// with no re-search. Custom covers travel as image data in `covers`,
/// keyed by the cover file name the playlist record references.
struct LibraryBackup: Codable {
    var playlists: [LocalPlaylist]
    var likedTracks: [Track]
    var nextPlaylistID: Int
    var covers: [String: Data]
    /// Imported audio files, record plus file bytes, so a restore
    /// brings the songs themselves back — playlists referencing
    /// them would otherwise point at files that do not exist.
    /// Optional: backups written before local uploads existed
    /// decode with nil, and restoring one leaves current uploads
    /// untouched.
    var uploads: [UploadBackup]?
}

/// One imported file in a backup: its record, the audio bytes, and
/// the extracted cover image when it has one.
struct UploadBackup: Codable {
    var record: LocalUploadRecord
    var audio: Data
    var cover: Data?
}

enum BackupError: LocalizedError {
    case invalidFile
    case unsupportedVersion(Int)

    var errorDescription: String? {
        switch self {
        case .invalidFile:
            return String(localized: "不是有效的 iMusic 备份文件")
        case .unsupportedVersion(let version):
            return String(localized: "备份版本 \(version) 高于本应用支持的版本，请先更新应用")
        }
    }
}

@MainActor
enum BackupManager {
    // MARK: - File format

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static func encode(_ backup: AppBackup) throws -> Data {
        try makeEncoder().encode(backup)
    }

    /// Decodes and validates a backup file: the format marker must
    /// match and the schema version must be one this build can read.
    static func decode(_ data: Data) throws -> AppBackup {
        let backup: AppBackup
        do {
            backup = try makeDecoder().decode(AppBackup.self, from: data)
        } catch {
            throw BackupError.invalidFile
        }
        guard backup.format == AppBackup.formatName else { throw BackupError.invalidFile }
        guard (1...AppBackup.currentVersion).contains(backup.version) else {
            throw BackupError.unsupportedVersion(backup.version)
        }
        return backup
    }

    static func suggestedFileName(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return "iMusic-Backup-\(formatter.string(from: date)).json"
    }

    // MARK: - Capture

    static func makeBackup(
        includeSettings: Bool,
        includePlaylists: Bool,
        includeLXSources: Bool = false
    ) -> AppBackup {
        AppBackup(
            format: AppBackup.formatName,
            version: AppBackup.currentVersion,
            createdAt: Date(),
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
            settings: includeSettings ? captureSettings() : nil,
            library: includePlaylists ? captureLibrary() : nil,
            lxSources: includeLXSources ? LXSourceStore.shared.scripts : nil
        )
    }

    static func applyLXSources(_ scripts: [LXSourceScript]) {
        LXSourceStore.shared.replaceAll(with: scripts)
    }

    static func suggestedOfflineFolderName(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return "iMusic-Offline-\(formatter.string(from: date))"
    }

    static func captureSettings() -> SettingsBackup {
        let settings = SettingsManager.shared
        var snapshot = SettingsBackup()
        snapshot.audioQuality = settings.audioQuality.rawValue
        snapshot.appearance = settings.appearance.rawValue
        snapshot.nowPlayingMode = settings.nowPlayingMode.rawValue
        snapshot.landscapeNowPlayingStyle = settings.landscapeNowPlayingStyle.rawValue
        snapshot.openAlbumOnArtworkClick = settings.openAlbumOnArtworkClick
        snapshot.swipeToComments = settings.swipeToComments
        snapshot.showLyricsTranslation = settings.showLyricsTranslation
        snapshot.lyricsAnnotation = settings.lyricsAnnotation.rawValue
        snapshot.verbatimLyrics = settings.verbatimLyrics
        snapshot.enableUnblock = settings.enableUnblock
        snapshot.enabledAudioSourceIDs = settings.enabledAudioSourceIDs.map(\.rawValue).sorted()
        snapshot.autoCheckUpdates = settings.autoCheckUpdates
        snapshot.showDesktopLyrics = settings.showDesktopLyrics
        snapshot.desktopLyricsCentered = settings.desktopLyricsCentered
        snapshot.showMainWindowAmbientBackground = settings.showMainWindowAmbientBackground
        snapshot.mainWindowAmbientBackgroundIntensity = settings.mainWindowAmbientBackgroundIntensity
        snapshot.enableAudioCache = settings.enableAudioCache
        snapshot.audioCacheAutomatic = settings.audioCacheAutomatic
        snapshot.audioCacheSizeMB = settings.audioCacheSizeMB
        let theme = AppThemeStore.shared
        snapshot.accentIsCustom = theme.isCustomAccent
        if theme.isCustomAccent {
            let components = AppThemeStore.storedComponents()
            snapshot.accentRed = components.red
            snapshot.accentGreen = components.green
            snapshot.accentBlue = components.blue
        }
        #if os(iOS)
        snapshot.soundEffectPreset = settings.soundEffectPreset.rawValue
        snapshot.customEqualizerGains = settings.customEqualizerGains.map(Double.init)
        #endif
        #if os(macOS)
        snapshot.automixEnabled = settings.automixEnabled
        snapshot.automixTransitionsEnabled = settings.automixTransitionsEnabled
        snapshot.automixOrderEnabled = settings.automixOrderEnabled
        snapshot.automixStemsEnabled = settings.automixStemsEnabled
        snapshot.loudnessCompensationEnabled = settings.loudnessCompensationEnabled
        snapshot.audioCacheLimit = settings.audioCacheLimit
        snapshot.outputDeviceUID = settings.outputDeviceUID
        snapshot.showMenuBarPlayer = UserDefaults.standard.object(
            forKey: SettingsManager.Keys.menuBarPlayer) as? Bool
        #endif
        return snapshot
    }

    static func captureLibrary() -> LibraryBackup {
        let account = AccountStore.shared
        var covers: [String: Data] = [:]
        for playlist in account.localPlaylists {
            guard let fileName = coverFileName(of: playlist),
                  let data = try? Data(contentsOf: coverFileURL(for: fileName))
            else { continue }
            covers[fileName] = data
        }
        // The allocator value only has to stay ahead of the restored
        // IDs; `applyLibrary` clamps it against them again, so deriving
        // it from the current minimum is safe even if playlists were
        // created and deleted since.
        let nextPlaylistID = (account.localPlaylists.map(\.id).min() ?? 0) - 1
        let uploads = LocalUploadStore.shared.records.compactMap { record -> UploadBackup? in
            guard let audio = try? Data(contentsOf: LocalUploadStore.fileURL(for: record))
            else { return nil }
            let cover = record.coverFileName.flatMap {
                try? Data(contentsOf: LocalCoverRef.fileURL(for: $0))
            }
            return UploadBackup(record: record, audio: audio, cover: cover)
        }
        return LibraryBackup(
            playlists: account.localPlaylists,
            likedTracks: account.localLikedTracks,
            nextPlaylistID: nextPlaylistID,
            covers: covers,
            uploads: uploads
        )
    }

    // MARK: - Apply

    static func applySettings(_ snapshot: SettingsBackup) {
        let settings = SettingsManager.shared
        if let raw = snapshot.audioQuality, let value = AudioQuality(rawValue: raw) {
            settings.audioQuality = value
        }
        if let raw = snapshot.appearance, let value = AppAppearance(rawValue: raw) {
            settings.appearance = value
        }
        if let raw = snapshot.nowPlayingMode, let value = NowPlayingMode(rawValue: raw) {
            settings.nowPlayingMode = value
        }
        if let raw = snapshot.landscapeNowPlayingStyle,
           let value = LandscapeNowPlayingStyle(rawValue: raw) {
            settings.landscapeNowPlayingStyle = value
        }
        if let value = snapshot.openAlbumOnArtworkClick { settings.openAlbumOnArtworkClick = value }
        if let value = snapshot.swipeToComments { settings.swipeToComments = value }
        if let value = snapshot.showLyricsTranslation { settings.showLyricsTranslation = value }
        if let raw = snapshot.lyricsAnnotation, let value = LyricsAnnotation(rawValue: raw) {
            settings.lyricsAnnotation = value
        }
        if let value = snapshot.verbatimLyrics { settings.verbatimLyrics = value }
        if let value = snapshot.enableUnblock { settings.enableUnblock = value }
        if let rawIDs = snapshot.enabledAudioSourceIDs {
            settings.enabledAudioSourceIDs = Set(rawIDs.compactMap(AudioSourceID.init))
        }
        if let value = snapshot.autoCheckUpdates { settings.autoCheckUpdates = value }
        if let value = snapshot.showDesktopLyrics { settings.showDesktopLyrics = value }
        if let value = snapshot.desktopLyricsCentered { settings.desktopLyricsCentered = value }
        if let value = snapshot.showMainWindowAmbientBackground {
            settings.showMainWindowAmbientBackground = value
        }
        if let value = snapshot.mainWindowAmbientBackgroundIntensity {
            settings.mainWindowAmbientBackgroundIntensity = min(
                max(value, SettingsManager.mainWindowAmbientBackgroundIntensityRange.lowerBound),
                SettingsManager.mainWindowAmbientBackgroundIntensityRange.upperBound)
        }
        if let value = snapshot.enableAudioCache { settings.enableAudioCache = value }
        if let value = snapshot.audioCacheAutomatic { settings.audioCacheAutomatic = value }
        if let value = snapshot.audioCacheSizeMB { settings.audioCacheSizeMB = value }
        if let isCustom = snapshot.accentIsCustom {
            if isCustom, let red = snapshot.accentRed,
               let green = snapshot.accentGreen, let blue = snapshot.accentBlue {
                AppThemeStore.shared.setAccent(Color(red: red, green: green, blue: blue))
            } else if !isCustom {
                AppThemeStore.shared.resetAccent()
            }
        }
        #if os(iOS)
        if let raw = snapshot.soundEffectPreset, let value = SoundEffectPreset(rawValue: raw) {
            settings.soundEffectPreset = value
        }
        if let gains = snapshot.customEqualizerGains {
            settings.restoreCustomEqualizerGains(gains.map { Float($0) })
        }
        #endif
        #if os(macOS)
        if let value = snapshot.automixEnabled { settings.automixEnabled = value }
        if let value = snapshot.automixTransitionsEnabled { settings.automixTransitionsEnabled = value }
        if let value = snapshot.automixOrderEnabled { settings.automixOrderEnabled = value }
        if let value = snapshot.automixStemsEnabled { settings.automixStemsEnabled = value }
        if let value = snapshot.loudnessCompensationEnabled {
            settings.loudnessCompensationEnabled = value
        }
        if let value = snapshot.audioCacheLimit { settings.audioCacheLimit = value }
        if let value = snapshot.outputDeviceUID { settings.outputDeviceUID = value }
        if let value = snapshot.showMenuBarPlayer {
            UserDefaults.standard.set(value, forKey: SettingsManager.Keys.menuBarPlayer)
        }
        #endif
    }

    static func applyLibrary(_ library: LibraryBackup) {
        let account = AccountStore.shared
        let oldCoverNames = Set(account.localPlaylists.compactMap { coverFileName(of: $0) })
        let newCoverNames = Set(library.playlists.compactMap { coverFileName(of: $0) })

        // Write the restored covers first, under the exact file names
        // the playlist records reference, so no surface can observe a
        // playlist whose cover file is missing.
        if !library.covers.isEmpty {
            try? FileManager.default.createDirectory(
                at: coverDirectory, withIntermediateDirectories: true)
            for (fileName, data) in library.covers where newCoverNames.contains(fileName) {
                try? data.write(to: coverFileURL(for: fileName), options: .atomic)
            }
        }

        // The restored allocator must stay ahead of every restored ID.
        let nextPlaylistID: Int
        if let minID = library.playlists.map(\.id).min() {
            nextPlaylistID = min(library.nextPlaylistID, minID - 1)
        } else {
            nextPlaylistID = library.nextPlaylistID
        }
        account.replaceLocalLibrary(
            playlists: library.playlists,
            likedTracks: library.likedTracks,
            nextPlaylistID: nextPlaylistID
        )

        // Imported files travel with the library portion. A backup
        // without an uploads section (written before the feature)
        // leaves the current uploads alone; one with it replaces
        // them wholesale, like playlists.
        if let uploads = library.uploads {
            LocalUploadStore.shared.replaceAll(with: uploads.map {
                (record: $0.record, audio: $0.audio, cover: $0.cover)
            })
        }

        // Covers of playlists the restore replaced are orphaned files.
        for fileName in oldCoverNames.subtracting(newCoverNames) {
            try? FileManager.default.removeItem(at: coverFileURL(for: fileName))
        }
    }

    // MARK: - Custom covers

    /// The covers directory, mirroring `PlaylistCoverStore`'s layout.
    static var coverDirectory: URL {
        KumonePaths.applicationSupport.appendingPathComponent("playlist-covers", isDirectory: true)
    }

    static func coverFileURL(for fileName: String) -> URL {
        coverDirectory.appendingPathComponent(fileName)
    }

    /// The playlist's custom-cover file name, read from its encoded
    /// record rather than the property, so backup files stay portable
    /// across library schemas (records written before custom covers
    /// existed simply have no name to read).
    static func coverFileName(of playlist: LocalPlaylist) -> String? {
        guard let data = try? JSONEncoder().encode(playlist),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dictionary = object as? [String: Any]
        else { return nil }
        return dictionary["customCoverFileName"] as? String
    }
}
