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
    /// Insets delimiting the *track-rows viewport* the index overlay
    /// is centered in on iOS: the strip's middle aligns with the area
    /// the song rows actually occupy — from just below the page's
    /// header block + pinned search capsule down to just above the
    /// mini player — not with the raw scroll frame. The top inset is
    /// that header + capsule height. The bottom inset only applies
    /// before iOS 26, where the floating chrome overlays the scroll
    /// frame; on iOS 26 the tab view's bottom accessory already ends
    /// the frame above the mini player (see
    /// `effectiveIndexBottomInset`). Only used when the index
    /// strip renders.
    var indexTopInset: CGFloat = 0
    var indexBottomInset: CGFloat = 0
    var style: TrackRowStyle = .full
    var spacing: CGFloat = 20
    /// Frozen height of the page's *resting* frame, which the
    /// index overlay is laid out against (with the width it
    /// belongs to). The strip's region must not follow the scroll
    /// view's live frame: on iOS 26 the tab bar minimizes when
    /// scrolling starts and the bottom accessory's safe area
    /// shifts with it, so a region derived from the live frame
    /// re-centers the strip a few points lower the moment a scroll
    /// begins. The frozen frame keeps the strip exactly where it
    /// sits at rest — header fully expanded, bottom chrome in its
    /// resting layout — at any scroll offset.
    ///
    /// The resting frame is the *smallest* height the page takes
    /// at a given width: every scroll-driven change only ever
    /// enlarges the frame (a minimized tab bar and a shifted
    /// accessory both hand height back to the scroll view), so
    /// the freeze adopts any smaller height observed at the same
    /// width and ignores larger ones. Taking the first layout's
    /// height verbatim was wrong: the first frames can already be
    /// the grown, scrolled geometry (the push transition lays the
    /// page out before the tab bar settles into its resting
    /// layout), which froze the strip at the scrolled position —
    /// visibly too low at rest. The freeze is re-captured from
    /// scratch only when the width changes (rotation,
    /// multitasking resize), never by scrolling.
    @State private var indexFrameHeight: CGFloat = 0
    @State private var indexFrameWidth: CGFloat = 0
    @ViewBuilder var header: () -> Header
    @ViewBuilder var rows: (TrackListView.Layout) -> Rows
    @ViewBuilder var footer: () -> Footer

    /// The index region's bottom inset in effect. On iOS 26 the tab
    /// view's bottom accessory (the mini player) and the tab bar
    /// already consume the safe area below the scroll frame, so the
    /// rows viewport runs to the frame's bottom edge, less the
    /// breathing margin — counting the chrome a second time here is
    /// what used to push the strip too high. Before iOS 26 the
    /// floating chrome overlays the frame, so the caller's inset
    /// (the chrome clearance) applies as-is.
    private var effectiveIndexBottomInset: CGFloat {
        #if os(iOS)
        if #available(iOS 26.0, *) {
            return Theme.Layout.scrollBreathingMargin
        }
        #endif
        return indexBottomInset
    }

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
            // The index strip's overlay hangs on the scroll view,
            // inside the reader's closure (the proxy lives there),
            // and it is laid out against the resting frame height
            // frozen in `indexFrameHeight`, so nothing about scrolling —
            // the tab bar minimizing, the accessory's safe area moving,
            // the header collapsing — can shift it.
            .overlay(alignment: .trailing) {
                if let indexSort, let stripLetters = AlphabetIndex.strip(for: indexSort) {
                    GeometryReader { geometry in
                        // The track-rows viewport: from just below
                        // the header + pinned search capsule to just
                        // above the mini player. Fixed spacers hold
                        // those two zones and the flexible pair
                        // centers the strip between them; the strip
                        // itself is told the region's height so it
                        // can tighten to fit. The spacers don't
                        // hit-test, so row touches along the trailing
                        // edge still land on the rows except on the
                        // strip itself. The horizontal claim needs
                        // its own spacer: a stack is only as wide as
                        // its widest child, so the vertical stack on
                        // its own is strip-width, and the full-width
                        // frame wrapper centered that narrow stack
                        // mid-screen no matter what alignment the
                        // stack itself used — the leading spacer is
                        // what actually pushes the strip out to the
                        // trailing edge.
                        let frameHeight = (indexFrameHeight > 0 && indexFrameWidth == geometry.size.width)
                            ? indexFrameHeight
                            : geometry.size.height
                        let regionHeight = max(
                            frameHeight - indexTopInset - effectiveIndexBottomInset, 0)
                        ZStack {
                            HStack(spacing: 0) {
                                Spacer(minLength: 0)
                                VStack(spacing: 0) {
                                    Spacer()
                                        .frame(height: indexTopInset)
                                    Spacer(minLength: 0)
                                    AlphabetIndexBar(
                                        letters: stripLetters,
                                        presentLetters: AlphabetIndex.presentLetters(in: indexTracks, sort: indexSort),
                                        availableHeight: regionHeight
                                    ) { letter in
                                        guard let target = AlphabetIndex.firstTrack(in: indexTracks, sort: indexSort, letter: letter) else { return }
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            proxy.scrollTo(target.id, anchor: .top)
                                        }
                                    }
                                    .padding(.trailing, 2)
                                    Spacer(minLength: 0)
                                    Spacer()
                                        .frame(height: effectiveIndexBottomInset)
                                }
                            }
                            .frame(width: geometry.size.width, height: frameHeight)
                            // Capture the resting frame: once on
                            // first layout, then re-captured from
                            // scratch only when the width changes
                            // (rotation, resize). A height change at
                            // the same width is settled by the
                            // minimum rule (see `indexFrameHeight`):
                            // a smaller height is the layout relaxing
                            // into its rest state — the frames right
                            // after the push transition can start
                            // from the grown, scrolled geometry — so
                            // the freeze adopts it, while a larger
                            // height is exactly the scroll-driven
                            // chrome movement the freeze exists to
                            // ignore.
                            Color.clear
                                .onAppear {
                                    indexFrameHeight = geometry.size.height
                                    indexFrameWidth = geometry.size.width
                                }
                                .onChange(of: geometry.size.width) { _ in
                                    indexFrameHeight = geometry.size.height
                                    indexFrameWidth = geometry.size.width
                                }
                                .onChange(of: geometry.size.height) { _ in
                                    if geometry.size.width == indexFrameWidth, geometry.size.height < indexFrameHeight {
                                        indexFrameHeight = geometry.size.height
                                    }
                                }
                        }
                    }
                }
            }
        }
        #endif
    }
}

/// The A–Z index strip along a sorted list's trailing edge (the iOS
/// Contacts / Apple Music pattern): the full strip is rendered, letters
/// with entries in the accent color and the rest dimmed and inert.
/// Tapping a letter — or scrubbing along the strip — jumps the list.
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
    let onSelect: (String) -> Void

    @State private var scrubbedLetter: String?
    private static let defaultRowHeight: CGFloat = 13.5

    private var rowHeight: CGFloat {
        guard availableHeight.isFinite, !letters.isEmpty else { return Self.defaultRowHeight }
        return min(Self.defaultRowHeight,
                   max(availableHeight / CGFloat(letters.count), 6))
    }

    private var fontSize: CGFloat {
        min(10, rowHeight * 0.75)
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(letters, id: \.self) { letter in
                Text(letter)
                    .font(.system(size: fontSize, weight: .semibold))
                    .foregroundStyle(presentLetters.contains(letter)
                                     ? Theme.accent : Theme.accent.opacity(0.3))
                    .frame(width: 16, height: rowHeight)
                    .contentShape(Rectangle())
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard let letter = letter(at: value.location.y),
                          letter != scrubbedLetter else { return }
                    scrubbedLetter = letter
                    select(letter)
                }
                .onEnded { _ in scrubbedLetter = nil }
        )
    }

    private func letter(at y: CGFloat) -> String? {
        let index = Int(y / rowHeight)
        guard letters.indices.contains(index) else { return nil }
        return letters[index]
    }

    private func select(_ letter: String) {
        guard presentLetters.contains(letter) else { return }
        #if os(iOS)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
        onSelect(letter)
    }
}
