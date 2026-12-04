import SwiftUI

/// The floating Liquid Glass capsule that tracks a background
/// playlist import. It lives on the **target collection's page
/// only** — each of the two collection pages renders it for its own
/// collection, and it renders nothing while the manager's active
/// (or finished-but-undismissed) job targets any other collection,
/// so import UI never floats over unrelated pages. While the
/// import runs it shows the target, the processed / total count,
/// and a thin progress bar; when the import finishes it switches
/// to the result summary, which stays on the target page until
/// dismissed, with the failed songs one tap away in
/// `PlaylistImportResultView`. Closing the finished capsule clears
/// the manager back to idle.
struct PlaylistImportCapsule: View {
    /// The collection whose page is hosting this capsule.
    let target: LocalCollectionTarget

    @ObservedObject private var manager = PlaylistImportManager.shared
    @State private var showResult = false

    var body: some View {
        Group {
            if manager.target == target {
                switch manager.phase {
                case .idle:
                    EmptyView()
                case .running:
                    runningCapsule
                case .finished:
                    finishedCapsule
                }
            }
        }
        .sheet(isPresented: $showResult) {
            if let outcome = manager.outcome, let target = manager.target {
                PlaylistImportResultView(outcome: outcome, target: target) {
                    showResult = false
                    manager.dismissResult()
                }
            }
        }
    }

    private var runningCapsule: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text("正在导入到「\(manager.targetName)」")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                Text("\(manager.doneCount) / \(manager.totalCount)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Button {
                    manager.cancel()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("取消导入")
            }
            ProgressView(value: Double(manager.doneCount), total: Double(max(manager.totalCount, 1)))
                .progressViewStyle(.linear)
            if !manager.currentTitle.isEmpty {
                Text(manager.currentTitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .compatGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        // The same whisper of a shadow the pinned search capsule uses.
        .shadow(color: .black.opacity(0.08), radius: 6, y: 1)
    }

    private var finishedCapsule: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(.green)
            if let outcome = manager.outcome {
                Text("已导入 \(outcome.imported.count) 首 · 已跳过 \(outcome.skippedCount) 首")
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                if !outcome.failures.isEmpty {
                    Button("未找到 \(outcome.failures.count) 首") {
                        showResult = true
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .buttonStyle(.plain)
                }
            }
            Spacer()
            Button {
                manager.dismissResult()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .compatGlass(in: Capsule())
        .shadow(color: .black.opacity(0.08), radius: 6, y: 1)
    }
}

/// The import result list — imported / skipped / failed counts and
/// every song no source could serve, by name. This is the same
/// content the import sheet used to trap her on; it now lives here,
/// one tap from the finished capsule.
struct PlaylistImportResultView: View {
    let outcome: PlaylistImportOutcome
    let target: LocalCollectionTarget
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss

    private var skippedTitle: String {
        switch target {
        case .playlist: return String(localized: "已跳过（歌单已有）")
        case .likedSongs: return String(localized: "已跳过（已在喜欢中）")
        }
    }

    var body: some View {
        NavigationStack {
            List {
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
                Section {
                    Button {
                        dismiss()
                        onDone()
                    } label: {
                        HStack {
                            Spacer()
                            Text("完成").fontWeight(.semibold)
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle("导入结果")
            .navigationBarTitleDisplayMode(.inline)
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
