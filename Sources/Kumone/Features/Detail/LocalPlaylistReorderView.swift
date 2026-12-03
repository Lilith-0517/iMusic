import SwiftUI

/// Manual ordering for a local playlist: a native list in edit mode,
/// so drag-to-reorder comes from the platform. Saving writes the new
/// order back to the stored order itself (this is the one sort action
/// that changes the data) and returns the detail page to 默认顺序，
/// which is now this order.
struct LocalPlaylistReorderView: View {
    let playlistID: Int

    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: [Track] = []

    var body: some View {
        NavigationStack {
            List {
                ForEach(draft) { track in
                    HStack(spacing: 10) {
                        CachedAsyncImage(url: track.album.picUrl?.resizedImageURL(80), animated: false)
                            .frame(width: 36, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.name)
                                .font(.system(size: 14))
                                .lineLimit(1)
                            Text(track.artistNames)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                }
                .onMove { from, to in
                    draft.move(fromOffsets: from, toOffset: to)
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("手动排序")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        account.reorderLocalPlaylist(id: playlistID,
                                                     orderedTrackIDs: draft.map(\.id))
                        account.setLocalPlaylistSort(id: playlistID, sort: .defaultOrder)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .onAppear {
            if draft.isEmpty {
                draft = account.localPlaylist(id: playlistID)?.tracks ?? []
            }
        }
    }
}
