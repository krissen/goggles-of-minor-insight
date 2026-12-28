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
        if lists != before { try? JSONEncoder().encode(lists).write(to: file, options: .atomic) }
        return lists
    }
}

/// The last scan of each item that was on a list when it was scanned.
enum SightingStore {
    private static let lock = NSLock()
    private static let key = "wishlistSeen"

    static func load() -> [String: Sighting] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([String: Sighting].self, from: $0) } ?? [:]
    }

    /// Scans are kept from the capture's queue and files are taken in on the main one.
    static func keep(_ sightings: [String: Sighting]) {
        lock.lock()
        defer { lock.unlock() }
        var all = load()
        for (item, sighting) in sightings { all.take(sighting, of: item) }
        UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: key)
        FrameSink.note("wishlist: scans saved, \(Int(all.count)) items")
    }
}

/// A list is shared as a file of the same format that is imported.
extension Wishlist: @retroactive Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        // Called when the share sheet asks for the file, which it may do more than once, also if nothing is shared.
        DataRepresentation(exportedContentType: .json) { list in
            FrameSink.note("wishlist: file made for sharing")
            return try JSONEncoder().encode(list)
        }
            .suggestedFileName { $0.name.replacingOccurrences(of: "/", with: "-") + ".json" }
    }
}

struct WishlistsPage: View {
    @State private var lists = WishlistStore.load()
    @AppStorage(WishlistStore.markKey) private var mark = WishlistStore.standardMark
    @FocusState private var typingMark: Bool
    @State private var importing = false

    var body: some View {
        ThemedForm {
            Section {
                ForEach(Array(lists.enumerated()), id: \.offset) { _, list in
                    NavigationLink {
                        WishlistPage(list: list)
                    } label: {
                        LabeledContent(list.name, value: "\(list.entries.count)")
                    }
                }
                Button("Import a list") { importing = true }
            } header: {
                Heading("Lists")
            } footer: {
                Text("A list is a file of items wanted for a build. A notice about an item on a list names the list.").footerFont()
            }
            Section {
                LabeledContent("Mark") {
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
    @State private var asksRemoval = false
    @Environment(\.dismiss) private var dismiss
    private static let known = Set(Catalog.bundled.items.map(\.id))
    private let seen = SightingStore.load()

    private static func text(_ sighting: Sighting) -> Text {
        guard let quality = sighting.quality else { return Text("Scanned \(sighting.day)") }
        let last = quality.formatted(.percent)
        guard let best = sighting.best, best > quality else { return Text("Scanned \(sighting.day), \(last)") }
        return Text("Scanned \(sighting.day), \(last), best \(best.formatted(.percent))")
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

    var body: some View {
        ThemedForm {
            Section {
                LabeledContent("Name", value: list.name)
                if let value = list.characterClass { LabeledContent("Class", value: value) }
                if let value = list.purpose { LabeledContent("Purpose", value: value) }
                if let value = list.inspiredBy { LabeledContent("Inspired by", value: value) }
            }
            // Last, under no slot of its own, what the file puts in a slot the app does not know.
            ForEach(Wishlist.slots.map(Optional.some) + [nil], id: \.self) { slot in
                let entries = Wishlist.ranked(list.entries.filter { slot == nil ? !Wishlist.slots.contains($0.slot) : $0.slot == slot })
                if !entries.isEmpty {
                    Section {
                        ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                            VStack(alignment: .leading) {
                                Text(verbatim: (entry.rank.map { "\($0). " } ?? "") + entry.name)
                                if let note = entry.note { Text(verbatim: note).lookFont(.footnote).foregroundStyle(.secondary) }
                                if let sighting = seen[entry.item] { Self.text(sighting).lookFont(.footnote) }
                                if !Self.known.contains(entry.item) {
                                    Text("Not in the catalog").lookFont(.footnote).foregroundStyle(.orange)
                                }
                            }
                        }
                    } header: {
                        Heading(Self.title(slot))
                    }
                }
            }
            Section {
                ShareLink("Share the list", item: list, preview: SharePreview(list.name))
                Button("Remove the list", role: .destructive) { asksRemoval = true }
                    .confirmationDialog("Remove the list?", isPresented: $asksRemoval, titleVisibility: .visible) {
                        Button("Remove", role: .destructive) {
                            WishlistStore.update { $0.removeAll { $0 == list } }
                            FrameSink.note("wishlist removed")
                            dismiss()
                        }
                    } message: {
                        Text("The list is deleted from this phone.")
                    }
            }
        }
        .themedTitle("Wishlist")
    }
}
