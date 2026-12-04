import Combine
import Foundation

/// App-level owner of playlist imports. The import sheet validates
/// the input and fetches the source list; once the songs are known it
/// hands them here, and this manager runs the import as an
/// unstructured task that outlives the sheet — she can close the
/// sheet, switch tabs, go do anything else, and the import keeps
/// going. Progress and the final outcome live here so the floating
/// progress capsule (`PlaylistImportCapsule`) can render them from
/// anywhere.
///
/// One import at a time: a second start while one is running is
/// refused, and the import sheet shows the running import's progress
/// instead of its start form.
///
/// Like the app's other shared stores this is a plain
/// ObservableObject; every mutation happens on the main actor —
/// `start` is called from the (main-actor) import model, the
/// runner's callbacks are main-actor closures, and completion hops
/// back explicitly.
final class PlaylistImportManager: ObservableObject {
    static let shared = PlaylistImportManager()

    enum Phase: Equatable {
        case idle
        case running
        case finished
    }

    @Published private(set) var phase: Phase = .idle
    /// The collection being imported into; the result view words its
    /// skipped row from this.
    @Published private(set) var target: LocalCollectionTarget?
    /// Display name of the target collection, for the capsule.
    @Published private(set) var targetName = ""
    @Published private(set) var doneCount = 0
    @Published private(set) var totalCount = 0
    @Published private(set) var currentTitle = ""
    @Published private(set) var outcome: PlaylistImportOutcome?

    var isRunning: Bool { phase == .running }

    private var task: Task<Void, Never>?

    private init() {}

    /// Starts a background import of `sources` into `target`.
    /// Matching and dedupe are the runner's, unchanged; matched
    /// tracks are written to the store as they land, exactly like
    /// the old in-sheet flow. Returns false when an import is
    /// already running.
    @discardableResult
    func start(target: LocalCollectionTarget,
               targetName: String,
               sources: [PlaylistImportSourceTrack],
               config: PlaylistImportConfig,
               account: AccountStore) -> Bool {
        guard phase != .running else { return false }
        self.target = target
        self.targetName = targetName
        doneCount = 0
        totalCount = sources.count
        currentTitle = ""
        outcome = nil
        phase = .running

        // The target decides what "already there" means; snapshot it
        // now, before the first matched track lands.
        let existing: [Track]
        switch target {
        case .playlist(let playlistID):
            existing = account.localPlaylist(id: playlistID)?.tracks ?? []
        case .likedSongs:
            existing = account.localLikedTracks
        }
        task = Task {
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
            let wasCancelled = Task.isCancelled
            await MainActor.run {
                self.finish(with: result, total: sources.count, wasCancelled: wasCancelled)
            }
        }
        return true
    }

    /// Cancels the running import; whatever already landed stays
    /// landed, and the partial outcome is still reported.
    func cancel() {
        task?.cancel()
    }

    /// Dismisses the finished capsule and resets to idle.
    func dismissResult() {
        guard phase == .finished else { return }
        phase = .idle
        outcome = nil
        target = nil
        targetName = ""
        doneCount = 0
        totalCount = 0
        currentTitle = ""
    }

    private func finish(with result: PlaylistImportOutcome, total: Int, wasCancelled: Bool) {
        task = nil
        doneCount = total
        currentTitle = ""
        // A cancel before anything resolved leaves nothing worth
        // reporting — go straight back to idle instead of parking a
        // "0 首" capsule on screen.
        if wasCancelled, result.imported.isEmpty, result.failures.isEmpty, result.skippedCount == 0 {
            phase = .idle
            target = nil
            targetName = ""
            doneCount = 0
            totalCount = 0
            return
        }
        outcome = result
        phase = .finished
    }
}
