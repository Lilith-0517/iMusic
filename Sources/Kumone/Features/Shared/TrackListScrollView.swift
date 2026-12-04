import SwiftUI
#if os(iOS)
import UIKit
#endif

/// A complete song-list page: one scroll owner, reusable desktop rows and
/// content-sized chrome. Mobile keeps the existing lazy stack and spacing.
struct TrackListScrollView<Header: View, Rows: View, Footer: View>: View {
    let trackIDs: [Int]
    /// Optional accessory rendered between the header and the rows. On
    /// iOS it is a pinned section header: it sits in place below the
    /// header and sticks to the top of the list once scrolled to, with
    /// rows passing underneath it. On macOS it is stacked directly
    /// under the header inside the table's header block.
    var pinnedAccessory: AnyView? = nil
    /// The A–Z index strip's inputs, as plain values: the sort in
    /// effect (nil — or any non-alphabetical sort — hides the
    /// strip) and the tracks on display, in display order, which
    /// the strip indexes and jumps within. The scaffold builds the
    /// bar itself from these, so every page that passes them gets
    /// the identical strip under identical conditions; the pages
    /// used to each hand the scaffold a closure building the bar
    /// from their own sort source, and on the playlist page that
    /// bar never appeared even though the liked page's did — with
    /// the construction in one place, there is nothing left to
    /// diverge. Ignored on macOS.
    var indexSort: LocalPlaylistSort? = nil
    var indexTracks: [Track] = []
    /// Hide the scroll indicators on iOS. Off by default so pages
    /// that want the system scroll bar keep it; the local playlist
    /// and Liked Songs pages opt in.
    var hidesScrollIndicators: Bool = false
    /// Static insets delimiting the index strip's span on iOS:
    /// the strip fills the region that starts the top inset
    /// below the top of the page's frame (the page's header
    /// block + pinned search capsule zone) and whose height is
    /// what remains of the window's height after a fixed chrome
    /// allowance (see the overlay below) and both insets are
    /// removed; the bottom inset nominally covers the resting
    /// bottom chrome — mini player + tab bar zone. Both are
    /// layout constants supplied by the caller; nothing about
    /// the strip's placement or size is measured, captured, or
    /// remembered, so scrolling can neither move nor resize it.
    /// Only used when the index strip renders.
    var indexTopInset: CGFloat = 0
    var indexBottomInset: CGFloat = 0
    var style: TrackRowStyle = .full
    var spacing: CGFloat = 20
    /// The A–Z section at the top of the window, tracked from the
    /// rows' viewport frames while the index strip is showing
    /// (see `trackViewportFramesChanged`). The strip presents it
    /// as a standing indicator: it follows scrolling from anywhere
    /// on the list and persists when scrolling stops.
    @State private var currentIndexLetter: String?
    @ViewBuilder var header: () -> Header
    @ViewBuilder var rows: (TrackListView.Layout) -> Rows
    @ViewBuilder var footer: () -> Footer

    /// The macOS table header: the page header with the accessory
    /// stacked underneath it when one is supplied.
    @ViewBuilder private var macHeader: some View {
        if let pinnedAccessory {
            VStack(alignment: .leading, spacing: spacing) {
                header()
                pinnedAccessory
            }
        } else {
            header()
        }
    }

    var body: some View {
        #if os(macOS)
        TrackTable(
            trackIDs: trackIDs,
            header: AnyView(macHeader.padding(.bottom, spacing)),
            footer: AnyView(footer().padding(.top, spacing)),
            rowHeight: style.desktopRowHeight + 1
        ) { index in
            AnyView(rows(.singleRow(index)))
        }
        .clipped()
        #else
        ScrollViewReader { proxy in
            ScrollView {
                if let pinnedAccessory {
                    LazyVStack(alignment: .leading, spacing: spacing, pinnedViews: .sectionHeaders) {
                        header()
                        Section {
                            if !trackIDs.isEmpty { rows(.stack) }
                            footer()
                        } header: {
                            pinnedAccessory
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: spacing) {
                        header()
                        if !trackIDs.isEmpty { rows(.stack) }
                        footer()
                    }
                }
            }
            // Content pages sit on the system background (pure white in light
            // mode, Apple-Music style), not the grouped gray that shows through
            // an unpainted scroll view.
            .background(Platform.windowBackgroundColor)
            .scrollIndicators(hidesScrollIndicators ? .hidden : .automatic)
            // The viewport coordinate space the rows report their
            // frames in while the index strip is showing (reporting
            // itself is switched by the environment value, and only
            // then), feeding the strip's current-section indicator.
            .coordinateSpace(name: TrackRowViewportSpace.name)
            .environment(\.trackRowViewportReporting, indexSort?.indexKey != nil)
            .onPreferenceChange(TrackRowViewportFramePreferenceKey.self) { frames in
                trackViewportFramesChanged(frames)
            }
            // The index strip's overlay hangs on the scroll view —
            // a non-scrolling container — inside the reader's
            // closure (the proxy lives there). Its placement and
            // size are a pure function of the window's height and
            // the two static insets. The scroll view's own frame
            // is deliberately never consulted: it grows when the
            // tab bar minimizes on scroll, and every earlier
            // attempt that read it — directly, frozen at first
            // layout, or as a smallest observed value — left the
            // strip's pitch, and so its size, different between
            // the resting and scrolled states (same top, longer
            // strip while scrolled). The window's height cannot
            // change while scrolling, so the region is identical
            // in both states. The fixed allowance is the part of
            // the window the scroll view's frame never covers
            // even with the tab bar minimized — the chrome zone
            // above the frame plus the minimized chrome below
            // it — calibrated on device (199 pt on a 874 pt
            // window) so the region equals the taller,
            // minimized-state span the strip takes while
            // scrolled; that span is the one the user asked to
            // keep, permanently. The region height is also
            // handed to the strip itself, so it can tighten its
            // pitch to fit the span.
            .overlay(alignment: .topTrailing) {
                if let indexSort, let stripLetters = AlphabetIndex.strip(for: indexSort) {
                    GeometryReader { geometry in
                        let regionHeight = max(
                            UIScreen.main.bounds.height - 199 - indexTopInset - indexBottomInset, 0)
                        AlphabetIndexBar(
                            letters: stripLetters,
                            presentLetters: AlphabetIndex.presentLetters(in: indexTracks, sort: indexSort),
                            availableHeight: regionHeight,
                            currentLetter: effectiveCurrentIndexLetter
                        ) { letter in
                            guard let target = AlphabetIndex.firstTrack(in: indexTracks, sort: indexSort, letter: letter) else { return }
                            withAnimation(.easeInOut(duration: 0.2)) {
                                proxy.scrollTo(target.id, anchor: .top)
                            }
                        }
                        .padding(.trailing, 2)
                        .frame(width: geometry.size.width, height: regionHeight, alignment: .trailing)
                        .offset(y: indexTopInset)
                    }
                }
            }
        }
        #endif
    }

    /// The section letter the index strip presents as current:
    /// the tracked one once scrolling has reported it; before
    /// that (and for the first layout) the first displayed
    /// track's — the list opens on its first section.
    private var effectiveCurrentIndexLetter: String? {
        if let currentIndexLetter { return currentIndexLetter }
        guard let indexSort, let key = indexSort.indexKey,
              let first = indexTracks.first else { return nil }
        return TransliteratedTextCompare.indexLetter(for: key(first))
    }

    /// Feeds the rows' viewport frames into the current-section
    /// state. The current section is the one the topmost visible
    /// track belongs to: the first track in display order whose
    /// frame still crosses the viewport's top edge (its bottom
    /// edge is below it). Rows only report while the strip is
    /// showing, and the state is only written when the letter
    /// actually changes, so a scroll in flight doesn't churn the
    /// strip — and when scrolling stops, the last letter simply
    /// stays: a standing indicator, not a scroll effect.
    private func trackViewportFramesChanged(_ frames: [Int: CGRect]) {
        guard let indexSort, let key = indexSort.indexKey, !frames.isEmpty else { return }
        for track in indexTracks {
            guard let frame = frames[track.id], frame.maxY > 0 else { continue }
            let letter = TransliteratedTextCompare.indexLetter(for: key(track))
            if letter != currentIndexLetter { currentIndexLetter = letter }
            return
        }
    }
}

/// The A–Z index strip along a sorted list's trailing edge (the iOS
/// Contacts / Apple Music pattern): the full strip is rendered, letters
/// with entries in the accent color and the rest dimmed and inert.
/// Tapping a letter — or scrubbing along the strip — jumps the list.
/// One letter is always emphasized (white and bold on a filled accent
/// disc): the one under the finger while scrubbing, and at all other
/// times the current section's — the section at the top of the list,
/// tracked by the scaffold from the rows' viewport frames as the list
/// scrolls by any means, and left standing when scrolling stops.
///
/// Scrub tracking is deliberately NOT a SwiftUI gesture. The strip
/// lives in an overlay on the page's scroll view, and a SwiftUI
/// `DragGesture` there loses the touch sequence to the scroll view's
/// pan as soon as the finger moves: the touch-down callback still
/// fires (so tap-to-jump kept working), but the gesture is then
/// cancelled, and a cancelled drag delivers no further `onChanged`
/// and no `onEnded` — so during a slide no letter was ever tracked
/// and the emphasis wired to that state never appeared. (The same
/// arbitration failure starved the multi-select sweep's SwiftUI
/// drag; 1.9.18 fixed it the same way, by moving tracking to a
/// UIKit recognizer.) Tracking here runs on a UIKit long-press
/// recognizer installed on a plain view laid over the strip
/// (`IndexScrubTouchView`): touches that start on the strip are
/// hit-tested to that view, which is outside the scroll view's
/// subtree, so its pan recognizer never sees them and the whole
/// sequence — down, slide, up — reaches the tracker.
struct AlphabetIndexBar: View {
    /// Letters in display order (A…Z or Z…A), "#" last.
    let letters: [String]
    /// Letters that have at least one entry.
    let presentLetters: Set<String>
    /// Height of the region the strip is centered in. When the full
    /// strip at the default pitch would overflow that region (small
    /// screens), the letter pitch and font tighten so the whole
    /// strip fits inside it, still centered.
    var availableHeight: CGFloat = .infinity
    /// The current section's letter, tracked by the scaffold from
    /// the list's scroll position; nil when the caller doesn't
    /// track it. The standing half of the emphasis (see
    /// `activeIndex`).
    var currentLetter: String? = nil
    let onSelect: (String) -> Void

    /// Index of the letter currently under the scrubbing finger,
    /// nil when no scrub is in flight. Written only by the scrub
    /// tracker.
    @State private var scrubbedIndex: Int?

    /// The index the emphasis renders on: the scrubbed letter
    /// while a scrub is in flight (the finger is authoritative,
    /// and the jump it drives lands the list on that same
    /// section, so the handover on release is seamless);
    /// otherwise the current section's letter, which follows
    /// scrolling from anywhere on the list and persists at rest.
    private var activeIndex: Int? {
        if let scrubbedIndex { return scrubbedIndex }
        guard let currentLetter else { return nil }
        return letters.firstIndex(of: currentLetter)
    }
    private static let defaultRowHeight: CGFloat = 13.5

    private var rowHeight: CGFloat {
        guard availableHeight.isFinite, !letters.isEmpty else { return Self.defaultRowHeight }
        return min(Self.defaultRowHeight,
                   max(availableHeight / CGFloat(letters.count), 6))
    }

    private var fontSize: CGFloat {
        min(10, rowHeight * 0.75)
    }

    /// Diameter of the active letter's disc: snug around the
    /// glyph at 1.9× its size (19 pt at the default 10 pt font),
    /// in the spirit of the system index highlight. (The disc was
    /// a fixed 24 pt circle, and the emphasis scale effect —
    /// applied outside the background — inflated it further to
    /// ~27.6 pt: several times the ~10 pt glyph, spilling past
    /// the screen's trailing edge.)
    private var discDiameter: CGFloat {
        fontSize * 1.9
    }

    var body: some View {
        letterStack
        #if os(iOS)
            .overlay {
                IndexScrubTouchView(rowHeight: rowHeight) { index in
                    handleScrub(index)
                }
            }
        #else
            .gesture(scrubDragGesture)
        #endif
    }

    private var letterStack: some View {
        VStack(spacing: 0) {
            ForEach(Array(letters.enumerated()), id: \.offset) { index, letter in
                let isActive = activeIndex == index
                Text(letter)
                    .font(.system(size: fontSize, weight: isActive ? .bold : .semibold))
                    .foregroundStyle(isActive ? .white
                                     : presentLetters.contains(letter)
                                     ? Theme.accent : Theme.accent.opacity(0.3))
                    .frame(width: 16, height: rowHeight)
                    // The active letter sits on a filled accent
                    // disc — white on accent, the system index
                    // bar's magnification language — so the current
                    // letter reads at a glance. The disc is sized
                    // to the glyph (`discDiameter`) so the
                    // highlight hugs the letter instead of
                    // dwarfing it, and the scale effect is applied
                    // to the letter BEFORE the background, so it
                    // enlarges the glyph only and the disc keeps
                    // its framed size. Neither takes part in
                    // layout, so the rows keep their pitch, the
                    // strip's geometry is untouched, and the
                    // tracked letter cannot shift under the
                    // finger. There is deliberately no animation
                    // on the emphasis: it applies on the first
                    // frame after the tracker reports the letter,
                    // with no interpolation to starve mid-scrub
                    // (the 1.9.19 emphasis animated its scale over
                    // 0.12 s, restarting on every letter change).
                    .scaleEffect(isActive ? 1.15 : 1)
                    .background {
                        if isActive {
                            Circle()
                                .fill(Theme.accent)
                                .frame(width: discDiameter, height: discDiameter)
                        }
                    }
                    .zIndex(isActive ? 1 : 0)
            }
        }
    }

    /// Feeds one scrub-tracker report into the bar: the index of
    /// the letter under the finger while a scrub is in flight
    /// (clamped to the strip — a finger sliding past either end
    /// keeps the nearest end letter), or nil when the touch ends.
    /// A new letter becomes the emphasized one and is selected
    /// (jump + haptic); a report for the letter already emphasized
    /// is a no-op.
    private func handleScrub(_ index: Int?) {
        guard let index, !letters.isEmpty else {
            scrubbedIndex = nil
            return
        }
        let clamped = min(max(index, 0), letters.count - 1)
        guard clamped != scrubbedIndex else { return }
        scrubbedIndex = clamped
        select(letters[clamped])
    }

    private func select(_ letter: String) {
        guard presentLetters.contains(letter) else { return }
        #if os(iOS)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
        onSelect(letter)
    }

    #if !os(iOS)
    /// Fallback scrub tracking for non-iOS builds (the bar is
    /// iOS-only in the app today; this keeps the type complete on
    /// macOS, where no scroll-view pan competes with a SwiftUI
    /// drag for the touch sequence).
    private var scrubDragGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                handleScrub(Int(value.location.y / rowHeight))
            }
            .onEnded { _ in handleScrub(nil) }
    }
    #endif
}

#if os(iOS)
/// The index strip's scrub tracker: a transparent UIKit view laid
/// over the letter stack, carrying ONE
/// `UILongPressGestureRecognizer` with a zero minimum duration.
/// The recognizer begins on touch-down and keeps reporting the
/// finger's position as it slides, which is the full scrub
/// sequence; because the view owns the touches that start on the
/// strip (they hit-test to it, outside the scroll view's
/// subtree), the scroll view's pan recognizer can never take the
/// sequence over — the failure that starved the previous SwiftUI
/// `DragGesture` implementation. Reports go to the bar's
/// `onScrub`: the letter index under the finger (its y divided
/// by the row pitch), or nil when the touch ends, is cancelled,
/// or fails. `updateUIView` re-points the coordinator at the
/// latest closure and pitch on every render, so a scrub in
/// flight always acts on current values.
private struct IndexScrubTouchView: UIViewRepresentable {
    let rowHeight: CGFloat
    let onScrub: (Int?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        context.coordinator.takeValues(from: self)
        context.coordinator.attach(to: view)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.takeValues(from: self)
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class Coordinator: NSObject {
        private var rowHeight: CGFloat = 1
        private var onScrub: ((Int?) -> Void)?
        private var recognizer: UILongPressGestureRecognizer?

        func takeValues(from view: IndexScrubTouchView) {
            rowHeight = view.rowHeight
            onScrub = view.onScrub
        }

        func attach(to view: UIView) {
            let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(handlePress(_:)))
            recognizer.minimumPressDuration = 0
            recognizer.allowableMovement = .greatestFiniteMagnitude
            view.addGestureRecognizer(recognizer)
            self.recognizer = recognizer
        }

        func detach() {
            if let recognizer, let view = recognizer.view {
                view.removeGestureRecognizer(recognizer)
            }
            recognizer = nil
        }

        @objc private func handlePress(_ recognizer: UILongPressGestureRecognizer) {
            switch recognizer.state {
            case .began, .changed:
                guard let view = recognizer.view else { return }
                let y = recognizer.location(in: view).y
                onScrub?(Int(y / rowHeight))
            case .ended, .cancelled, .failed:
                onScrub?(nil)
            default:
                break
            }
        }
    }
}
#endif
