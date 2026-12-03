import SwiftUI

/// A playlist stored only on this device (see `LocalLibrary`). Same page
/// scaffold as the online detail view, but the tracks come from
/// `AccountStore`'s local library and every edit stays on the device —
/// no NetEase account is involved at any point.
struct LocalPlaylistDetailView: View {
    let playlistID: Int

    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    private let player = PlayerService.shared
    @State private var showRename = false
    @State private var renameText = ""
    @State private var showDeleteConfirm = false

    private var playlist: LocalPlaylist? { account.localPlaylist(id: playlistID) }

    var body: some View {
        TrackListScrollView(trackIDs: playlist?.tracks.map(\.id) ?? []) {
            VStack(alignment: .leading, spacing: 20) {
                if let playlist {
                    header(playlist)
                        .padding(.horizontal, Theme.Layout.contentInset)
                        .padding(.top, 16)
                    if playlist.tracks.isEmpty {
                        EmptyStateView(icon: "music.note.list", title: "歌单还是空的",
                                       subtitle: "在歌曲菜单里选「收藏到歌单…」添加")
                            .frame(minHeight: 300)
                    }
                } else {
                    EmptyStateView(icon: "music.note.list", title: "歌单不存在")
                        .frame(minHeight: 300)
                }
            }
        } rows: { layout in
            if let playlist {
                TrackListView(
                    tracks: playlist.tracks,
                    source: .playlist(playlistID),
                    removableFromPlaylistID: playlistID,
                    onRemoved: { account.removeTrack($0, fromLocalPlaylist: playlistID) },
                    layout: layout,
                    queue: playlist.tracks
                )
                .padding(.horizontal, Theme.Layout.contentInset - 10)
            }
        } footer: {
            PlayerClearanceSpacer()
        }
        .navigationTitle(playlist?.name ?? "")
        .toolbar {
            if playlist != nil {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            renameText = playlist?.name ?? ""
                            showRename = true
                        } label: {
                            Label("重命名", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label("删除歌单", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("更多")
                }
            }
        }
        .alert("重命名歌单", isPresented: $showRename) {
            TextField("歌单名称", text: $renameText)
            Button("保存") {
                let name = renameText.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                account.renameLocalPlaylist(id: playlistID, name: name)
            }
            Button("取消", role: .cancel) {}
        }
        .confirmationDialog("删除歌单", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                account.deleteLocalPlaylist(id: playlistID)
                ToastCenter.shared.show(String(localized: "歌单已删除"))
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后无法恢复")
        }
    }

    private func header(_ playlist: LocalPlaylist) -> some View {
        HStack(spacing: 16) {
            CachedAsyncImage(url: playlist.coverURL?.resizedImageURL(240), animated: false)
                .frame(width: 104, height: 104)
                .background(Color.secondary.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                Text(playlist.name)
                    .font(.system(size: 20, weight: .bold))
                    .lineLimit(2)
                Text("\(playlist.trackCount) 首 · 本地歌单")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                Button {
                    player.play(tracks: playlist.tracks, source: .playlist(playlistID))
                } label: {
                    Label("播放全部", systemImage: "play.fill")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Theme.accentGradient, in: Capsule())
                }
                .buttonStyle(.pressable)
                .disabled(playlist.tracks.isEmpty)
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
    }
}
