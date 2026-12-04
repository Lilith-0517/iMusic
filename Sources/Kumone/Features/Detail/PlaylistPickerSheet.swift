import SwiftUI

/// What a multi-select batch does with the picked target collection.
enum PlaylistTransferMode: Identifiable {
    case move
    case copy

    var id: Self { self }

    /// Sheet title: where the selection is headed.
    var title: String {
        self == .move ? String(localized: "移动到") : String(localized: "复制到")
    }
}

/// The native-style target picker behind the multi-select bar's
/// 移动 / 复制 actions: a system list of the local collections —
/// 「我喜欢的音乐」 first, then every local playlist — plus a
/// 新建歌单 row. The source collection itself is never offered.
///
/// 复制 adds the tracks to the target (duplicates skipped) and
/// leaves the source alone; 移动 adds them the same way and then
/// removes them from the source — un-liking when the source is
/// 「我喜欢的音乐」. The outcome is reported through `onComplete`
/// with a ready-to-toast summary.
struct PlaylistPickerSheet: View {
    let mode: PlaylistTransferMode
    let source: LocalCollectionTarget
    let tracks: [Track]
    var onComplete: (String) -> Void

    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var showCreate = false
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                if source != .likedSongs {
                    Section {
                        likedRow
                    }
                }
                Section {
                    ForEach(account.localPlaylists) { playlist in
                        if source != .playlist(playlist.id) {
                            playlistRow(playlist)
                        }
                    }
                    createRow
                }
            }
            .navigationTitle(mode.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .alert("新建歌单", isPresented: $showCreate) {
                TextField("歌单名称", text: $newName)
                Button("创建") {
                    let name = newName.trimmingCharacters(in: .whitespaces)
                    guard !name.isEmpty else { return }
                    let playlist = account.createLocalPlaylist(name: name)
                    transfer(to: .playlist(playlist.id), targetName: playlist.name)
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text(mode == .move ? "所选歌曲将移动到这个新歌单" : "所选歌曲将复制到这个新歌单")
            }
        }
        #if os(iOS)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        #endif
    }

    // MARK: Rows

    private var likedRow: some View {
        Button {
            transfer(to: .likedSongs, targetName: String(localized: "我喜欢的音乐"))
        } label: {
            HStack(spacing: 12) {
                likedCover
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("我喜欢的音乐")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text("\(account.localLikedTracks.count) 首")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var likedCover: some View {
        if let coverURL = account.localLikedCoverURL {
            CachedAsyncImage(url: coverURL.resizedImageURL(120), animated: false)
                .background(Color.secondary.opacity(0.12))
        } else {
            Image(systemName: "heart.fill")
                .font(.system(size: 18))
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.accent.opacity(0.12))
        }
    }

    private func playlistRow(_ playlist: LocalPlaylist) -> some View {
        Button {
            transfer(to: .playlist(playlist.id), targetName: playlist.name)
        } label: {
            HStack(spacing: 12) {
                CachedAsyncImage(url: playlist.coverURL?.resizedImageURL(120), animated: false)
                    .frame(width: 44, height: 44)
                    .background(Color.secondary.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(playlist.name)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text("\(playlist.trackCount) 首")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var createRow: some View {
        Button {
            newName = ""
            showCreate = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 44, height: 44)
                    .background(Color.secondary.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text("新建歌单")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Transfer

    private func transfer(to target: LocalCollectionTarget, targetName: String) {
        let counts: (added: Int, skipped: Int)
        switch target {
        case .likedSongs:
            counts = account.addTracksToLocalLiked(tracks)
        case .playlist(let id):
            counts = account.addTracks(tracks, toLocalPlaylist: id)
        }
        if mode == .move {
            let ids = Set(tracks.map(\.id))
            switch source {
            case .likedSongs:
                account.removeLocalLikedTracks(withIDs: ids)
            case .playlist(let id):
                account.removeTracks(withIDs: ids, fromLocalPlaylist: id)
            }
        }
        let message = summary(targetName: targetName, added: counts.added, skipped: counts.skipped)
        dismiss()
        onComplete(message)
    }

    private func summary(targetName: String, added: Int, skipped: Int) -> String {
        let verb = mode == .move ? String(localized: "已移动") : String(localized: "已复制")
        let count = mode == .move ? tracks.count : added
        var text = String(localized: "\(verb) \(count) 首到「\(targetName)」")
        if skipped > 0 {
            text += String(localized: "（\(skipped) 首已在歌单中，未重复添加）")
        }
        return text
    }
}
