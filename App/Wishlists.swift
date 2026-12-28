import Combine
import CoreTransferable
import GogglesCore
import SwiftUI

/// The wishlists, kept in a file like the player record.
enum WishlistStore {
    private static let lock = NSLock()
    private static let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("wishlists.json")
    /// The emoji before the title of a notice about an item on a list. Empty for none.
    static let markKey = "wishlistMark"
    static let standardMark = "🥳"

    static func load() -> [Wishlist] {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Wishlist].self, from: $0) } ?? []
    }

    /// A list is imported here and files of all data behind the gear, so a change reads and writes the file in one go.
    @discardableResult
    static func update(_ change: (inout [Wishlist]) -> Void) -> [Wishlist] {
        lock.lock()
        defer { lock.unlock() }
        var lists = load()
        let before = lists
        change(&lists)
        if lists != before {
            try? JSONEncoder().encode(lists).write(to: file, options: .atomic)
            NotificationCenter.default.post(name: changed, object: nil)
        }
        return lists
    }

    /// Posted on whatever thread wrote the file: a capture keeps a scan while a page that shows it is open.
    static let changed = Notification.Name("wishlistsChanged")
}

/// A list is shared as a file of the same format that is imported.
extension Wishlist: @retroactive Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        // Called when the share sheet asks for the file, which it may do more than once, also if nothing is shared.
        DataRepresentation(exportedContentType: .json) { list in
            FrameSink.note("wishlist: file made for sharing")
            return try JSONEncoder().encode(list.shared)
        }
            .suggestedFileName { $0.name.replacingOccurrences(of: "/", with: "-") + ".json" }
    }
}

struct WishlistsPage: View {
    @State private var lists = WishlistStore.load()
    @AppStorage(WishlistStore.markKey) private var mark = WishlistStore.standardMark
    @FocusState private var typingMark: Bool
    @State private var importing = false
    @State private var removing: Wishlist?

    private func mute(_ list: Wishlist) {
        let muted = list.muted == true ? nil : true as Bool?
        lists = WishlistStore.update { lists in
            for at in lists.indices where lists[at].same(as: list) { lists[at].muted = muted }
        }
        FrameSink.note("wishlist \(muted == true ? "muted" : "unmuted")")
    }

    var body: some View {
        ThemedForm {
            Section {
                ForEach(Array(lists.enumerated()), id: \.offset) { _, list in
                    NavigationLink {
                        WishlistPage(list: list)
                    } label: {
                        LabeledContent {
                            Text(verbatim: "\(list.entries.count)")
                        } label: {
                            Text(verbatim: list.name)
                            if list.muted == true { Text("Muted") }
                        }
                    }
                    // Swipe actions are VoiceOver actions of the row as well.
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Remove") { removing = list }.tint(.red)
                    }
                    .swipeActions(edge: .leading) {
                        Button(list.muted == true ? "Unmute" : "Mute") { mute(list) }
                    }
                }
                Button("Import a list") { importing = true }
            } header: {
                Heading("Lists")
            } footer: {
                Text("A list is a file of items wanted for a build. A notice about an item on a list names the list.").footerFont()
            }
            Section {
                LabeledContent("Found-it emoji") {
                    TextField("None", text: $mark)
                        .multilineTextAlignment(.trailing)
                        // One emoji: the one typed last. Cutting to it brings the change round again, which logs it.
                        .focused($typingMark)
                        .onChange(of: mark) {
                            if mark.count > 1 { mark = String(mark.suffix(1)) } else if !typingMark { FrameSink.note("wishlist mark changed") }
                        }
                        .noteEdit("wishlist mark changed", of: mark, editing: typingMark)
                }
            } footer: {
                Text("The emoji that begins the title of such a notice. Leave it empty for none.").footerFont()
            }
        }
        .themedTitle("Wishlists")
        .confirmationDialog("Remove the list?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { list in
            Button("Remove", role: .destructive) {
                lists = WishlistStore.update { $0.removeAll { $0.same(as: list) } }
                FrameSink.note("wishlist removed")
            }
        } message: { _ in
            Text("The list is deleted from this phone.")
        }
        // Also on the way back from a list that was removed.
        .onAppear { lists = WishlistStore.load() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard let url = try? result.get() else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            take(try? Data(contentsOf: url))
        }
    }

    private func take(_ data: Data?) {
        guard let data else {
            FrameSink.note("wishlist import: the file could not be read")
            return Notices.shared.show(Notice(String(localized: "The file could not be read."), failed: true))
        }
        guard let list = Wishlist.read(data) else {
            FrameSink.note("wishlist import: not a wishlist")
            return Notices.shared.show(Notice(String(localized: "This file is not a wishlist."), failed: true))
        }
        var added = false
        lists = WishlistStore.update { added = $0.add([list]) > 0 }
        FrameSink.note("wishlist import, \(list.entries.count) entries: \(added ? "added" : "already there")")
        Notices.shared.show(Notice(added ? String(localized: "\(list.name) was added. Entries: \(list.entries.count).")
            : String(localized: "\(list.name) is already here. Nothing was added.")))
    }
}

/// One list: what it is for and its entries by slot.
struct WishlistPage: View {
    let list: Wishlist
    /// The item the page is opened at.
    var focus: String?
    @State private var asksRemoval = false
    @Environment(\.dismiss) private var dismiss
    private static let known = Set(Catalog.bundled.items.map(\.id))
    @State private var asksClearing = false
    @State private var scans: [String: Sighting] = [:]

    /// As the store has them now: the list the page was opened with may be older than the last scan.
    private func refresh() {
        scans = WishlistStore.load().first { $0.same(as: list) }?.scans ?? [:]
    }

    private static func title(_ slot: String?) -> LocalizedStringKey {
        switch slot {
        case "weapon": "Weapon"
        case "off_hand": "Off-hand"
        case "head": "Head"
        case "torso": "Torso"
        case "legs": "Legs"
        case "accessory": "Accessory"
        default: "Other"
        }
    }

    private static func percent(_ quality: ClosedRange<Int>) -> String {
        quality.count == 1 ? quality.lowerBound.formatted(.percent) : "\(quality.lowerBound)–\(quality.upperBound.formatted(.percent))"
    }

    private static func text(_ sighting: Sighting) -> Text {
        guard let quality = sighting.quality.map(percent) else {
            guard let best = sighting.best.map(percent) else { return Text("Scanned \(sighting.day)") }
            return Text("Scanned \(sighting.day), best \(best)")
        }
        guard let best = sighting.best.map(percent), best != quality else { return Text("Scanned \(sighting.day), \(quality)") }
        return Text("Scanned \(sighting.day), \(quality), best \(best)")
    }

    private func row(_ entry: Wishlist.Entry, _ sighting: Sighting?) -> some View {
        VStack(alignment: .leading) {
            Text(verbatim: (entry.rank.map { "\($0). " } ?? "") + entry.name)
            if let note = entry.note { Text(verbatim: note).lookFont(.footnote).foregroundStyle(.secondary) }
            if let sighting { Self.text(sighting).lookFont(.footnote) }
            if !Self.known.contains(entry.item) {
                Text("Not in the catalog").lookFont(.footnote).foregroundStyle(.orange)
            }
        }
    }

    @ViewBuilder private func section(_ slot: String?, _ scans: [String: Sighting]) -> some View {
        let entries: [Wishlist.Entry] = Wishlist.ranked(list.entries.filter { entry in
            slot == nil ? !Wishlist.slots.contains(entry.slot) : entry.slot == slot
        })
        if !entries.isEmpty {
            Section {
                ForEach(entries.indices, id: \.self) { at in
                    let entry = entries[at], sighting = scans[entry.item]
                    Group {
                        if let sighting, sighting.name != nil {
                            NavigationLink { SightingPage(entry: entry, sighting: sighting) } label: { row(entry, sighting) }
                        } else {
                            row(entry, sighting)
                        }
                    }
                    .id(entry.item)
                }
            } header: {
                Heading(Self.title(slot))
            }
        }
    }

    private var clearButton: some View {
        DestructiveButton("Clear scans") { asksClearing = true }
            .confirmationDialog("Clear the scans?", isPresented: $asksClearing, titleVisibility: .visible) {
                Button("Clear", role: .destructive) { clear() }
            } message: {
                Text("What has been scanned of the items on this list is forgotten.")
            }
    }

    private func clear() {
        WishlistStore.update { lists in
            for at in lists.indices where lists[at].same(as: list) { lists[at].scans = nil }
        }
        FrameSink.note("wishlist: scans of a list cleared")
    }

    var body: some View {
        ScrollViewReader { proxy in
            page.task {
                guard let focus else { return }
                FrameSink.note("wishlist: opened at the latest item")
                // The rows are laid out only after the page has appeared.
                try? await Task.sleep(for: .milliseconds(300))
                withAnimation { proxy.scrollTo(focus, anchor: .center) }
            }
        }
    }

    private var page: some View {
        ThemedForm {
            Section {
                LabeledContent("Name", value: list.name)
                if let value = list.characterClass { LabeledContent("Class", value: value) }
                if let value = list.purpose { LabeledContent("Purpose", value: value) }
                if let value = list.inspiredBy { LabeledContent("Inspired by", value: value) }
            }
            // Last, under no slot of its own, what the file puts in a slot the app does not know.
            ForEach(Wishlist.slots.map(Optional.some) + [nil], id: \.self) { slot in section(slot, scans) }
            Section {
                ShareLink("Share the list", item: list, preview: SharePreview(list.name))
                if !scans.isEmpty { clearButton }
                DestructiveButton("Remove the list") { asksRemoval = true }
                    .confirmationDialog("Remove the list?", isPresented: $asksRemoval, titleVisibility: .visible) {
                        Button("Remove", role: .destructive) {
                            WishlistStore.update { $0.removeAll { $0.same(as: list) } }
                            FrameSink.note("wishlist removed")
                            dismiss()
                        }
                    } message: {
                        Text("The list is deleted from this phone.")
                    }
            }
        }
        .themedTitle("Wishlist")
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: WishlistStore.changed).receive(on: DispatchQueue.main)) { _ in refresh() }
    }
}

/// What the last scan of an item on a list showed, as Inventory shows it of the latest item.
private struct SightingPage: View {
    let entry: Wishlist.Entry
    let sighting: Sighting

    var body: some View {
        ThemedForm {
            Section {
                LabeledContent("Item", value: entry.name)
                if let name = sighting.name { LabeledContent("Name", value: name) }
                ItemLinesRows(item: entry.item, wearing: sighting.wearing)
            } header: {
                Heading("Last scan")
            } footer: {
                Text("Scanned \(sighting.day)").footerFont()
            }
        }
        .themedTitle("Item")
        .onAppear { FrameSink.note("wishlist: last scan of an item opened") }
    }
}

/// What the lists ask of an item and what is on it, as parts of the section they are in.
struct ItemLinesRows: View {
    let item: String
    let wearing: Adornments.Wearing?

    var body: some View {
        ForEach(WishlistStore.load().itemLines(item: item, wearing: wearing), id: \.kind) { group in
            SubHeading(group.kind == .lists ? "On your lists" : "On the item")
            ForEach(Array(group.lines.enumerated()), id: \.offset) { _, line in
                Text(verbatim: line).lookFont(.footnote)
            }
        }
    }
}
