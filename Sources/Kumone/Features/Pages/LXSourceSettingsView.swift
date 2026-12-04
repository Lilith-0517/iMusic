import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#endif

/// Settings page for LX custom sources: import `.js` scripts by URL or
/// file, enable/disable them, refresh URL-imported ones, delete them.
/// Imported scripts live on-device only (see `LXSourceStore`).
struct LXSourceSettingsView: View {
    @ObservedObject private var store = LXSourceStore.shared
    @State private var showingURLImport = false
    @State private var showingFileImport = false
    @State private var importURLText = ""
    @State private var isImporting = false
    @State private var refreshingID: UUID?
    @State private var pendingDeletion: LXSourceScript?
    @State private var importErrorMessage: String?
    /// What the running scripts actually registered on `inited`, loaded
    /// from the engine — makes silent init failures visible right here.
    @State private var registered: [LXRegisteredSource] = []
    @State private var engineError: String?
    /// The most recent resolution attempt's outcome (success or
    /// failure) across all scripts, so a failed play can be checked
    /// here afterwards instead of leaving no trace.
    @State private var lxOutcome: (note: String, isFailure: Bool)?

    private static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }
    private static var appBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
    }

    /// Real-world `.js` files in the Files app often carry dynamic UTIs or
    /// just `public.data`, which conform to neither the JavaScript UTI nor
    /// plain text — with a narrow type list the picker shows them but taps
    /// never select. Accept broadly here and validate after selection.
    private static var importContentTypes: [UTType] {
        var types: [UTType] = [.javaScript, .plainText, .text, .sourceCode, .data, .item]
        if let js = UTType(filenameExtension: "js"), !types.contains(js) {
            types.insert(js, at: 0)
        }
        return types
    }

    var body: some View {
        platformImportPresenter(content: mainList)
    }

    /// Presents the file picker for the platform: a real
    /// `UIDocumentPickerViewController` on iOS (SwiftUI's `.fileImporter`
    /// proved unreliable in this view — the picker opened but taps never
    /// selected, with any content-type list; the picker's `asCopy` mode
    /// also hands us a plain local file, no security scope needed), and
    /// `.fileImporter` on macOS, where it works.
    @ViewBuilder
    private func platformImportPresenter<Content: View>(content: Content) -> some View {
        #if os(iOS)
        content.sheet(isPresented: $showingFileImport) {
            DocumentPicker { url in importFromFile(.success(url)) }
                .ignoresSafeArea()
        }
        #else
        content.fileImporter(isPresented: $showingFileImport,
                             allowedContentTypes: Self.importContentTypes) { result in
            importFromFile(result)
        }
        #endif
    }

    private var mainList: some View {
        List {
            Section {
                ForEach(store.scripts) { script in
                    scriptRow(script)
                }
                if store.scripts.isEmpty {
                    Text("还没有导入任何音源脚本")
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("LX 音源脚本是洛雪音乐生态的自定义音源格式。导入后，播放无版权歌曲和其它平台的搜索结果时会先向已启用的脚本请求播放地址。脚本在本机 JavaScriptCore 中运行，代码只保存在本地。")
            }

            Section {
                HStack {
                    Text("构建版本")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Self.appVersion) (\(Self.appBuild))")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
            }

            Section {
                if registered.isEmpty {
                    Text("暂无脚本注册音源")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(registered, id: \.id) { source in
                        HStack {
                            Text(source.name)
                            Spacer()
                            Text(source.qualitys.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                if let engineError {
                    Text(engineError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                if let lxOutcome {
                    Text("最近一次解析：\(lxOutcome.note)")
                        .font(.caption)
                        .foregroundStyle(lxOutcome.isFailure ? Color.red : Color.secondary)
                }
            } header: {
                Text("脚本注册的音源")
            } footer: {
                Text("脚本运行时通过 inited 事件注册的音源与可用音质；脚本加载失败时，这里会显示最近一次失败原因；播放时的最近一次解析结果（成功或失败）也会显示在这里。")
            }

            Section {
                Button {
                    showingURLImport = true
                } label: {
                    Label("从 URL 导入", systemImage: "link.badge.plus")
                }
                .disabled(isImporting)
                Button {
                    showingFileImport = true
                } label: {
                    Label("从文件导入", systemImage: "doc.badge.plus")
                }
                .disabled(isImporting)
                if isImporting {
                    HStack {
                        ProgressView()
                        Text("正在导入…")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .alert("导入失败", isPresented: Binding(
                get: { importErrorMessage != nil },
                set: { if !$0 { importErrorMessage = nil } }
            )) {
                Button("好", role: .cancel) { importErrorMessage = nil }
            } message: {
                Text(importErrorMessage ?? "")
            }
        }
        .navigationTitle("LX 自定义音源")
        .task(id: store.generation) {
            registered = await LXEngineManager.shared.registeredSources()
                .values.sorted { $0.id < $1.id }
            engineError = await LXEngineManager.shared.lastFailureReason()
            lxOutcome = LXPlaybackDiagnostics.latestOutcome()
        }
        .alert("从 URL 导入", isPresented: $showingURLImport) {
            TextField("https://…/source.js", text: $importURLText)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                #endif
            Button("取消", role: .cancel) {}
            Button("导入") { importFromURL() }
        } message: {
            Text("粘贴音源脚本的直链地址（GitHub 链接会自动转换为 raw 地址）。")
        }
        .confirmationDialog(
            "删除音源「\(pendingDeletion?.name ?? "")」？",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("删除", role: .destructive) {
                if let script = pendingDeletion { store.remove(id: script.id) }
                pendingDeletion = nil
            }
            Button("取消", role: .cancel) { pendingDeletion = nil }
        }
    }

    private func scriptRow(_ script: LXSourceScript) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(script.name)
                if let detail = detailText(for: script) {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer()
            if refreshingID == script.id {
                ProgressView()
            }
            Toggle("", isOn: Binding(
                get: { script.isEnabled },
                set: { store.setEnabled($0, id: script.id) }
            ))
            .labelsHidden()
        }
        .contextMenu {
            if script.sourceURL != nil {
                Button {
                    refresh(script)
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
            }
            Button(role: .destructive) {
                pendingDeletion = script
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    private func detailText(for script: LXSourceScript) -> String? {
        var parts: [String] = []
        if let version = script.version { parts.append("v\(version)") }
        if let author = script.author { parts.append(author) }
        if let description = script.scriptDescription { parts.append(description) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func importFromURL() {
        let text = importURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text), url.scheme?.hasPrefix("http") == true else {
            ToastCenter.shared.show(String(localized: "链接格式不正确"))
            return
        }
        importURLText = ""
        isImporting = true
        Task {
            defer { isImporting = false }
            do {
                let code = try await LXSourceStore.fetchScript(at: url)
                let script = try store.add(code: code, sourceURL: url.absoluteString)
                ToastCenter.shared.show(String(localized: "已导入音源「\(script.name)」"))
            } catch {
                ToastCenter.shared.show(error.localizedDescription)
            }
        }
    }

    private func importFromFile(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            importErrorMessage = error.localizedDescription
        case .success(let url):
            isImporting = true
            Task {
                defer { isImporting = false }
                do {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url)
                    guard let code = String(data: data, encoding: .utf8) else {
                        importErrorMessage = String(localized: "文件内容不是 UTF-8 文本，无法作为音源脚本导入")
                        return
                    }
                    // The picker accepts broadly (see importContentTypes), so
                    // confirm the pick really is an LX script: a `.js` file
                    // name, or content that talks to the `lx` global.
                    let isJSFile = url.pathExtension.lowercased() == "js"
                    guard isJSFile || Self.looksLikeLXScript(code) else {
                        importErrorMessage = String(localized: "所选文件不是 LX 音源脚本（.js）")
                        return
                    }
                    let script = try store.add(code: code, sourceURL: nil)
                    ToastCenter.shared.show(String(localized: "已导入音源「\(script.name)」"))
                } catch {
                    importErrorMessage = error.localizedDescription
                }
            }
        }
    }

    /// Light sniff for LX source scripts whose file name lost its `.js`
    /// extension: they register with the `lx` global or carry LX metadata.
    private static func looksLikeLXScript(_ code: String) -> Bool {
        let markers = ["globalThis.lx", "lx.on(", "lx.send(", "@name", "musicUrl", "module.exports"]
        return markers.contains { code.contains($0) }
    }

    private func refresh(_ script: LXSourceScript) {
        refreshingID = script.id
        Task {
            defer { refreshingID = nil }
            do {
                try await store.refresh(id: script.id)
                ToastCenter.shared.show(String(localized: "音源已更新"))
            } catch {
                ToastCenter.shared.show(error.localizedDescription)
            }
        }
    }
}

#if os(iOS)
/// A real `UIDocumentPickerViewController`, used because SwiftUI's
/// `.fileImporter` silently ignored taps in this view. `asCopy` delivers
/// a local copy of the picked file, readable without security scoping.
private struct DocumentPicker: UIViewControllerRepresentable {
    var onPick: (URL) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data, .item], asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void

        init(onPick: @escaping (URL) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { onPick(url) }
        }
    }
}
#endif
