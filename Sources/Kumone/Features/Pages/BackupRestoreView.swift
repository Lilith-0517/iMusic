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
    @State private var shareItem: ShareItem?
    @State private var showDocumentPicker = false
    @State private var pendingRestore: PendingRestore?
    @State private var alert: BackupAlert?

    var body: some View {
        Form {
            Section {
                Toggle("设置", isOn: $includeSettings)
                Toggle("歌单", isOn: $includePlaylists)
                Button {
                    exportBackup()
                } label: {
                    Label("导出备份", systemImage: "square.and.arrow.up")
                }
                .disabled(!includeSettings && !includePlaylists)
            } header: {
                Text("备份")
            } footer: {
                Text("生成一个 JSON 备份文件，包含所选内容。歌单包含全部本地歌单与「我喜欢的音乐」，含歌曲信息和自定义封面；LX 音源脚本本身不在备份内。")
            }

            Section {
                Button {
                    showDocumentPicker = true
                } label: {
                    Label("从文件导入备份", systemImage: "square.and.arrow.down")
                }
            } header: {
                Text("恢复")
            } footer: {
                Text("导入后会先显示备份的摘要，确认后才会替换所选类别的当前数据。")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("备份与恢复")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $shareItem) { item in
            ActivityShareSheet(url: item.url)
        }
        .sheet(isPresented: $showDocumentPicker) {
            BackupDocumentPicker { url in
                if let url { loadBackup(from: url) }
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
        .alert(item: $alert) { alert in
            Alert(title: Text(alert.text))
        }
    }

    private func exportBackup() {
        let backup = BackupManager.makeBackup(
            includeSettings: includeSettings, includePlaylists: includePlaylists)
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

    init(backup: AppBackup, onFinish: @escaping (Bool) -> Void) {
        self.backup = backup
        self.onFinish = onFinish
        _restoreSettings = State(initialValue: backup.settings != nil)
        _restorePlaylists = State(initialValue: backup.library != nil)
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
                        dismiss()
                        onFinish(true)
                    }
                    .fontWeight(.semibold)
                    .disabled(!restoreSettings && !restorePlaylists)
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
#endif
