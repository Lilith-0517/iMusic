import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
/// RETIRED: the combined 编辑歌单 sheet (rename + cover form).
/// The playlist detail page now mirrors 我喜欢的音乐 instead —
/// cover editing is the native 封面 alert on the page itself and
/// renaming is its own 重命名歌单 alert — so nothing presents
/// this sheet anymore. Kept comment-only because the snapshot
/// push cannot delete files; `ImageDocumentPicker` below stays
/// live (both collection pages' cover alerts chain into it).
//
// struct LocalPlaylistEditView: View {
//     let playlistID: Int
//     /// Called after the playlist is deleted from this sheet, so the
//     /// detail page behind it can pop as well.
//     var onDeleted: (() -> Void)?
//
//     @EnvironmentObject private var account: AccountStore
//     @Environment(\.dismiss) private var dismiss
//     @State private var name: String = ""
//     @State private var photoItem: PhotosPickerItem?
//     @State private var showFilePicker = false
//     @State private var showDeleteConfirm = false
//
//     private var playlist: LocalPlaylist? { account.localPlaylist(id: playlistID) }
//
//     var body: some View {
//         NavigationStack {
//             coverPresenter(content: form)
//                 .navigationTitle("编辑歌单")
//                 .navigationBarTitleDisplayMode(.inline)
//                 .toolbar {
//                     ToolbarItem(placement: .cancellationAction) {
//                         Button("关闭") { dismiss() }
//                     }
//                 }
//         }
//         .onAppear {
//             if name.isEmpty { name = playlist?.name ?? "" }
//         }
//         .onChange(of: photoItem) { item in
//             guard let item else { return }
//             Task {
//                 if let data = try? await item.loadTransferable(type: Data.self) {
//                     applyCover(data)
//                 } else {
//                     ToastCenter.shared.show(String(localized: "图片读取失败"))
//                 }
//                 photoItem = nil
//             }
//         }
//         .confirmationDialog("删除歌单", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
//             Button("删除", role: .destructive) {
//                 account.deleteLocalPlaylist(id: playlistID)
//                 ToastCenter.shared.show(String(localized: "歌单已删除"))
//                 dismiss()
//                 onDeleted?()
//             }
//             Button("取消", role: .cancel) {}
//         } message: {
//             Text("删除后无法恢复")
//         }
//     }
//
//     private var form: some View {
//         Form {
//             Section("歌单名称") {
//                 TextField("歌单名称", text: $name)
//                 Button("保存名称") {
//                     let trimmed = name.trimmingCharacters(in: .whitespaces)
//                     guard !trimmed.isEmpty else { return }
//                     account.renameLocalPlaylist(id: playlistID, name: trimmed)
//                     ToastCenter.shared.show(String(localized: "已重命名"))
//                 }
//                 .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty
//                           || name.trimmingCharacters(in: .whitespaces) == playlist?.name)
//             }
//
//             Section("封面") {
//                 HStack(spacing: 12) {
//                     CachedAsyncImage(url: playlist?.coverURL?.resizedImageURL(240), animated: false)
//                         .frame(width: 56, height: 56)
//                         .background(Color.secondary.opacity(0.12))
//                         .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
//                     Text(playlist?.customCoverFileName != nil ? "自定义封面" : "封面来自第一首歌")
//                         .font(.system(size: 13))
//                         .foregroundStyle(.secondary)
//                 }
//                 PhotosPicker(selection: $photoItem, matching: .images) {
//                     Label("从相册选择", systemImage: "photo.on.rectangle")
//                 }
//                 Button {
//                     showFilePicker = true
//                 } label: {
//                     Label("从文件选择", systemImage: "folder")
//                 }
//                 if playlist?.customCoverFileName != nil {
//                     Button("移除自定义封面", role: .destructive) {
//                         account.removeLocalPlaylistCover(id: playlistID)
//                         ToastCenter.shared.show(String(localized: "已恢复为歌曲封面"))
//                     }
//                 }
//             }
//
//             Section {
//                 Button("删除歌单", role: .destructive) {
//                     showDeleteConfirm = true
//                 }
//             }
//         }
//     }
//
//     /// Presents the file picker the same way the LX settings page
//     /// does: a real `UIDocumentPickerViewController` on iOS (SwiftUI's
//     /// `.fileImporter` proved unreliable in this app), `.fileImporter`
//     /// on macOS.
//     @ViewBuilder
//     private func coverPresenter<Content: View>(content: Content) -> some View {
//         #if os(iOS)
//         content.sheet(isPresented: $showFilePicker) {
//             ImageDocumentPicker { url in
//                 if let data = try? Data(contentsOf: url) {
//                     applyCover(data)
//                 } else {
//                     ToastCenter.shared.show(String(localized: "图片读取失败"))
//                 }
//             }
//             .ignoresSafeArea()
//         }
//         #else
//         content.fileImporter(isPresented: $showFilePicker, allowedContentTypes: [.image]) { result in
//             if case .success(let url) = result,
//                let data = try? Data(contentsOf: url) {
//                 applyCover(data)
//             } else if case .failure = result {
//                 ToastCenter.shared.show(String(localized: "图片读取失败"))
//             }
//         }
//         #endif
//     }
//
//     private func applyCover(_ data: Data) {
//         if account.setLocalPlaylistCover(id: playlistID, imageData: data) {
//             ToastCenter.shared.show(String(localized: "封面已更新"))
//         } else {
//             ToastCenter.shared.show(String(localized: "这张图片无法使用"))
//         }
//     }
// }

#if os(iOS)
/// A real `UIDocumentPickerViewController` for images, mirroring the
/// LX settings page's picker (`asCopy` hands us a plain local file).
/// Shared by both collection pages' cover alerts.
struct ImageDocumentPicker: UIViewControllerRepresentable {
    var onPick: (URL) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.image], asCopy: true)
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
