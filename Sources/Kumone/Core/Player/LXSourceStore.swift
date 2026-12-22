import Foundation
import os.log

/// One imported LX custom-source script (the `.js` file an LX-compatible
/// player would load), kept verbatim so it can be re-fed to the JS engine.
struct LXSourceScript: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var version: String?
    var scriptDescription: String?
    var author: String?
    /// Where the script came from, when imported by URL — enables refresh.
    var sourceURL: String?
    var code: String
    var isEnabled: Bool
    var importedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id, name, version, author, sourceURL, code, isEnabled, importedAt
        case scriptDescription = "description"
    }
}

/// Header metadata parsed from an LX script's leading comment block
/// (`@name` / `@version` / `@description` / `@author`), the same fields
/// lx-music and KMusic read.
struct LXScriptMetadata {
    var name: String?
    var version: String?
    var scriptDescription: String?
    var author: String?

    static func parse(code: String) -> LXScriptMetadata {
        func field(_ key: String) -> String? {
            guard let range = code.range(
                of: "@\(key)\\s+(.+)",
                options: .regularExpression
            ) else { return nil }
            let value = String(code[range].dropFirst(key.count + 1))
                .trimmingCharacters(in: .whitespaces)
            return value.isEmpty ? nil : value
        }
        return LXScriptMetadata(
            name: field("name"),
            version: field("version"),
            scriptDescription: field("description"),
            author: field("author")
        )
    }
}

enum LXSourceStorage {
    private static var fileURL: URL {
        KumonePaths.applicationSupport.appendingPathComponent("lx-sources.json")
    }

    static func load() -> [LXSourceScript] {
        guard let data = try? Data(contentsOf: fileURL),
              let scripts = try? JSONDecoder().decode([LXSourceScript].self, from: data)
        else { return [] }
        return scripts
    }

    static func save(_ scripts: [LXSourceScript]) {
        do {
            try FileManager.default.createDirectory(
                at: KumonePaths.applicationSupport, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(scripts)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            Logger(subsystem: "sb.moe.imusic", category: "lx-source")
                .error("Failed to persist LX sources: \(error.localizedDescription, privacy: .public)")
        }
    }
}

/// The user's imported LX sources. Every mutation bumps `generation`,
/// which `LXEngineManager` watches to rebuild its JS contexts.
@MainActor
final class LXSourceStore: ObservableObject {
    static let shared = LXSourceStore()

    @Published private(set) var scripts: [LXSourceScript] = []
    @Published private(set) var generation = 0

    private init() {
        scripts = LXSourceStorage.load()
    }

    var enabledScripts: [LXSourceScript] { scripts.filter(\.isEnabled) }

    @discardableResult
    func add(code: String, sourceURL: String?) throws -> LXSourceScript {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw LXSourceError.emptyScript }
        let meta = LXScriptMetadata.parse(code: trimmed)
        let fallbackName = sourceURL
            .flatMap { URL(string: $0)?.lastPathComponent }
            ?? String(localized: "未命名音源")
        let script = LXSourceScript(
            id: UUID(),
            name: meta.name ?? fallbackName,
            version: meta.version,
            scriptDescription: meta.scriptDescription,
            author: meta.author,
            sourceURL: sourceURL,
            code: trimmed,
            isEnabled: true,
            importedAt: Date()
        )
        scripts.append(script)
        persist()
        return script
    }

    func remove(id: UUID) {
        scripts.removeAll { $0.id == id }
        persist()
    }

    func setEnabled(_ isEnabled: Bool, id: UUID) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        scripts[index].isEnabled = isEnabled
        persist()
    }

    /// Replaces the whole LX source list (used by backup/folder restore).
    func replaceAll(with newScripts: [LXSourceScript]) {
        scripts = newScripts
        persist()
    }

    /// Re-downloads a URL-imported script and replaces its code/metadata.
    func refresh(id: UUID) async throws {
        guard let index = scripts.firstIndex(where: { $0.id == id }),
              let urlString = scripts[index].sourceURL,
              let url = URL(string: urlString)
        else { throw LXSourceError.noSourceURL }
        let code = try await Self.fetchScript(at: url)
        let meta = LXScriptMetadata.parse(code: code)
        scripts[index].code = code
        if let name = meta.name { scripts[index].name = name }
        scripts[index].version = meta.version
        scripts[index].scriptDescription = meta.scriptDescription
        scripts[index].author = meta.author
        persist()
    }

    static func fetchScript(at url: URL) async throws -> String {
        var request = URLRequest(url: normalizedImportURL(url))
        request.setValue(LXJSEngine.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw LXSourceError.httpStatus(http.statusCode)
        }
        guard let text = String(data: data, encoding: .utf8), !text.isEmpty else {
            throw LXSourceError.emptyScript
        }
        return text
    }

    /// GitHub file pages don't serve raw JS; rewrite them to the raw host,
    /// like KMusic's importer does.
    static func normalizedImportURL(_ url: URL) -> URL {
        guard url.host == "github.com" else { return url }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 5, parts[2] == "blob" else { return url }
        let rest = parts[4...].joined(separator: "/")
        return URL(string: "https://raw.githubusercontent.com/\(parts[0])/\(parts[1])/\(parts[3])/\(rest)") ?? url
    }

    private func persist() {
        generation += 1
        LXSourceStorage.save(scripts)
    }
}

enum LXSourceError: LocalizedError {
    case emptyScript
    case noSourceURL
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case .emptyScript: return String(localized: "脚本内容为空")
        case .noSourceURL: return String(localized: "该音源没有可刷新的来源地址")
        case .httpStatus(let code): return String(localized: "下载失败（HTTP \(code)）")
        }
    }
}
