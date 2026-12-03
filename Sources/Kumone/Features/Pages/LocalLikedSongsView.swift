import SwiftUI

/// The guest-mode counterpart of the account's 我喜欢的音乐 playlist:
/// favorites kept in the on-device library (see `LocalLibrary`), shown
/// when there is no NetEase session.
struct LocalLikedSongsView: View {
    @EnvironmentObject private var account: AccountStore
    private let player = PlayerService.shared

    var body: some View {
        TrackListScrollView(trackIDs: account.localLikedTracks.map(\.id)) {
            VStack(alignment: .leading, spacing: 20) {
                header
                    .padding(.horizontal, Theme.Layout.contentInset)
                    .padding(.top, 16)
                if account.localLikedTracks.isEmpty {
                    EmptyStateView(icon: "heart", title: "还没有喜欢的歌曲",
                                   subtitle: "点歌曲旁的红心即可收藏，不需要登录")
                        .frame(minHeight: 300)
                }
            }
        } rows: { layout in
            TrackListView(
                tracks: account.localLikedTracks,
                source: .none,
                layout: layout,
                queue: account.localLikedTracks
            )
            .padding(.horizontal, Theme.Layout.contentInset - 10)
        } footer: {
            PlayerClearanceSpacer()
        }
        .navigationTitle("我喜欢的音乐")
    }

    private var header: some View {
        HStack(spacing: 16) {
            Image(systemName: "heart.fill")
                .font(.system(size: 40))
                .foregroundStyle(Theme.accent)
                .frame(width: 104, height: 104)
                .background(Theme.accent.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                Text("我喜欢的音乐")
                    .font(.system(size: 20, weight: .bold))
                Text("\(account.localLikedTracks.count) 首 · 本地收藏")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                Button {
                    player.play(tracks: account.localLikedTracks, source: .none)
                } label: {
                    Label("播放全部", systemImage: "play.fill")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Theme.accentGradient, in: Capsule())
                }
                .buttonStyle(.pressable)
                .disabled(account.localLikedTracks.isEmpty)
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
    }
}
