// The items the app has read, the newest first, and a count of them by day and quality word.

import Foundation

public struct ItemLog: Codable, Equatable {
    /// The most items kept; the oldest goes when another comes. The counts are not shortened with the list.
    public static let cap = 5000

    public struct Entry: Codable, Equatable, Identifiable {
        public var id: UUID
        /// The catalog's item, nil for one that is not there.
        public var item: String?
        /// The name without a quality word, as the screen has it, and that word.
        public var base: String
        public var word: String?
        /// What the keyboard was offered.
        public var name: String
        public var read: Date
        public var copy: ScannedCopy

        public init(id: UUID = UUID(), item: String?, base: String, word: String?, name: String, read: Date, copy: ScannedCopy) {
            (self.id, self.item, self.base, self.word, self.name, self.read, self.copy) = (id, item, base, word, name, read, copy)
        }

        /// Nil for a frame that shows no item. `name` is what the keyboard is offered for it.
        public init?(reading: Tracker.Reading, name: String, read: Date, calendar: Calendar = .current) {
            guard !reading.lost, let screen = reading.scan?.screen ?? reading.screen else { return nil }
            let scan = reading.scan
            let quality = scan.flatMap { $0.result.exact && !$0.item.celestial && $0.result.range.lowerBound >= 0 ? $0.result.range : nil }
            self.init(item: scan?.item.id ?? reading.listed?.id, base: screen.name, word: screen.qualityWord,
                      name: name.isEmpty ? screen.displayName : name, read: read,
                      copy: ScannedCopy(day: RankLog.day(of: read, in: calendar.timeZone), level: screen.levelCertain ? screen.level : nil,
                                        stats: screen.stats, quality: quality, wearing: reading.slotsRead ? scan?.wearing : nil))
        }

        public var qualityText: String? {
            copy.quality.map { $0.count == 1 ? "\($0.lowerBound)%" : "\($0.lowerBound)–\($0.upperBound)%" }
        }

        /// The stats as the game names and orders them: "Att 1 375", "Ward 152%".
        public var statLines: [(label: String, value: String)] {
            ["HP", "Mana", "Att", "Mag", "Def", "Res", "Dex", "Ward", "Crit", "Foresight"].compactMap { label in
                let key = ItemScreen.statKeys[label] ?? ""
                return copy.stats?[key].map { (label, $0.formatted() + (key == "ward" || key == "crit" ? "%" : "")) }
            }
        }

        /// The same item by name, quality word, level and statistics: what is on the screen from its first frame.
        func matches(_ other: Entry) -> Bool { base == other.base && word == other.word && copy.matches(other.copy) }

        /// This reading, with what an earlier one of the same item came to and this one did not.
        func filled(from old: Entry) -> Entry {
            var new = self
            new.id = old.id
            new.item = item ?? old.item
            if new.copy.quality == nil, old.copy.quality != nil { (new.copy.quality, new.name) = (old.copy.quality, old.name) }
            new.copy.level = copy.level ?? old.copy.level
            new.copy.wearing = copy.wearing ?? old.copy.wearing
            return new
        }
    }

    public private(set) var entries: [Entry] = []
    /// New items by day ("2027-01-01") and quality word, "" for an item without one.
    public private(set) var counts: [String: [String: Int]] = [:]

    /// What a list is narrowed by: parts of the name, a quality word ("" for none), a wishlist and the last days.
    public struct Filter: Equatable {
        public var words = ""
        public var word: String?
        public var wished = false
        /// 1 is today alone.
        public var days: Int?

        public init() {}
        public var isOn: Bool { self != Filter() }
    }

    /// `wished` holds the items that are on a wishlist.
    public func found(_ filter: Filter, wished: Set<String>, now: Date, calendar: Calendar = .current) -> [Entry] {
        let from = filter.days.flatMap { calendar.date(byAdding: .day, value: 1 - $0, to: calendar.startOfDay(for: now)) }
        let words = filter.words.trimmingCharacters(in: .whitespaces)
        return entries.filter { entry in
            (words.isEmpty || entry.name.localizedStandardContains(words) || entry.base.localizedStandardContains(words))
                && (filter.word == nil || filter.word == entry.word ?? "")
                && (!filter.wished || entry.item.map(wished.contains) == true)
                && (from == nil || entry.read >= from!)
        }
    }

    /// Entries that are the newest first, by the day they were read.
    public static func days(_ entries: [Entry], calendar: Calendar = .current) -> [(day: Date, entries: [Entry])] {
        Dictionary(grouping: entries) { calendar.startOfDay(for: $0.read) }.map { ($0.key, $0.value) }.sorted { $0.0 > $1.0 }
    }

    public init() {}

    public var total: Int { counts.values.reduce(0) { $0 + $1.values.reduce(0, +) } }
    /// The first day counted.
    public var since: String? { counts.keys.min() }
    public var byWord: [String: Int] { counts.values.reduce(into: [:]) { sum, day in sum.merge(day, uniquingKeysWith: +) } }

    /// Takes in a reading and returns its row. `current` is the row of the item that is still on screen, which a later
    /// frame of it fills in; when the player has removed that row, it stays removed.
    @discardableResult
    public mutating func read(_ new: Entry, current: UUID? = nil) -> UUID {
        var row = new
        if let current {
            guard let index = entries.firstIndex(where: { $0.id == current }) else { return current }
            let old = entries[index]
            row = new.filled(from: old)
            var same = row
            same.read = old.read
            if same == old { return current }
            entries.remove(at: index)
            // A value misread on the first frame made a row of its own: it is the earlier one after all.
            if let twin = entries.firstIndex(where: { $0.matches(row) }) {
                let earlier = entries.remove(at: twin)
                row = row.filled(from: earlier)
                count(old, by: -1)
            }
        } else if let index = entries.firstIndex(where: { $0.matches(new) }) {
            row = new.filled(from: entries.remove(at: index))
        } else {
            count(new, by: 1)
        }
        entries.insert(row, at: 0)
        trim()
        return row.id
    }

    public mutating func remove(_ id: UUID) { entries.removeAll { $0.id == id } }

    /// The counts stay: the items have been read.
    public mutating func removeAll() { entries = [] }

    /// Takes in the list of a file and returns how many rows were new. A day's count is the larger of the two, so that
    /// a file taken in twice is not counted twice; what two phones read on the same day is counted too low.
    @discardableResult
    public mutating func merge(_ other: ItemLog) -> Int {
        var new = 0
        // Looked up by name, so that two full lists are not compared row by row.
        var known = Dictionary(grouping: entries.indices, by: { entries[$0].base })
        var ids = Dictionary(entries.indices.map { (entries[$0].id, $0) }, uniquingKeysWith: { first, _ in first })
        for theirs in other.entries {
            if let index = ids[theirs.id] ?? known[theirs.base]?.first(where: { entries[$0].matches(theirs) }) {
                let ours = entries[index]
                var row = theirs.read > ours.read ? theirs.filled(from: ours) : ours.filled(from: theirs)
                row.id = ours.id
                entries[index] = row
            } else {
                known[theirs.base, default: []].append(entries.count)
                ids[theirs.id] = entries.count
                entries.append(theirs)
                new += 1
            }
        }
        entries.sort { $0.read > $1.read }
        trim()
        for (day, words) in other.counts {
            counts[day, default: [:]].merge(words, uniquingKeysWith: max)
        }
        return new
    }

    private mutating func trim() {
        if entries.count > Self.cap { entries.removeLast(entries.count - Self.cap) }
    }

    private mutating func count(_ entry: Entry, by step: Int) {
        let day = entry.copy.day, word = entry.word ?? ""
        let sum = (counts[day]?[word] ?? 0) + step
        counts[day, default: [:]][word] = sum > 0 ? sum : nil
        if counts[day]?.isEmpty == true { counts[day] = nil }
    }
}
