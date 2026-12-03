import Foundation
import os.log

/// A source a script registered through `lx.send('inited', …)`.
struct LXRegisteredSource: Equatable {
    let id: String
    let name: String
    let qualitys: [String]
}

/// BISECT STUB — temporarily replaces the JavaScriptCore engine to isolate
/// a build failure. Restored once the failing file is identified.
final class LXJSEngine {
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) "
        + "AppleWebKit/605.1.15 (KHTML, like Gecko) lx-music-mobile/2.12.0 Mobile Safari/605.1.15"

    let scriptID: UUID
    private(set) var registeredSources: [String: LXRegisteredSource] = [:]

    init(script: LXSourceScript) {
        scriptID = script.id
    }

    func resolveMusicURL(source: String, musicInfo: [String: Any], quality: String) async -> String? {
        nil
    }
}

/// Owns the engines for all enabled scripts and rebuilds them whenever the
/// source store changes.
final class LXEngineManager {
    static let shared = LXEngineManager()

    private let log = Logger(subsystem: "sb.moe.kumone", category: "lx-engine")
    private var engines: [LXJSEngine] = []
    private var builtGeneration: Int?
    private let buildLock = NSLock()

    private init() {}

    /// All sources registered by any loaded script, keyed by platform id.
    func registeredSources() async -> [String: LXRegisteredSource] {
        var merged: [String: LXRegisteredSource] = [:]
        for engine in await currentEngines() {
            for (id, source) in engine.registeredSources { merged[id] = source }
        }
        return merged
    }

    func resolveMusicURL(source: String, musicInfo: [String: Any], quality: String) async -> String? {
        let engines = await currentEngines()
        guard !engines.isEmpty else { return nil }
        let declared = engines.filter { $0.registeredSources[source] != nil }
        let rest = engines.filter { $0.registeredSources[source] == nil }
        for engine in declared + rest {
            if let url = await engine.resolveMusicURL(source: source, musicInfo: musicInfo, quality: quality),
               !url.isEmpty {
                return url
            }
        }
        return nil
    }

    private func currentEngines() async -> [LXJSEngine] {
        let store = await MainActor.run { LXSourceStore.shared }
        let (scripts, generation) = await MainActor.run {
            (store.enabledScripts, store.generation)
        }
        buildLock.lock()
        defer { buildLock.unlock() }
        if builtGeneration == generation { return engines }
        engines = scripts.map(LXJSEngine.init)
        builtGeneration = generation
        log.info("LX engines rebuilt: \(self.engines.count, privacy: .public) script(s)")
        return engines
    }
}
