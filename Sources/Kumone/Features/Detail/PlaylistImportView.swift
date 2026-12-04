import SwiftUI

/// The 导入歌单 sheet: paste a NetEase/QQ playlist link or a plain-text
/// song list, and every song is matched to the best playable copy
/// across platforms (see `PlaylistImportMatcher`) and added to the
/// target collection — a local playlist, or 我喜欢的音乐. Progress is
/// shown while it runs; the result phase reports imported / skipped /
/// failed counts and names every song that no source could serve.
struct PlaylistImportView: View {
    let target: LocalCollectionTarget

    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = PlaylistImportModel()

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
        .onDisappear { model.cancel() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .input:
            inputForm
        case .importing:
            importingView
        case .done:
            resultView
        }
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
                } footer: {
                    Text("每行一首，格式「歌名 - 歌手」，也可以只写歌名。")
                }
            }
            if let error = model.errorMessage {
                Section {
                    Text(error)
                        .foregroundStyle(.red)
                        .font(.system(size: 13))
                }
            }
            Section {
                Button {
                    model.start(target: target, account: account)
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
            } footer: {
                Text("逐首搜索并验证可播放音源，优先原唱、有歌词、音质高的版本；歌单较大时需要等一会儿。已有的歌会自动跳过。")
            }
        }
    }

    // MARK: Progress

    private var importingView: some View {
        VStack(spacing: 16) {
            ProgressView(value: Double(model.doneCount), total: Double(max(model.totalCount, 1)))
                .frame(maxWidth: 320)
            Text("正在导入 \(model.doneCount) / \(model.totalCount)")
                .font(.system(size: 15, weight: .medium))
            if !model.currentTitle.isEmpty {
                Text(model.currentTitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Button("取消导入") {
                model.cancel()
            }
            .padding(.top, 8)
            Text("已导入的歌曲会保留")
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    // MARK: Result

    private var skippedTitle: String {
        switch target {
        case .playlist: return String(localized: "已跳过（歌单已有）")
        case .likedSongs: return String(localized: "已跳过（已在喜欢中）")
        }
    }

    private var resultView: some View {
        List {
            if let outcome = model.outcome {
                Section {
                    resultRow("已导入", count: outcome.imported.count, color: .green)
                    resultRow(skippedTitle, count: outcome.skippedCount, color: .secondary)
                    resultRow("未找到可用音源", count: outcome.failures.count, color: .red)
                }
                if !outcome.failures.isEmpty {
                    Section("未找到可用音源的歌曲") {
                        ForEach(outcome.failures, id: \.self) { failure in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(failure.title)
                                    .font(.system(size: 14))
                                if !failure.artistDisplay.isEmpty {
                                    Text(failure.artistDisplay)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            Section {
                Button {
                    dismiss()
                } label: {
                    HStack {
                        Spacer()
                        Text("完成").fontWeight(.semibold)
                        Spacer()
                    }
                }
            }
        }
    }

    private func resultRow(_ title: String, count: Int, color: Color) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(count) 首")
                .foregroundStyle(color)
                .fontWeight(.medium)
        }
    }
}

@MainActor
final class PlaylistImportModel: ObservableObject {
    enum Mode { case link, text }
    enum Phase { case input, importing, done }

    @Published var mode: Mode = .link
    @Published var linkText = ""
    @Published var songText = ""
    @Published private(set) var phase: Phase = .input
    @Published private(set) var isFetching = false
    @Published var errorMessage: String?
    @Published private(set) var doneCount = 0
    @Published private(set) var totalCount = 0
    @Published private(set) var currentTitle = ""
    @Published private(set) var outcome: PlaylistImportOutcome?

    private var task: Task<Void, Never>?

    func cancel() {
        task?.cancel()
        task = nil
    }

    func start(target: LocalCollectionTarget, account: AccountStore) {
        cancel()
        errorMessage = nil
        outcome = nil
        doneCount = 0
        totalCount = 0
        currentTitle = ""
        task = Task { await run(target: target, account: account) }
    }

    private func run(target: LocalCollectionTarget, account: AccountStore) async {
        // Snapshot the settings once: one import, one configuration.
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
        let config = PlaylistImportConfig(
            platforms: platforms,
            enabledSources: enabled,
            enableUnblock: SettingsManager.shared.enableUnblock,
            qualityLevel: SettingsManager.shared.audioQuality.rawValue)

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

        phase = .importing
        totalCount = sources.count
        // The target decides what "already there" means and where a
        // matched track lands; the matching itself is identical.
        let existing: [Track]
        switch target {
        case .playlist(let playlistID):
            existing = account.localPlaylist(id: playlistID)?.tracks ?? []
        case .likedSongs:
            existing = account.localLikedTracks
        }
        let result = await PlaylistImportRunner.run(
            sources: sources,
            existingTracks: existing,
            config: config,
            progress: { done, _, source in
                self.doneCount = done
                self.currentTitle = source.artists.isEmpty
                    ? source.title
                    : "\(source.title) - \(source.artistDisplay)"
            },
            onImported: { track in
                switch target {
                case .playlist(let playlistID):
                    account.addTrack(track, toLocalPlaylist: playlistID)
                case .likedSongs:
                    account.addTrackToLocalLiked(track)
                }
            })
        if Task.isCancelled {
            phase = .input
            return
        }
        doneCount = sources.count
        outcome = result
        phase = .done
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
