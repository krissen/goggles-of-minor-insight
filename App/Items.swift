// The items the app has read: the last of them on Items, all of them on a page of their own, and one item.

import GogglesCore
import SwiftUI

extension View {
    /// Keeps `items` as the list is, also when it changes while the page is up.
    func followsItems(_ items: Binding<ItemLog>) -> some View {
        onAppear { items.wrappedValue = FrameSink.readItems.load() }
            .onReceive(NotificationCenter.default.publisher(for: ItemFile.changed).receive(on: DispatchQueue.main)) { _ in
                items.wrappedValue = FrameSink.readItems.load()
            }
    }
}

/// The catalog's items that are on any wishlist.
private func wished() -> Set<String> { Set(WishlistStore.load().flatMap { $0.entries.map(\.item) }) }

@MainActor private func use(_ entry: ItemLog.Entry, _ capture: Capture) {
    capture.choose(entry.name)
    Notices.shared.show(Notice(String(localized: "The keyboard has “\(entry.name)”.")))
}

private func remove(_ entry: ItemLog.Entry) {
    FrameSink.readItems.update { $0.remove(entry.id) }
    FrameSink.note("item list: an item removed")
}

/// A row opens the item; a swipe gives its name to the keyboard or removes it.
private struct ItemRow: View {
    @ObservedObject var capture: Capture
    let entry: ItemLog.Entry
    let wished: Bool
    /// Whether the row says which day, for a list that is not parted by day.
    var dated = false

    var body: some View {
        NavigationLink { ItemPage(capture: capture, id: entry.id) } label: {
            VStack(alignment: .leading) {
                Text(verbatim: entry.name)
                Text(verbatim: detail).lookFont(.footnote).foregroundStyle(.secondary)
            }
        }
        .rowSwipes("Use name", action: { use(entry, capture) }) { remove(entry) }
    }

    private var detail: String {
        [entry.copy.level.map { String(localized: "Level \($0)") },
         wished ? String(localized: "On a wishlist") : nil,
         entry.read.formatted(date: !dated || Calendar.current.isDateInToday(entry.read) ? .omitted : .abbreviated, time: .shortened)]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

/// The ten read last, without the one that the page shows above them.
struct RecentItems: View {
    @ObservedObject var capture: Capture
    let items: ItemLog
    @Binding var showsAll: Bool
    @Environment(\.look) private var look

    var body: some View {
        let lists = wished()
        let skips = items.entries.first?.name == capture.lastItem
        if !items.entries.isEmpty || items.total > 0 {
            Section {
                ForEach(items.entries.dropFirst(skips ? 1 : 0).prefix(10)) { entry in
                    ItemRow(capture: capture, entry: entry, wished: entry.item.map(lists.contains) == true, dated: true)
                }
                Button { showsAll = true } label: { Text("All items").frame(maxWidth: .infinity) }
                    .secondaryButton().controlSize(.large).buttonRow(look)
            } header: {
                Heading("Recent items")
            }
        }
    }
}

/// Every item kept, by day, with a search and filters. Today is open and earlier days are not, until something narrows the list.
struct AllItemsView: View {
    @ObservedObject var capture: Capture
    @State private var items = FrameSink.readItems.load()
    @State private var filter = ItemLog.Filter()
    /// The days that are not as they were: open where closed is usual, and the other way.
    @State private var turned: Set<Date> = []

    private enum Line: Identifiable {
        case day(Date, count: Int, open: Bool), item(ItemLog.Entry)

        var id: String {
            switch self {
            case .day(let day, _, _): "\(day.timeIntervalSince1970)"
            case .item(let entry): entry.id.uuidString
            }
        }
    }

    var body: some View {
        let lists = wished()
        let found = items.found(filter, wished: lists, now: .now)
        let lines = ItemLog.days(found).flatMap { day, entries in
            let open = filter.isOn || Calendar.current.isDateInToday(day) != turned.contains(day)
            return [Line.day(day, count: entries.count, open: open)] + (open ? entries.map(Line.item) : [])
        }
        List {
            if items.total > 0 { count }
            if !items.entries.isEmpty {
                Section {
                    ListSearch(prompt: "Search by name", words: $filter.words)
                    filters
                }
            }
            if found.isEmpty {
                Text(items.entries.isEmpty ? "No item has been read yet. Start a capture or scan a screenshot on Start." : "No item matches.")
                    .foregroundStyle(.secondary)
            }
            PartedRows(items: lines) { line in
                switch line {
                case .day(let day, let count, let open):
                    FoldRow(isOpen: open) { turned.formSymmetricDifference([day]) } label: {
                        VStack(alignment: .leading) {
                            dayTitle(day).bold()
                            Text("\(count) items").lookFont(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .disabled(filter.isOn)
                case .item(let entry): ItemRow(capture: capture, entry: entry, wished: entry.item.map(lists.contains) == true)
                }
            }
        }
        .themedPage()
        .themedTitle("All items")
        .scrollDismissesKeyboard(.immediately)
        .followsItems($items)
        .onAppear { FrameSink.note("item list: all items opened") }
    }

    private var count: some View {
        NavigationLink { ItemCountsPage() } label: {
            VStack(alignment: .leading) {
                Text("\(items.total) items")
                if let since = since(items) { Text("Since \(since)").lookFont(.footnote).foregroundStyle(.secondary) }
            }
        }
    }

    private var filters: some View {
        let present = Set(items.entries.map { $0.word ?? "" })
        // The game's words, the best first, and only those the list has.
        let words = ItemScreen.qualityWords.reversed().filter { present.contains($0.lowercased()) }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                FilterMenu(selection: $filter.word, options: [(String?.none, Text("Any quality"))]
                    + words.map { (String?($0.lowercased()), Text(verbatim: $0)) }
                    + (present.contains("") ? [(String?(""), Text("No quality word"))] : []))
                Button("Wishlist") { filter.wished.toggle() }
                    .filterChip(on: filter.wished)
                    .accessibilityAddTraits(filter.wished ? .isSelected : [])
                FilterMenu(selection: $filter.days, options: [(Int?.none, Text("Any date")), (1, Text("Today")),
                                                              (7, Text("Last 7 days")), (30, Text("Last 30 days"))])
            }
        }
    }
}

/// The first day counted, as a date.
private func since(_ items: ItemLog) -> String? {
    let parts = (items.since ?? "").split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3, let day = Calendar(identifier: .gregorian).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
    return day.formatted(date: .long, time: .omitted)
}

struct ItemCountsPage: View {
    @State private var items = FrameSink.readItems.load()

    var body: some View {
        let byWord = items.byWord
        ThemedForm {
            Section {
                LabeledContent("Total", value: items.total.formatted())
                if let since = since(items) { LabeledContent("First counted", value: since) }
            }
            Section {
                ForEach(ItemScreen.qualityWords.reversed().filter { byWord[$0.lowercased()] != nil }, id: \.self) { word in
                    LabeledContent { Text(byWord[word.lowercased()] ?? 0, format: .number) } label: { Text(verbatim: word) }
                }
                if let none = byWord[""] { LabeledContent("No quality word", value: none.formatted()) }
            } header: {
                Heading("By quality word")
            } footer: {
                Text("Removing an item from the list does not change these numbers.").footerFont()
            }
        }
        .themedTitle("Items read")
        .followsItems($items)
    }
}

/// What is kept of one item, in the words Items has for the latest one. What was not read is not shown.
struct ItemPage: View {
    @ObservedObject var capture: Capture
    let id: UUID
    @State private var items = FrameSink.readItems.load()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.look) private var look

    var body: some View {
        ThemedForm {
            if let entry = items.entries.first(where: { $0.id == id }) { sections(entry) }
        }
        .themedTitle("Item")
        .followsItems($items)
        .onAppear { FrameSink.note("item list: an item opened") }
    }

    @ViewBuilder private func sections(_ entry: ItemLog.Entry) -> some View {
        Section {
            // The name holds the item's, unless the template leaves it out.
            if !entry.name.localizedStandardContains(entry.base) { LabeledContent("Item", value: entry.base) }
            LabeledContent("Name", value: entry.name)
            if let quality = entry.qualityText { LabeledContent("Quality", value: quality) }
            if let word = entry.word { LabeledContent("Quality word", value: word.capitalized) }
            if let level = entry.copy.level { LabeledContent("Level", value: level.formatted()) }
            if let item = entry.item, let list = WishlistStore.load().first(where: { !$0.entries(for: item).isEmpty }) {
                NavigationLink { WishlistPage(list: list, focus: item) } label: { LabeledContent("Wishlist", value: list.name) }
            }
            LabeledContent("Read", value: entry.read.formatted(date: .abbreviated, time: .shortened))
            if !entry.statLines.isEmpty {
                SubHeading("Stats")
                ForEach(entry.statLines, id: \.label) { line in
                    LabeledContent { Text(verbatim: line.value) } label: { Text(verbatim: line.label) }
                }
            }
            if let item = entry.item { ItemLinesRows(item: item, wearing: entry.copy.wearing) }
            // Adornments without a quality have no line above.
            if let wearing = entry.copy.wearing, wearing.qualityLines.isEmpty, !wearing.worn.isEmpty {
                SubHeading("On the item")
                ForEach(Array(wearing.worn.enumerated()), id: \.offset) { Text(verbatim: "\($0.element.count) × \($0.element.name)").lookFont(.footnote) }
            }
        }
        Section {
            Button { use(entry, capture) } label: { Text("Use this name in the keyboard").frame(maxWidth: .infinity) }
                .prominentButton().controlSize(.large).buttonRow(look)
        } footer: {
            Text("The keyboard keeps the name until the next item is read.").footerFont()
        }
        Section {
            DestructiveButton("Remove") {
                remove(entry)
                dismiss()
            }
        }
    }
}
