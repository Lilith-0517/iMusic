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
    /// Optional trailing-edge overlay for the iOS list (e.g. an A–Z
    /// index bar), built with the scroll view's proxy so it can jump
    /// the list. Ignored on macOS.
    var indexOverlay: ((ScrollViewProxy) -> AnyView?)? = nil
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
            .overlay(alignment: .trailing) {
                if let indexOverlay { indexOverlay(proxy) }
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
    let onSelect: (String) -> Void

    @State private var scrubbedLetter: String?
    private let rowHeight: CGFloat = 13.5

    var body: some View {
        VStack(spacing: 0) {
            ForEach(letters, id: \.self) { letter in
                Text(letter)
                    .font(.system(size: 10, weight: .semibold))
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
