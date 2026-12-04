import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The cover editor for 我喜欢的音乐, presented as a centered popup
/// card rather than a bottom sheet: the collection is a system
/// collection — its name is fixed and it cannot be deleted — so the
/// edit reduces to just the custom cover. The host view shows this in
/// an overlay; tapping the dimmed backdrop or 取消 dismisses it. The
/// pickers mirror `LocalPlaylistEditView`'s cover section.
struct LocalLikedCoverEditView: View {
    @Binding var isPresented: Bool
    @EnvironmentObject private var account: AccountStore
    @State private var photoItem: PhotosPickerItem?
    @State private var showFilePicker = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
                .ignoresSafeArea()
                .onTapGesture { close() }
            coverPresenter(content: card)
                .padding(.horizontal, 44)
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
                close()
            }
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                coverPreview
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text("封面")
                    .font(.system(size: 16, weight: .semibold))
                Text(account.localLikedCustomCoverFileName != nil ? "自定义封面" : "默认封面")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 20)
            .padding(.bottom, 16)

            Divider()
            PhotosPicker(selection: $photoItem, matching: .images) {
                optionLabel("从相册选择", systemImage: "photo.on.rectangle")
            }
            Divider()
            Button {
                showFilePicker = true
            } label: {
                optionLabel("从文件选择", systemImage: "folder")
            }
            .buttonStyle(.plain)
            if account.localLikedCustomCoverFileName != nil {
                Divider()
                Button {
                    account.removeLocalLikedCover()
                    ToastCenter.shared.show(String(localized: "已恢复为默认封面"))
                    close()
                } label: {
                    optionLabel("恢复默认封面", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.plain)
            }
            Divider()
            Button {
                close()
            } label: {
                Text("取消")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.15), radius: 20, y: 8)
        .frame(maxWidth: 320)
    }

    private func optionLabel(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .frame(width: 24)
            Text(title)
                .font(.system(size: 15))
            Spacer()
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 18)
        .frame(height: 48)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var coverPreview: some View {
        if let coverURL = account.localLikedCoverURL {
            CachedAsyncImage(url: coverURL.resizedImageURL(240), animated: false)
                .background(Color.secondary.opacity(0.12))
        } else {
            Image(systemName: "heart.fill")
                .font(.system(size: 30))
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
                close()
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
            close()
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

    private func close() {
        isPresented = false
    }
}
