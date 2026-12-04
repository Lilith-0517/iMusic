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
                            availableHeight: regionHeight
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
}

/// The A–Z index strip along a sorted list's trailing edge (the iOS
/// Contacts / Apple Music pattern): the full strip is rendered, letters
/// with entries in the accent color and the rest dimmed and inert.
/// Tapping a letter — or scrubbing along the strip — jumps the list;
/// while scrubbing, the letter under the finger is emphasized (bolder
/// and scaled up) until the touch ends.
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
                    .font(.system(size: fontSize,
                                  weight: scrubbedLetter == letter ? .bold : .semibold))
                    .foregroundStyle(presentLetters.contains(letter)
                                     ? Theme.accent : Theme.accent.opacity(0.3))
                    .frame(width: 16, height: rowHeight)
                    .contentShape(Rectangle())
                    // While scrubbing, the letter under the finger
                    // stands out — bolder and scaled up, Apple's
                    // index-scrubbing language — so the current
                    // letter reads at a glance. A scale effect is
                    // used precisely because it takes no part in
                    // layout: the rows keep their pitch, so the
                    // tracked letter cannot shift under the finger.
                    .scaleEffect(scrubbedLetter == letter ? 1.55 : 1)
                    .zIndex(scrubbedLetter == letter ? 1 : 0)
            }
        }
        .animation(.easeOut(duration: 0.12), value: scrubbedLetter)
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
