import AVFoundation
import CryptoKit
import Foundation

/// Download resolution for the offline library. The NetEase download API
/// (`MusicAPI.songDownloadResource`) answers only for a logged-in account,
/// so downloads resolve a playable URL through the same chain playback
/// uses — for NetEase tracks the song-URL API then the unblock providers,
/// for foreign tracks the platform's native flow, the cross-platform
/// match, then the LX script — and fetch the file here. The chain reports no size or
/// checksum up front, so the descriptor the offline store verifies against
/// can only be built from the finished file: the resolver measures the
/// file itself and returns it as the resource URL, and `DownloadManager`
/// imports a file-URL resource directly instead of handing it to the
/// background transport.
enum ChainDownloadResolver {
    static func resource(track: Track, level: String, accountScope: String) async throws -> OfflineAudioResource {
        guard let url = await resolveURL(for: track, level: level) else {
            throw OfflineAudioError.unavailable
        }
        return try await fetch(url: url, track: track, level: level, accountScope: accountScope)
    }

    /// The playback chain, in the players' order for each track kind.
    private static func resolveURL(for track: Track, level: String) async -> URL? {
        if track.platform == .netease {
            let levels = level == AudioQuality.standard.rawValue
                ? [level] : [level, AudioQuality.standard.rawValue]
            for candidate in levels {
                let data = (try? await MusicAPI.songURLRetrying(ids: [track.id], level: candidate))?.first
                if let data, data.freeTrialInfo == nil, let raw = data.url,
                   let url = URL(string: raw.replacingOccurrences(of: "http://", with: "https://")) {
                    return url
                }
            }
        } else {
            // Foreign tracks mirror playback (1.10.0): the platform's
            // native flow first, then the cross-platform match, then
            // the LX script last.
            if let native = await PlatformAudioResolver.resolveNative(track) { return native.url }
            let enabled = await MainActor.run { SettingsManager.shared.enabledAudioSourceIDs.union([.lx]) }
            let resolution = await UnblockService.resolve(track, enabledSources: enabled, excluding: [.lx])
            if let source = resolution.source { return source.url }
            if track.platform == .migu {
                // Migu's LX attempt keeps playback's overall deadline.
                if let lx = await ResolutionRace.run(seconds: 30, operation: {
                    try? await LXAudioSourceProvider().resolve(track: track)
                }) { return lx.url }
            } else if let lx = try? await LXAudioSourceProvider().resolve(track: track) {
                return lx.url
            }
            return nil
        }
        let enabled = await MainActor.run { SettingsManager.shared.enabledAudioSourceIDs.union([.lx]) }
        let resolution = await UnblockService.resolve(track, enabledSources: enabled, excluding: [])
        return resolution.source?.url
    }

    private static func fetch(url: URL, track: Track, level: String, accountScope: String) async throws -> OfflineAudioResource {
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (temporary, response) = try await URLSession.shared.download(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw OfflineAudioError.invalidResponse
        }
        // The session's temp file dies with this call; move it into our own
        // staging, then measure it there. Any failure removes the staging
        // file; success hands it to the offline store, which moves it on.
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ChainDownloads", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var staged = directory.appendingPathComponent(UUID().uuidString)
        do {
            try FileManager.default.moveItem(at: temporary, to: staged)
            let format = try sniffFormat(of: staged, sourceURL: url, mimeType: response.mimeType)
            let named = staged.appendingPathExtension(format.rawValue)
            try FileManager.default.moveItem(at: staged, to: named)
            staged = named
            let size = (try FileManager.default.attributesOfItem(atPath: staged.path)[.size] as? NSNumber)?.int64Value ?? 0
            guard size > 0 else { throw OfflineAudioError.incomplete }
            let duration = try measuredDuration(of: staged, fallback: track.duration)
            // The same guard the NetEase download path applies: a resolved
            // file far shorter than the song is a trial clip or the wrong
            // cut, never the download the user asked for.
            if track.duration > 0, abs(duration - track.duration) > max(2, track.duration * 0.03) {
                throw OfflineAudioError.invalidAudio
            }
            let identity = OfflineAudioIdentity(accountScope: accountScope, trackID: track.id, source: Upstream.tag,
                                                quality: level, format: format, contentMD5: try md5(of: staged))
            let descriptor = OfflineAudioDescriptor(identity: identity, byteCount: size, duration: duration)
            try descriptor.validate()
            return OfflineAudioResource(descriptor: descriptor, url: staged)
        } catch {
            try? FileManager.default.removeItem(at: staged)
            throw error
        }
    }

    /// The store keeps mp3/m4a/flac only. Magic bytes decide; the URL's
    /// extension and the response type are fallbacks for headers the
    /// sniffer does not recognise.
    private static func sniffFormat(of file: URL, sourceURL: URL, mimeType: String?) throws -> OfflineAudioFormat {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let bytes = [UInt8]((try handle.read(upToCount: 12)) ?? Data())
        if bytes.count >= 4, bytes[0] == 0x66, bytes[1] == 0x4C, bytes[2] == 0x61, bytes[3] == 0x43 { return .flac } // fLaC
        if bytes.count >= 3, bytes[0] == 0x49, bytes[1] == 0x44, bytes[2] == 0x33 { return .mp3 } // ID3
        if bytes.count >= 2, bytes[0] == 0xFF, (bytes[1] & 0xE0) == 0xE0 { return .mp3 } // MPEG frame sync
        if bytes.count >= 8, String(bytes: bytes[4..<8], encoding: .ascii) == "ftyp" { return .m4a }
        if bytes.count >= 4, String(bytes: bytes[0..<4], encoding: .ascii) == "OggS" {
            throw OfflineAudioError.unavailable
        }
        if let format = OfflineAudioFormat(rawValue: sourceURL.pathExtension.lowercased()) { return format }
        switch mimeType?.lowercased() {
        case "audio/flac", "audio/x-flac": return .flac
        case "audio/mp4", "audio/m4a", "audio/x-m4a": return .m4a
        case "audio/mpeg", "audio/mp3": return .mp3
        default: throw OfflineAudioError.unavailable
        }
    }

    private static func measuredDuration(of file: URL, fallback: TimeInterval) throws -> TimeInterval {
        if let audio = try? AVAudioFile(forReading: file), audio.processingFormat.sampleRate > 0 {
            let duration = Double(audio.length) / audio.processingFormat.sampleRate
            if duration > 0 { return duration }
        }
        guard fallback > 0 else { throw OfflineAudioError.invalidAudio }
        return fallback
    }

    private static func md5(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var digest = Insecure.MD5()
        while let data = try handle.read(upToCount: 256 * 1024), !data.isEmpty { digest.update(data: data) }
        return digest.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
