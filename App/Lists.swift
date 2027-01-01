// Rows that lists of the app share: one that opens and closes, the swipes of a row, and a long list made in parts.

import SwiftUI

/// A row that opens the rows under it, which the caller draws.
struct FoldRow<Label: View>: View {
    /// What a row takes for its chevron, for the rows without one to line up with.
    static var chevronSpace: CGFloat { 22 }

    let isOpen: Bool
    let toggle: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                label
                Image(systemName: isOpen ? "chevron.down" : "chevron.right").lookFont(.footnote).foregroundStyle(.tint).frame(width: 14)
                    .accessibilityHidden(true)
            }
        }
        .bareButton()
        .accessibilityValue(isOpen ? Text("Expanded") : Text("Collapsed"))
    }
}

/// Two texts on one line where both fit on it whole, and else one under the other.
struct SideBySide<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { content }.lineLimit(1)
            VStack(alignment: .leading) { content }
        }
    }
}

/// A long list, made a part at a time as the player scrolls to the end of what is there.
struct PartedRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row
    @State private var shown = 100

    var body: some View {
        let part = items.prefix(shown)
        ForEach(part) { item in
            row(item).onAppear { if item.id == part.last?.id, shown < items.count { shown += 100 } }
        }
    }
}

extension View {
    /// To the right for the row's other action, to the left for Remove, which takes a tap of its own.
    func rowSwipes(_ other: LocalizedStringKey, action: @escaping () -> Void, remove: @escaping () -> Void) -> some View {
        swipeActions(edge: .leading) { Button(other, action: action) }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) { Button("Remove", role: .destructive, action: remove) }
    }
}
