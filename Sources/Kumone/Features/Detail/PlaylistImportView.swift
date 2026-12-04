import SwiftUI

/// The 导入歌单 sheet: paste a NetEase/QQ playlist link or a plain-text
/// song list. The sheet only validates the input — for a link it
/// fetches the source list here, so a bad link or an empty list is
/// reported in place — and then hands the job to
/// `PlaylistImportManager`, which runs the import in the background
/// (see `PlaylistImportHeaderProgress` for its progress display). Starting
/// an import confirms with a single 已开始导入 alert and dismisses;
/// opening this sheet while an import is already running shows that
/// import's progress instead of the start form.
struct PlaylistImportView: View {
    let target: LocalCollectionTarget

    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = PlaylistImportModel()
    @ObservedObject private var importManager = PlaylistImportManager.shared
    @State private var showStartedAlert = false

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("导入歌单")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") {
                            model.cancel()
                            dismiss()
                        }
                    }
                }
        }
        // A popup, not a full-height page: the same presentation
        // family as the 编辑 popup and the playlist picker (medium
        // detent first, drag indicator shown), so the collection
        // pages' popups all feel like one set.
        #if os(iOS)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        #endif
        .alert("已开始导入", isPresented: $showStartedAlert) {
            Button("知道了") {
                dismiss()
            }
        } message: {
            Text("歌单会在后台慢慢导入，可以先去做别的；回到目标歌单页，顶部会显示进度。")
        }
        .onDisappear { model.cancel() }
    }

    @ViewBuilder
    private var content: some View {
        if importManager.isRunning {
            alreadyRunningView
        } else {
            inputForm
        }
    }

    // MARK: Already running

    /// Shown instead of the start form while a background import is
    /// in flight — one import at a time, and this one keeps going
    /// whether the sheet stays open or not.
    private var alreadyRunningView: some View {
        VStack(spacing: 16) {
            ProgressView(value: Double(importManager.doneCount), total: Double(max(importManager.totalCount, 1)))
                .frame(maxWidth: 320)
            Text("正在导入到「\(importManager.targetName)」 \(importManager.doneCount) / \(importManager.totalCount)")
                .font(.system(size: 15, weight: .medium))
            if !importManager.currentTitle.isEmpty {
                Text(importManager.currentTitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text("导入在后台进行，关掉这个页面也不会停")
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    // MARK: Input

    private var inputForm: some View {
        Form {
            Section {
                Picker("导入方式", selection: $model.mode) {
                    Text("链接").tag(PlaylistImportModel.Mode.link)
                    Text("文本").tag(PlaylistImportModel.Mode.text)
                }
                .pickerStyle(.segmented)
                .settingsCardRowBackground()
            }
            switch model.mode {
            case .link:
                Section {
                    TextField("粘贴网易云或 QQ 音乐的歌单链接", text: $model.linkText, axis: .vertical)
                        .lineLimit(2...4)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .settingsCardRowBackground()
                } footer: {
                    Text("支持分享文本里带的链接、歌单 ID；会读取来源歌单的全部歌曲，再逐首在各平台匹配可播放的版本。")
                }
            case .text:
                Section {
                    TextEditor(text: $model.songText)
                        .frame(minHeight: 180)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .settingsCardRowBackground()
                } footer: {
                    Text("每行一首，格式「歌名 - 歌手」，也可以只写歌名。")
                }
            }
            if let error = model.errorMessage {
                Section {
                    Text(error)
                        .foregroundStyle(.red)
                        .font(.system(size: 13))
                        .settingsCardRowBackground()
                }
            }
            Section {
                Button {
                    model.start(target: target, account: account) {
                        showStartedAlert = true
                    }
                } label: {
                    HStack {
                        Spacer()
                        if model.isFetching {
                            ProgressView()
                            Text("正在读取歌单…")
                        } else {
                            Text("开始导入")
                                .fontWeight(.semibold)
                        }
                        Spacer()
                    }
                }
                .disabled(model.isFetching)
                .settingsCardRowBackground()
            } footer: {
                Text("逐首搜索并验证可播放音源，优先原唱、有歌词、音质高的版本；开始后会在后台导入，不用停在这个页面等。已有的歌会自动跳过。")
            }
        }
        // The app's unified sheet system (the same inversion 我的
        // and 设置 use): white page, light-gray blocks — not the
        // grouped form's gray page with white cards.
        .settingsPageBackground()
    }
}

@MainActor
final class PlaylistImportModel: ObservableObject {
    enum Mode { case link, text }

    @Published var mode: Mode = .link
    @Published var linkText = ""
    @Published var songText = ""
    @Published private(set) var isFetching = false
    @Published var errorMessage: String?

    /// The validation/fetch task only — the import itself belongs to
    /// the manager once it starts, so cancelling this (sheet closed,
    /// 取消 tapped) never kills a running import.
    private var task: Task<Void, Never>?

    func cancel() {
        task?.cancel()
        task = nil
    }

    /// Validates the input and, for links, fetches the source list
    /// here in the sheet, so a bad link or an empty list is reported
    /// in place and no background job starts. Once the songs are
    /// known, hands them to `PlaylistImportManager` and fires
    /// `onStarted`, which the sheet turns into its 已开始导入 alert.
    func start(target: LocalCollectionTarget, account: AccountStore, onStarted: @escaping () -> Void) {
        cancel()
        errorMessage = nil
        task = Task {
            let sources: [PlaylistImportSourceTrack]
            switch mode {
            case .link:
                isFetching = true
                do {
                    sources = try await fetchLinkedPlaylist()
                } catch {
                    isFetching = false
                    if !Task.isCancelled {
                        errorMessage = (error as? PlaylistImportError)?.errorDescription
                            ?? error.localizedDescription
                    }
                    return
                }
                isFetching = false
            case .text:
                sources = PlaylistImportFetcher.parseText(songText)
            }
            guard !Task.isCancelled else { return }
            guard !sources.isEmpty else {
                errorMessage = PlaylistImportError.emptySource.errorDescription
                return
            }
            let targetName: String
            switch target {
            case .playlist(let playlistID):
                targetName = account.localPlaylist(id: playlistID)?.name ?? String(localized: "歌单")
            case .likedSongs:
                targetName = String(localized: "喜欢")
            }
            if PlaylistImportManager.shared.start(
                target: target,
                targetName: targetName,
                sources: sources,
                config: Self.makeConfig(),
                account: account
            ) {
                onStarted()
            }
        }
    }

    /// Snapshots the settings once: one import, one configuration.
    private static func makeConfig() -> PlaylistImportConfig {
        let enabled = SettingsManager.shared.enabledAudioSourceIDs
        var platforms: [TrackPlatform] = [.netease]
        for (platform, sourceID) in [(TrackPlatform.kuwo, AudioSourceID.kuwo),
                                     (.kugou, AudioSourceID.kugou),
                                     (.qq, AudioSourceID.qq),
                                     (.migu, AudioSourceID.migu)] {
            // A platform is searchable when its own source is enabled,
            // or when LX is — LX sources resolve every platform.
            if enabled.contains(sourceID) || enabled.contains(.lx) {
                platforms.append(platform)
            }
        }
        return PlaylistImportConfig(
            platforms: platforms,
            enabledSources: enabled,
            enableUnblock: SettingsManager.shared.enableUnblock,
            qualityLevel: SettingsManager.shared.audioQuality.rawValue)
    }

    /// Resolves the link-mode input to a source track list: parse,
    /// follow a short link once if the paste didn't parse, and fall
    /// back from NetEase to QQ for a bare numeric ID.
    private func fetchLinkedPlaylist() async throws -> [PlaylistImportSourceTrack] {
        var link = PlaylistImportFetcher.parseLink(linkText)
        if link == nil {
            link = await PlaylistImportFetcher.resolveShortLink(linkText)
        }
        guard let link else { throw PlaylistImportError.unrecognizedLink }
        switch link {
        case .netease(let id):
            return try await PlaylistImportFetcher.fetchNetEase(id: id).tracks
        case .qq(let id):
            return try await PlaylistImportFetcher.fetchQQ(id: id).tracks
        case .bareID(let digits):
            if let intID = Int(digits),
               let fetched = try? await PlaylistImportFetcher.fetchNetEase(id: intID),
               !fetched.tracks.isEmpty {
                return fetched.tracks
            }
            return try await PlaylistImportFetcher.fetchQQ(id: digits).tracks
        }
    }
}
