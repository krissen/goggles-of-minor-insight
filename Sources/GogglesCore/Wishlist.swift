// A player's list of items wanted for a build, as one file, and which lists an item read is on.

import Foundation

public struct Wishlist: Codable, Equatable {
    /// One thing an entry's item should be adorned with, in the game's word for it.
    public struct Adornment: Codable, Equatable {
        public var name: String
        /// The catalog id. Absent when the list says it in other words, such as "any 2% ward adorns".
        public var item: String?
        public var count: Int?
        /// The lowest quality wanted, as the game writes it, in lower case: "superior".
        public var quality: String?
        public var note: String?
        /// "armor" when it is meant for the armor as a whole, and so stands on every armor piece but is to be counted once.
        public var shared: String?

        public init(name: String, item: String? = nil, count: Int? = nil, quality: String? = nil, note: String? = nil, shared: String? = nil) {
            (self.name, self.item, self.count, self.quality, self.note, self.shared) = (name, item, count, quality, note, shared)
        }
    }

    public struct Entry: Codable, Equatable {
        /// Kept as the file has it, so that a slot the app does not know is shown and not refused.
        public var slot: String
        /// The catalog's id. One the catalog lacks is kept and shown by its name.
        public var item: String
        public var name: String
        public var note: String?
        /// 1 is the first choice in the slot.
        public var rank: Int?
        public var adornments: [Adornment]?
    }

    public var format: Int
    public var name: String
    public var characterClass, purpose, inspiredBy: String?
    public var entries: [Entry]

    private enum CodingKeys: String, CodingKey { case format, name, characterClass = "class", purpose, inspiredBy, entries }

    /// The slots of the file format, in the order they are shown.
    public static let slots = ["weapon", "off_hand", "head", "torso", "legs", "accessory"]

    /// The list a file holds, or nil when it is not one of this format.
    public static func read(_ data: Data) -> Wishlist? {
        guard let list = try? JSONDecoder().decode(Wishlist.self, from: data), list.format == 1,
              !list.name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return list
    }

    /// The entries for an item, first choice first; those without a rank come last.
    public func entries(for item: String) -> [Entry] { Self.ranked(entries.filter { $0.item == item }) }

    public static func ranked(_ entries: [Entry]) -> [Entry] {
        entries.enumerated().sorted { ($0.element.rank ?? .max, $0.offset) < ($1.element.rank ?? .max, $1.offset) }.map(\.element)
    }
}

extension [Wishlist] {
    /// A list that is here already, word for word, is not added twice. None is replaced, so nothing is lost.
    /// Returns how many were added.
    @discardableResult public mutating func add(_ others: [Wishlist]) -> Int {
        let before = count
        for list in others where !contains(list) { append(list) }
        return count - before
    }

    /// The lists an item is on, each with its entries for it.
    public func matches(item: String) -> [(list: Wishlist, entries: [Wishlist.Entry])] {
        compactMap { list in
            let entries = list.entries(for: item)
            return entries.isEmpty ? nil : (list, entries)
        }
    }

    /// The notice with the mark before its title and the lists named first in its text, where a banner shows them.
    /// An item on no list leaves the notice as it was, and an empty mark leaves the title.
    public func marked(_ notice: Announcer.Notice, item: String, mark: String) -> Announcer.Notice {
        let found = matches(item: item)
        guard !found.isEmpty else { return notice }
        let names = found.map { match in match.list.name + (match.entries[0].rank.map { " (#\($0))" } ?? "") }.joined(separator: ", ")
        return Announcer.Notice(title: mark.isEmpty ? notice.title : "\(mark) \(notice.title)",
                                detail: String(localized: "Wishlist: \(names). \(notice.detail)"))
    }
}
