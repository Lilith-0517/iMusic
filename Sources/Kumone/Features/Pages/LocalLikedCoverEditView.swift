import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The cover editor for 我喜欢的音乐: the collection is a system
/// collection — its name is fixed and it cannot be deleted — so the
/// edit sheet from a local playlist reduces to just the custom cover.
/// The pickers mirror `LocalPlaylistEditView`'s cover section.
struct LocalLikedCoverEditView: View {
    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var photoItem: PhotosPickerItem?
    @State private var showFilePicker = false

    var body: some View {
        NavigationStack {
            coverPresenter(content: form)
                .navigationTitle("封面")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { dismiss() }
                    }
                }
        }
        .onChange(of: photoItem) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    applyCover(data)
                } else {
                    ToastCenter.shared.show(String(localized: "图片读取失败"))
                }
                photoItem = nil
            }
        }
    }

    private var form: some View {
        Form {
            Section("封面") {
                HStack(spacing: 12) {
                    coverPreview
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Text(account.localLikedCustomCoverFileName != nil ? "自定义封面" : "默认爱心封面")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("从相册选择", systemImage: "photo.on.rectangle")
                }
                Button {
                    showFilePicker = true
                } label: {
                    Label("从文件选择", systemImage: "folder")
                }
                if account.localLikedCustomCoverFileName != nil {
                    Button("移除自定义封面", role: .destructive) {
                        account.removeLocalLikedCover()
                        ToastCenter.shared.show(String(localized: "已恢复为默认封面"))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var coverPreview: some View {
        if let coverURL = account.localLikedCoverURL {
            CachedAsyncImage(url: coverURL.resizedImageURL(240), animated: false)
                .background(Color.secondary.opacity(0.12))
        } else {
            Image(systemName: "heart.fill")
                .font(.system(size: 24))
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.accent.opacity(0.12))
        }
    }

    /// Presents the file picker the same way the playlist cover
    /// editor does: a real `UIDocumentPickerViewController` on iOS,
    /// `.fileImporter` on macOS.
    @ViewBuilder
    private func coverPresenter<Content: View>(content: Content) -> some View {
        #if os(iOS)
        content.sheet(isPresented: $showFilePicker) {
            ImageDocumentPicker { url in
                if let data = try? Data(contentsOf: url) {
                    applyCover(data)
                } else {
                    ToastCenter.shared.show(String(localized: "图片读取失败"))
                }
            }
            .ignoresSafeArea()
        }
        #else
        content.fileImporter(isPresented: $showFilePicker, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result,
               let data = try? Data(contentsOf: url) {
                applyCover(data)
            } else if case .failure = result {
                ToastCenter.shared.show(String(localized: "图片读取失败"))
            }
        }
        #endif
    }

    private func applyCover(_ data: Data) {
        if account.setLocalLikedCover(imageData: data) {
            ToastCenter.shared.show(String(localized: "封面已更新"))
        } else {
            ToastCenter.shared.show(String(localized: "这张图片无法使用"))
        }
    }
}
