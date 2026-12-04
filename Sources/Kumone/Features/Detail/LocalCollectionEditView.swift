import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The one 编辑 popup shared by the two local collection pages —
/// a local playlist's detail page and 「喜欢」. Cover and name both
/// live here, because they are one job: the cover (tap it, or
/// 更换封面， to run the native chooser — 从相册选择 / 从文件选择 /
/// 恢复默认封面） and the name field. The only difference between
/// the two pages is the name: a playlist's can be edited and is
/// applied by 完成； 「喜欢」's name is locked — shown, with a lock
/// note, and never written.
///
/// Presented as a popup sheet (medium detent first), the same
/// presentation family as the playlist picker and the import
/// sheet, so the collection pages' popups all feel like one set.
struct LocalCollectionEditView: View {
    let target: LocalCollectionTarget

    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var nameText = ""
    /// Cover-chooser follow-ups: the alert's buttons set these to
    /// chain into the photo / file pickers once the alert has
    /// dismissed, exactly as the pages' old cover alerts did.
    @State private var showCoverChooser = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var showFilePicker = false

    private var isLiked: Bool { target == .likedSongs }

    private var currentName: String {
        switch target {
        case .playlist(let playlistID):
            return account.localPlaylist(id: playlistID)?.name ?? ""
        case .likedSongs:
            return String(localized: "喜欢")
        }
    }

    private var hasCustomCover: Bool {
        switch target {
        case .playlist(let playlistID):
            return account.localPlaylist(id: playlistID)?.customCoverFileName != nil
        case .likedSongs:
            return account.localLikedCustomCoverFileName != nil
        }
    }

    var body: some View {
        coverFilePicker(content: sheetBody)
    }

    private var sheetBody: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 10) {
                        coverImage
                            .frame(width: 104, height: 104)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Text(hasCustomCover ? "自定义封面" : "默认封面")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                        Button("更换封面") { showCoverChooser = true }
                            .font(.system(size: 14, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .settingsCardRowBackground()
                }
                Section("名称") {
                    if isLiked {
                        HStack {
                            Text(currentName)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Label("不可修改", systemImage: "lock.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.tertiary)
                        }
                        .settingsCardRowBackground()
                    } else {
                        TextField("歌单名称", text: $nameText)
                            .settingsCardRowBackground()
                    }
                }
            }
            // The app's unified sheet system (the same inversion
            // 我的 and 设置 use): white page, light-gray blocks —
            // not the grouped form's gray page with white cards.
            .settingsPageBackground()
            .navigationTitle("编辑")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        saveName()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!isLiked && nameText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { nameText = currentName }
            // The cover chooser is the system-native alert, exactly
            // as the pages used to present it themselves: on iOS 26
            // it carries the native Liquid Glass material and the
            // native pop/spring animation. Its buttons chain into
            // the photo picker below and the file picker in
            // `coverFilePicker`.
            .alert("封面", isPresented: $showCoverChooser) {
                Button("从相册选择") { showPhotoPicker = true }
                Button("从文件选择") { showFilePicker = true }
                if hasCustomCover {
                    Button("恢复默认封面") { removeCover() }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text(hasCustomCover ? "当前：自定义封面" : "当前：默认封面")
            }
            .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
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
        #if os(iOS)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        #endif
    }

    @ViewBuilder
    private var coverImage: some View {
        switch target {
        case .playlist(let playlistID):
            if let coverURL = account.localPlaylist(id: playlistID)?.coverURL {
                CachedAsyncImage(url: coverURL.resizedImageURL(240), animated: false)
                    .frame(width: 104, height: 104)
                    .background(Color.secondary.opacity(0.12))
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 40))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 104, height: 104)
                    .background(Theme.accent.opacity(0.12))
            }
        case .likedSongs:
            if let coverURL = account.localLikedCoverURL {
                CachedAsyncImage(url: coverURL.resizedImageURL(240), animated: false)
                    .frame(width: 104, height: 104)
                    .background(Color.secondary.opacity(0.12))
            } else {
                Image(systemName: "heart.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 104, height: 104)
                    .background(Theme.accent.opacity(0.12))
            }
        }
    }

    // MARK: Cover picking

    /// Presents the file picker the same way the collection pages
    /// always have: a real `UIDocumentPickerViewController` on iOS,
    /// `.fileImporter` on macOS.
    @ViewBuilder
    private func coverFilePicker<Content: View>(content: Content) -> some View {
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
        let applied: Bool
        switch target {
        case .playlist(let playlistID):
            applied = account.setLocalPlaylistCover(id: playlistID, imageData: data)
        case .likedSongs:
            applied = account.setLocalLikedCover(imageData: data)
        }
        if applied {
            ToastCenter.shared.show(String(localized: "封面已更新"))
        } else {
            ToastCenter.shared.show(String(localized: "这张图片无法使用"))
        }
    }

    private func removeCover() {
        switch target {
        case .playlist(let playlistID):
            account.removeLocalPlaylistCover(id: playlistID)
        case .likedSongs:
            account.removeLocalLikedCover()
        }
        ToastCenter.shared.show(String(localized: "已恢复为默认封面"))
    }

    // MARK: Name

    /// Playlists only — 「喜欢」's name is locked, so there is
    /// nothing to save for it. An unchanged or empty name is a no-op.
    private func saveName() {
        guard case .playlist(let playlistID) = target else { return }
        let name = nameText.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name != currentName else { return }
        account.renameLocalPlaylist(id: playlistID, name: name)
    }
}
