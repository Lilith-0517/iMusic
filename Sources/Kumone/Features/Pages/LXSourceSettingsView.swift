import SwiftUI
import UniformTypeIdentifiers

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

    var body: some View {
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
        }
        .navigationTitle("LX 自定义音源")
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
        .fileImporter(isPresented: $showingFileImport,
                      allowedContentTypes: [UTType(filenameExtension: "js") ?? .plainText, .plainText]) { result in
            importFromFile(result)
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
        guard case .success(let url) = result else { return }
        isImporting = true
        Task {
            defer { isImporting = false }
            do {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                guard let code = String(data: data, encoding: .utf8) else {
                    throw LXSourceError.emptyScript
                }
                let script = try store.add(code: code, sourceURL: nil)
                ToastCenter.shared.show(String(localized: "已导入音源「\(script.name)」"))
            } catch {
                ToastCenter.shared.show(error.localizedDescription)
            }
        }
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
