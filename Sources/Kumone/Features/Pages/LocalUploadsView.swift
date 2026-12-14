import SwiftUI
import UniformTypeIdentifiers

/// 「本地上传」: audio files the user imported from the Files app.
/// Same rows and layout as 已下载； imported tracks play from the
/// container and can be liked, added to local playlists, and found
/// through search like any other track.
struct LocalUploadsView: View {
    @ObservedObject private var store = LocalUploadStore.shared
    private let player = PlayerService.shared
    @State private var showingImporter = false
    @State private var searchText = ""
    @State private var isSelecting = false
    @State private var selectedIDs: Set<Int> = []
    @State private var confirmDeletion = false
    @State private var pendingDeletion: Set<Int> = []

    private var displayedRecords: [LocalUploadRecord] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return store.records }
        return store.records.filter { record in
            record.title.localizedCaseInsensitiveContains(query)
                || record.artist.localizedCaseInsensitiveContains(query)
                || record.album.localizedCaseInsensitiveContains(query)
                || record.originalFileName.localizedCaseInsensitiveContains(query)
        }
    }

    private var displayedTracks: [Track] { displayedRecords.map(\.track) }

    var body: some View {
        let tracks = displayedTracks
        TrackListScrollView(trackIDs: tracks.map(\.id), spacing: 16) {
            VStack(alignment: .leading, spacing: 16) {
                if isSelecting {
                    selectionHeader(tracks: tracks)
                } else {
                    header(tracks: tracks)
                }
                #if os(macOS)
                // iOS gets the navigation-bar search field; macOS
                // searches from an inline field instead.
                if !store.records.isEmpty {
                    TextField("搜索本地上传", text: $searchText)
                        .textFieldStyle(.roundedBorder)
                        .padding(.horizontal, Theme.Layout.contentInset)
                }
                #endif
                if store.records.isEmpty {
                    emptyState
                } else if tracks.isEmpty {
                    EmptyStateView(icon: "magnifyingglass", title: "没有找到相关结果")
                        .frame(minHeight: 300)
                }
            }
        } rows: { layout in
            TrackListView(tracks: tracks, source: .none,
                          selection: isSelecting ? $selectedIDs : nil,
                          layout: layout)
                .padding(.horizontal, Theme.Layout.contentInset - 10)
        } footer: {
            PlayerClearanceSpacer()
        }
        .background(Platform.windowBackgroundColor)
        .navigationTitle("本地上传")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .automatic),
                    prompt: "搜索本地上传")
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if isSelecting {
                    Button("完成") {
                        selectedIDs = []
                        isSelecting = false
                    }
                } else {
                    Menu {
                        Button {
                            showingImporter = true
                        } label: {
                            Label("导入音频…", systemImage: "square.and.arrow.down")
                        }
                        Button {
                            selectedIDs = []
                            isSelecting = true
                        } label: {
                            Label("选择", systemImage: "checkmark.circle")
                        }
                        .disabled(store.records.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("更多")
                }
            }
        }
        .modifier(LocalAudioImportPresenter(isPresented: $showingImporter) { urls in
            Task { await importPicked(urls) }
        })
        .onChange(of: displayedTracks.map(\.id)) { ids in
            selectedIDs.formIntersection(ids)
            if ids.isEmpty { isSelecting = false }
        }
        .alert("删除所选的 \(pendingDeletion.count) 首本地上传？", isPresented: $confirmDeletion) {
            Button("删除", role: .destructive) { deletePending() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("音频文件会从应用内删除，歌单和「喜欢」中的对应歌曲也会一并移除。")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            EmptyStateView(
                icon: "square.and.arrow.down",
                title: "还没有本地上传",
                subtitle: "从「文件」导入 mp3、m4a、wav、flac 等音频，导入后可离线播放，也能加入歌单和「喜欢」"
            )
            Button {
                showingImporter = true
            } label: {
                Label("导入音频", systemImage: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(Theme.accentGradient, in: Capsule())
            }
            .buttonStyle(.pressable)
            .disabled(store.isImporting)
        }
        .frame(maxWidth: .infinity, minHeight: 300)
    }

    private func header(tracks: [Track]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                songCount
                Spacer(minLength: 12)
                actionRow(tracks: tracks)
            }
            VStack(alignment: .leading, spacing: 12) {
                songCount
                actionRow(tracks: tracks)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Theme.Layout.contentInset)
        .padding(.top, 12)
    }

    private var songCount: some View {
        Text("本地上传 \(store.records.count) 首")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private func actionRow(tracks: [Track]) -> some View {
        HStack(spacing: 10) {
            Button {
                showingImporter = true
            } label: {
                HStack(spacing: 6) {
                    if store.isImporting {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "square.and.arrow.down")
                    }
                    Text(store.isImporting ? String(localized: "导入中…") : String(localized: "导入音频"))
                }
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(.primary.opacity(0.06), in: Capsule())
            }
            .buttonStyle(.pressable)
            .disabled(store.isImporting)

            Button {
                player.play(tracks: tracks, source: .none)
            } label: {
                Label("播放全部", systemImage: "play.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Theme.accentGradient, in: Capsule())
            }
            .buttonStyle(.pressable)
            .disabled(tracks.isEmpty)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func selectionHeader(tracks: [Track]) -> some View {
        HStack(spacing: 12) {
            Text("已选择 \(selectedIDs.count) 首")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            let ids = Set(tracks.map(\.id))
            let allSelected = !ids.isEmpty && ids.isSubset(of: selectedIDs)
            Button(allSelected ? String(localized: "取消全选") : String(localized: "全选")) {
                selectedIDs = allSelected ? [] : ids
            }
            .keyboardShortcut("a", modifiers: .command)
            Button("删除", role: .destructive) {
                pendingDeletion = selectedIDs.intersection(ids)
                confirmDeletion = true
            }
            .disabled(selectedIDs.isEmpty)
        }
        .font(.system(size: 12.5, weight: .medium))
        .buttonStyle(.borderless)
        .padding(.horizontal, Theme.Layout.contentInset)
        .padding(.top, 12)
    }

    private func deletePending() {
        let ids = pendingDeletion
        pendingDeletion = []
        selectedIDs.subtract(ids)
        let records = store.records.filter { ids.contains($0.track.id) }
        store.delete(records: records)
        if !records.isEmpty {
            ToastCenter.shared.show(String(localized: "已删除 \(records.count) 首本地上传"))
        }
    }

    private func importPicked(_ urls: [URL]) async {
        let audioURLs = urls.filter {
            LocalUploadStore.supportedExtensions.contains($0.pathExtension.lowercased())
        }
        let unsupported = urls.count - audioURLs.count
        let result = await store.importFiles(audioURLs)
        var parts: [String] = []
        if result.imported > 0 {
            parts.append(String(localized: "已导入 \(result.imported) 首"))
        }
        if result.skippedDuplicates > 0 {
            parts.append(String(localized: "跳过 \(result.skippedDuplicates) 首重复"))
        }
        let failed = result.failed + unsupported
        if failed > 0 {
            parts.append(String(localized: "\(failed) 个文件无法导入"))
        }
        if !parts.isEmpty {
            ToastCenter.shared.show(parts.joined(separator: "，"))
        }
    }
}

/// Presents the audio picker: a real `UIDocumentPickerViewController`
/// on iOS (SwiftUI's `.fileImporter` proved unreliable in this app —
/// see `LXSourceSettingsView`; `asCopy` hands over local copies, no
/// security scope needed) and `.fileImporter` on macOS.
private struct LocalAudioImportPresenter: ViewModifier {
    @Binding var isPresented: Bool
    var onPick: ([URL]) -> Void

    /// Accept broadly and validate after selection: real-world audio
    /// files in the Files app often carry dynamic UTIs that conform
    /// to neither `public.audio` nor their extension's type.
    private static var contentTypes: [UTType] {
        var types: [UTType] = [.audio, .data, .item]
        for ext in LocalUploadStore.supportedExtensions.sorted() {
            if let type = UTType(filenameExtension: ext), !types.contains(type) {
                types.append(type)
            }
        }
        return types
    }

    func body(content: Content) -> some View {
        #if os(iOS)
        content.sheet(isPresented: $isPresented) {
            LocalAudioDocumentPicker(contentTypes: Self.contentTypes, onPick: onPick)
                .ignoresSafeArea()
        }
        #else
        content.fileImporter(isPresented: $isPresented,
                             allowedContentTypes: Self.contentTypes,
                             allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { onPick(urls) }
        }
        #endif
    }
}

#if os(iOS)
private struct LocalAudioDocumentPicker: UIViewControllerRepresentable {
    let contentTypes: [UTType]
    var onPick: ([URL]) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: contentTypes, asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = true
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void

        init(onPick: @escaping ([URL]) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }
    }
}
#endif
