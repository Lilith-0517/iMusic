import SwiftUI

/// The compact progress row for a background playlist import. It
/// lives **inside the target collection page's header block**,
/// under the cover / title / play-buttons row, at the header's own
/// width and type scale (the meta line's 12.5 pt), on a Liquid
/// Glass card styled after the pages' pinned search capsule —
/// same glass, same whisper shadow, and the same capsule shape
/// as everything around it (the search capsule below it, the
/// play buttons, the mini player are all full capsules with
/// round ends); the two lines sit inside the capsule with the
/// search capsule's own padding. Each of the two collection pages
/// renders it for its own collection, and it renders nothing
/// while the manager's active (or finished-but-undismissed) job
/// targets any other collection. While the import runs it is one
/// small line — 正在导入， the processed / total count, the current
/// song in secondary text, a small ✕ to cancel — over a hairline
/// progress bar; when the import finishes the same spot becomes
/// the result summary, which stays until dismissed, with the
/// failed songs one tap away in `PlaylistImportResultView`.
/// Closing the finished row clears the manager back to idle.
struct PlaylistImportHeaderProgress: View {
    /// The collection whose page is hosting this row.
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
                    runningRow
                case .finished:
                    finishedRow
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

    private var progressFraction: CGFloat {
        CGFloat(manager.doneCount) / CGFloat(max(manager.totalCount, 1))
    }

    /// The row on its Liquid Glass card: the pinned search
    /// capsule's treatment, verbatim — a full capsule in the
    /// app's glass with a whisper of a shadow, the search
    /// capsule's own padding (14 horizontal, 10 vertical, which
    /// gives the two lines comfortable room inside the round
    /// ends) — stretched to the header's full width.
    private func glassCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .compatGlass(in: Capsule())
            // The search capsule's whisper shadow, verbatim.
            .shadow(color: .black.opacity(0.08), radius: 6, y: 1)
    }

    private var runningRow: some View {
        glassCard {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("正在导入")
                    .font(.system(size: 12.5, weight: .semibold))
                Text("· \(manager.doneCount) / \(manager.totalCount)")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                if !manager.currentTitle.isEmpty {
                    Text(manager.currentTitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Button {
                    manager.cancel()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("取消导入")
            }
            // A hairline bar at the header's scale: a whisper of
            // secondary for the track, the accent for the fill.
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.secondary.opacity(0.18))
                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: geometry.size.width * progressFraction)
                }
            }
            .frame(height: 3)
        }
        }
    }

    private var finishedRow: some View {
        glassCard {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(.green)
            if let outcome = manager.outcome {
                Text("已导入 \(outcome.imported.count) 首 · 已跳过 \(outcome.skippedCount) 首")
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                if !outcome.failures.isEmpty {
                    Button("未找到 \(outcome.failures.count) 首") {
                        showResult = true
                    }
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 4)
            Button {
                manager.dismissResult()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭")
        }
        }
    }
}

/// The import result list — imported / skipped / failed counts and
/// every song no source could serve, by name. This is the same
/// content the import sheet used to trap her on; it now lives here,
/// one tap from the finished header row.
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
