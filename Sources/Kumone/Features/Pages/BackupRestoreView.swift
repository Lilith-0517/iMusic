#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

/// 设置 → 数据 → 备份与恢复：export the settings and/or the local
/// library to one JSON backup file, and restore from one. Restore is
/// two-step — the picked file is decoded and summarized first, and
/// nothing is applied until the user confirms which portions to
/// replace. See `AppBackup.swift` for the file format.
struct BackupRestoreView: View {
    @State private var includeSettings = true
    @State private var includePlaylists = true
    @State private var includeLXSources = true
    @State private var shareItem: ShareItem?
    @State private var exportFolderItem: ShareItem?
    @State private var showDocumentPicker = false
    @State private var showFolderPicker = false
    @State private var pendingRestore: PendingRestore?
    @State private var pendingFolderImport: PendingFolderImport?
    @State private var isBusy = false
    @State private var alert: BackupAlert?

    var body: some View {
        Form {
            Section {
                Toggle("设置", isOn: $includeSettings)
                Toggle("歌单", isOn: $includePlaylists)
                Toggle("音源（LX 自定义音源）", isOn: $includeLXSources)
                Button {
                    exportBackup()
                } label: {
                    Label("导出备份", systemImage: "square.and.arrow.up")
                }
                .disabled(!includeSettings && !includePlaylists && !includeLXSources)
            } header: {
                Text("备份")
            } footer: {
                Text("生成一个 JSON 备份文件，包含所选内容。歌单包含全部本地歌单、「喜欢」、自定义封面与本地上传；音源包含全部已导入的 LX 音源脚本。")
            }

            Section {
                Button {
                    exportOfflineFolder()
                } label: {
                    HStack {
                        Label("导出已下载与音源文件夹", systemImage: "folder.badge.plus")
                        if isBusy {
                            Spacer()
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(isBusy)
            } header: {
                Text("离线下载搬家")
            } footer: {
                Text("把「已下载」的音频文件、离线索引和 LX 音源完整导出成一个文件夹，适合换机或跨容器迁移（无需把大音频塞进 JSON）。")
            }

            Section {
                Button {
                    showDocumentPicker = true
                } label: {
                    Label("从文件导入备份", systemImage: "square.and.arrow.down")
                }
                Button {
                    showFolderPicker = true
                } label: {
                    Label("从文件夹导入已下载与音源", systemImage: "folder")
                }
                .disabled(isBusy)
            } header: {
                Text("恢复")
            } footer: {
                Text("支持直接选择 LiveContainer 中 iMusic 的数据文件夹（iMusic 或 Offline），也支持选择上方导出的备份文件夹。导入前会先显示摘要确认。")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("备份与恢复")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $shareItem) { item in
            ActivityShareSheet(url: item.url)
        }
        .sheet(item: $exportFolderItem) { item in
            FolderExportPicker(url: item.url) {
                exportFolderItem = nil
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showDocumentPicker) {
            BackupDocumentPicker { url in
                if let url { loadBackup(from: url) }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showFolderPicker) {
            FolderDocumentPicker { url in
                if let url { inspectOfflineFolder(at: url) }
            }
            .ignoresSafeArea()
        }
        .sheet(item: $pendingRestore) { pending in
            RestoreConfirmView(backup: pending.backup) { didRestore in
                pendingRestore = nil
                if didRestore {
                    alert = BackupAlert(text: String(localized: "恢复完成"))
                }
            }
        }
        .sheet(item: $pendingFolderImport) { pending in
            FolderImportConfirmView(
                info: pending.info,
                onCancel: {
                    pending.stopAccess()
                    pendingFolderImport = nil
                },
                onConfirm: { importOffline, importLX in
                    pendingFolderImport = nil
                    applyFolderImport(pending, importOffline: importOffline, importLX: importLX)
                }
            )
        }
        .alert(item: $alert) { alert in
            Alert(title: Text(alert.text))
        }
    }

    private func exportBackup() {
        let backup = BackupManager.makeBackup(
            includeSettings: includeSettings,
            includePlaylists: includePlaylists,
            includeLXSources: includeLXSources
        )
        do {
            let data = try BackupManager.encode(backup)
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(BackupManager.suggestedFileName(for: backup.createdAt))
            try data.write(to: url, options: .atomic)
            shareItem = ShareItem(url: url)
        } catch {
            alert = BackupAlert(text: String(localized: "导出失败：\(error.localizedDescription)"))
        }
    }

    private func exportOfflineFolder() {
        isBusy = true
        let offlineDir = OfflineStore.shared.directory
        let lxURL = KumonePaths.applicationSupport.appendingPathComponent("lx-sources.json")
        let folderName = BackupManager.suggestedOfflineFolderName()
        Task.detached(priority: .userInitiated) {
            do {
                let fm = FileManager.default
                let dest = fm.temporaryDirectory.appendingPathComponent(folderName, isDirectory: true)
                if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
                try fm.createDirectory(at: dest, withIntermediateDirectories: true)
                var copiedSomething = false
                if fm.fileExists(atPath: offlineDir.path) {
                    try fm.copyItem(at: offlineDir, to: dest.appendingPathComponent("Offline", isDirectory: true))
                    copiedSomething = true
                }
                if fm.fileExists(atPath: lxURL.path) {
                    try fm.copyItem(at: lxURL, to: dest.appendingPathComponent("lx-sources.json"))
                    copiedSomething = true
                }
                guard copiedSomething else {
                    await MainActor.run {
                        isBusy = false
                        alert = BackupAlert(text: String(localized: "当前没有可导出的已下载歌曲或音源"))
                    }
                    return
                }
                await MainActor.run {
                    isBusy = false
                    exportFolderItem = ShareItem(url: dest)
                }
            } catch {
                await MainActor.run {
                    isBusy = false
                    alert = BackupAlert(text: String(localized: "导出失败：\(error.localizedDescription)"))
                }
            }
        }
    }

    private func inspectOfflineFolder(at url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        isBusy = true
        Task.detached(priority: .userInitiated) {
            let info = OfflineFolderInfo.inspect(url: url)
            await MainActor.run {
                isBusy = false
                guard info.hasContent else {
                    if accessed { url.stopAccessingSecurityScopedResource() }
                    alert = BackupAlert(text: String(localized: "未在该文件夹内找到已下载索引或音源文件，请选择 iMusic 或 Offline 文件夹"))
                    return
                }
                pendingFolderImport = PendingFolderImport(
                    info: info,
                    scopedURL: accessed ? url : nil
                )
            }
        }
    }

    private func applyFolderImport(
        _ pending: PendingFolderImport,
        importOffline: Bool,
        importLX: Bool
    ) {
        isBusy = true
        Task {
            defer { pending.stopAccess() }
            do {
                if importOffline, let offlineDir = pending.info.offlineDirectory {
                    try await OfflineStore.shared.replaceDirectory(from: offlineDir)
                    await DownloadManager.shared.reloadAfterImport()
                }
                if importLX, let scripts = pending.info.lxSources {
                    BackupManager.applyLXSources(scripts)
                }
                isBusy = false
                alert = BackupAlert(text: String(localized: "导入完成"))
            } catch {
                isBusy = false
                alert = BackupAlert(text: String(localized: "导入失败：\(error.localizedDescription)"))
            }
        }
    }

    private func loadBackup(from url: URL) {
        do {
            let data = try Data(contentsOf: url)
            pendingRestore = PendingRestore(backup: try BackupManager.decode(data))
        } catch let error as BackupError {
            alert = BackupAlert(text: error.localizedDescription)
        } catch {
            alert = BackupAlert(text: BackupError.invalidFile.localizedDescription)
        }
    }
}

/// The pre-restore summary: what the file is, what it contains, which
/// portions to apply, and the replacement warning.
private struct RestoreConfirmView: View {
    let backup: AppBackup
    let onFinish: (Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var restoreSettings: Bool
    @State private var restorePlaylists: Bool
    @State private var restoreLXSources: Bool

    init(backup: AppBackup, onFinish: @escaping (Bool) -> Void) {
        self.backup = backup
        self.onFinish = onFinish
        _restoreSettings = State(initialValue: backup.settings != nil)
        _restorePlaylists = State(initialValue: backup.library != nil)
        _restoreLXSources = State(initialValue: backup.lxSources != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("备份时间", value: Self.dateFormatter.string(from: backup.createdAt))
                    if let appVersion = backup.appVersion {
                        LabeledContent("备份版本", value: "iMusic \(appVersion)")
                    }
                    if backup.settings != nil {
                        LabeledContent("设置", value: "包含")
                    }
                    if let library = backup.library {
                        LabeledContent("歌单",
                                       value: "\(library.playlists.count) 个歌单 · \(library.likedTracks.count) 首喜欢的歌曲")
                    }
                    if let sources = backup.lxSources {
                        LabeledContent("音源", value: "\(sources.count) 个 LX 音源")
                    }
                } header: {
                    Text("备份内容")
                }

                Section {
                    if backup.settings != nil {
                        Toggle("恢复设置", isOn: $restoreSettings)
                    }
                    if backup.library != nil {
                        Toggle("恢复歌单", isOn: $restorePlaylists)
                    }
                    if backup.lxSources != nil {
                        Toggle("恢复音源", isOn: $restoreLXSources)
                    }
                } header: {
                    Text("选择要恢复的内容")
                } footer: {
                    Text("恢复会替换当前设备上所选类别的全部数据，此操作不可撤销。")
                        .foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("恢复备份")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") {
                        dismiss()
                        onFinish(false)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("恢复") {
                        if restoreSettings, let settings = backup.settings {
                            BackupManager.applySettings(settings)
                        }
                        if restorePlaylists, let library = backup.library {
                            BackupManager.applyLibrary(library)
                        }
                        if restoreLXSources, let sources = backup.lxSources {
                            BackupManager.applyLXSources(sources)
                        }
                        dismiss()
                        onFinish(true)
                    }
                    .fontWeight(.semibold)
                    .disabled(!restoreSettings && !restorePlaylists && !restoreLXSources)
                }
            }
        }
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}

private struct PendingRestore: Identifiable {
    let id = UUID()
    let backup: AppBackup
}

private struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct BackupAlert: Identifiable {
    let id = UUID()
    let text: String
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// A real `UIDocumentPickerViewController`, mirroring the one in
/// `LXSourceSettingsView` (SwiftUI's `.fileImporter` proved unreliable
/// in this app). `asCopy: true` hands us a plain file URL with no
/// security-scope bookkeeping.
private struct BackupDocumentPicker: UIViewControllerRepresentable {
    let onPick: (URL?) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.json, .data, .item], asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL?) -> Void

        init(onPick: @escaping (URL?) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls.first)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onPick(nil)
        }
    }
}

private struct OfflineFolderInfo {
    let sourceURL: URL
    let offlineDirectory: URL?
    let audioFileCount: Int
    let offlineTotalBytes: Int64
    let lxSources: [LXSourceScript]?

    var hasContent: Bool {
        offlineDirectory != nil || (lxSources != nil)
    }

    static func inspect(url: URL) -> OfflineFolderInfo {
        let fm = FileManager.default
        let nestedOffline = url.appendingPathComponent("Offline", isDirectory: true)
        let offlineDir: URL?
        if fm.fileExists(atPath: nestedOffline.appendingPathComponent("index.sqlite").path) {
            offlineDir = nestedOffline
        } else if fm.fileExists(atPath: url.appendingPathComponent("index.sqlite").path) {
            offlineDir = url
        } else {
            offlineDir = nil
        }

        var audioCount = 0
        var totalBytes: Int64 = 0
        if let offlineDir,
           let enumerator = fm.enumerator(
               at: offlineDir,
               includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
               options: [.skipsHiddenFiles]
           ) {
            for case let fileURL as URL in enumerator {
                guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                      values.isRegularFile == true else { continue }
                totalBytes += Int64(values.fileSize ?? 0)
                if fileURL.deletingLastPathComponent().lastPathComponent == "audio" {
                    audioCount += 1
                }
            }
        }

        let lxURL = url.appendingPathComponent("lx-sources.json")
        let lxSources: [LXSourceScript]? = {
            guard fm.fileExists(atPath: lxURL.path),
                  let data = try? Data(contentsOf: lxURL),
                  let scripts = try? JSONDecoder().decode([LXSourceScript].self, from: data)
            else { return nil }
            return scripts
        }()

        return OfflineFolderInfo(
            sourceURL: url,
            offlineDirectory: offlineDir,
            audioFileCount: audioCount,
            offlineTotalBytes: totalBytes,
            lxSources: lxSources
        )
    }
}

private struct PendingFolderImport: Identifiable {
    let id = UUID()
    let info: OfflineFolderInfo
    let scopedURL: URL?

    func stopAccess() {
        scopedURL?.stopAccessingSecurityScopedResource()
    }
}

private struct FolderImportConfirmView: View {
    let info: OfflineFolderInfo
    let onCancel: () -> Void
    let onConfirm: (Bool, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var importOffline: Bool
    @State private var importLX: Bool

    init(
        info: OfflineFolderInfo,
        onCancel: @escaping () -> Void,
        onConfirm: @escaping (Bool, Bool) -> Void
    ) {
        self.info = info
        self.onCancel = onCancel
        self.onConfirm = onConfirm
        _importOffline = State(initialValue: info.offlineDirectory != nil)
        _importLX = State(initialValue: info.lxSources != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("已选文件夹", value: info.sourceURL.lastPathComponent)
                    if info.offlineDirectory != nil {
                        let sizeText = ByteCountFormatter.string(
                            fromByteCount: info.offlineTotalBytes, countStyle: .file)
                        LabeledContent("已下载", value: "\(info.audioFileCount) 个音频 · \(sizeText)")
                    }
                    if let scripts = info.lxSources {
                        LabeledContent("音源", value: "\(scripts.count) 个 LX 音源")
                    }
                } header: {
                    Text("检测到的内容")
                }

                Section {
                    if info.offlineDirectory != nil {
                        Toggle("导入已下载音频", isOn: $importOffline)
                    }
                    if info.lxSources != nil {
                        Toggle("导入 LX 音源", isOn: $importLX)
                    }
                } header: {
                    Text("选择要导入的内容")
                } footer: {
                    Text("导入会替换当前设备上所选类别的全部数据，此操作不可撤销。")
                        .foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("从文件夹导入")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") {
                        dismiss()
                        onCancel()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("导入") {
                        dismiss()
                        onConfirm(importOffline, importLX)
                    }
                    .fontWeight(.semibold)
                    .disabled(!importOffline && !importLX)
                }
            }
        }
    }
}

private struct FolderDocumentPicker: UIViewControllerRepresentable {
    let onPick: (URL?) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL?) -> Void

        init(onPick: @escaping (URL?) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls.first)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onPick(nil)
        }
    }
}

private struct FolderExportPicker: UIViewControllerRepresentable {
    let url: URL
    let onFinish: () -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onFinish: () -> Void

        init(onFinish: @escaping () -> Void) {
            self.onFinish = onFinish
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onFinish()
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onFinish()
        }
    }
}
#endif
