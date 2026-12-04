import SwiftUI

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
        #endif
    }
}
