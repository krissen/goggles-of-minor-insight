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
        /// Others that do instead, in the same number and quality: their own `count` and `quality` are not read.
        public var or: [Adornment]?

        public init(name: String, item: String? = nil, count: Int? = nil, quality: String? = nil, note: String? = nil, shared: String? = nil, or: [Adornment]? = nil) {
            (self.name, self.item, self.count, self.quality, self.note, self.shared, self.or) = (name, item, count, quality, note, shared, or)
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
        /// What "better" means for this entry, where it differs from the list's: see `Wishlist.statPriority`.
        public var statPriority: [String]?
    }

    public var format: Int
    public var name: String
    public var characterClass, purpose, inspiredBy: String?
    public var entries: [Entry]
    /// The stats the build is after, most wanted first, in the catalog's words: "attack". A stat it wants as
    /// low as possible is marked, "defense:low".
    public var statPriority: [String]?

    /// By the item's id; see Sighting.swift.
    public var scans: [String: Sighting]?
    /// A muted list is compared in the app and sends no notices.
    public var muted: Bool?
    /// Which copies of an item are held on to, where the player has chosen; see `copiesKept`.
    public var keeps: CopiesKept?


    private enum CodingKeys: String, CodingKey { case format, name, characterClass = "class", purpose, inspiredBy, entries, statPriority, scans, muted, keeps }

    /// The slots of the file format, in the order they are shown.
    public static let slots = ["weapon", "off_hand", "head", "torso", "legs", "accessory"]

    /// The list a file holds, or nil when it is not one of this format.
    public static func read(_ data: Data) -> Wishlist? {
        guard let list = try? JSONDecoder().decode(Wishlist.self, from: data), list.format == 1,
              !list.name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return list.shared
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
        for list in others {
            guard let at = firstIndex(where: { $0.same(as: list) }) else { append(list); continue }
            for (item, sighting) in list.scans ?? [:] { self[at].take(sighting, of: item, fromFile: true) }
        }
        return count - before
    }

    /// The lists that notices go by.
    public var heard: [Wishlist] { filter { $0.muted != true } }

    /// The lists an item is on, each with its entries for it.
    public func matches(item: String) -> [(list: Wishlist, entries: [Wishlist.Entry])] {
        compactMap { list in
            let entries = list.entries(for: item)
            return entries.isEmpty ? nil : (list, entries)
        }
    }

    /// What the lists an item is on look for, in plain words, where that is a stat wanted low: without it a
    /// Broken piece called a find is not understood.
    public func wants(item: String) -> [String] {
        matches(item: item).compactMap { match in
            match.list.rule(for: match.entries[0]).lowFirst.map { String(localized: "\(match.list.name.trimmingCharacters(in: .whitespaces)): low \($0).") }
        }
    }

    /// A notice as it is shown, and what did not fit in it.
    public struct Told: Equatable {
        public var notice: Announcer.Notice
        public var listsLeft = 0
        public var linesLeft = 0
    }

    /// The notice with the mark before its title and the lists named first in its text, then what they want and,
    /// with `qualities`, how good each adornment is. A banner showed seven lines of some 34 to 41 characters,
    /// so past `limit` the list names give way first, then whole lines, the least telling first, and last the end
    /// of the one name left.
    public func marked(_ notice: Announcer.Notice, item: String, mark: String, wearing: Adornments.Wearing? = nil,
                       qualities: Bool = false, limit: Int = 220) -> Told {
        let found = matches(item: item)
        let compared = wearing.map { comparison(item: item, wearing: $0) } ?? []
        // In the order they are given up, last first: a want that is met says the least, the pieces tell it too.
        // A name whose every piece is told as below what is wanted needs no line of its own.
        let told = Set(compared.flatMap(\.allBelow))
        let pieces = (qualities ? wearing?.qualityLines ?? [] : []).filter { line in !told.contains { line.hasPrefix("\($0):") } }
        let lines = wants(item: item) + compared.filter { !$0.met }.map(\.text) + pieces + compared.filter(\.met).map(\.text)
        // Every part of the text passes here: one that comes without a stop, as an item's name and level do, gets it.
        func joined(_ parts: [String]) -> String {
            parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                .map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
        }
        guard !found.isEmpty || !lines.isEmpty else { return Told(notice: .init(title: notice.title, detail: joined([notice.detail]))) }
        // The stop after the names is the sentence's own: a list named with one would give two.
        let names = found.map { match in
            match.list.name.trimmingCharacters(in: CharacterSet(charactersIn: ". ")) + (match.entries[0].rank.map { " (#\($0))" } ?? "")
        }
        func head(_ names: String) -> String {
            found.isEmpty ? notice.detail : found.count > 1
                ? String(localized: "Wishlists: \(names). \(notice.detail)") : String(localized: "Wishlist: \(names). \(notice.detail)")
        }
        var first = head(names.joined(separator: ", ")), listsLeft = 0
        if found.count > 1, joined([first] + lines).count > limit {
            listsLeft = found.count - 1
            first = head(listsLeft == 1 ? String(localized: "\(names[0]) and 1 more list")
                : String(localized: "\(names[0]) and \(listsLeft) more lists"))
        }
        func text(_ shown: Int) -> String {
            joined([first] + lines.prefix(shown) + (shown < lines.count ? [String(localized: "\(lines.count - shown) more in the app.")] : []))
        }
        // A first line that does not fit after a long detail is left to the app too: the banner would cut it.
        var shown = lines.count
        while shown > 0, text(shown).count > limit { shown -= 1 }
        // A list's name may be of any length: what is over comes off it, so that the item's own words are not cut.
        let over = text(shown).count - limit
        if over > 0, !found.isEmpty {
            let name = names[0], short = String(name.prefix(Swift.max(name.count - over - 1, 12))) + "…"
            if short.count < name.count { first = first.replacingOccurrences(of: name, with: short) }
        }
        let title = found.isEmpty || mark.isEmpty ? notice.title : "\(mark) \(notice.title)"
        return Told(notice: .init(title: title, detail: text(shown)), listsLeft: listsLeft, linesLeft: lines.count - shown)
    }
}

/// The lines about one item, told apart by what they speak of.
public struct ItemLines: Equatable {
    public enum Kind: Hashable { case lists, onIt }
    public var kind: Kind
    public var lines: [String]
}

extension [Wishlist] {
    /// What the lists ask of an item, then what is on it. A kind without lines is left out.
    public func itemLines(item: String, wearing: Adornments.Wearing?) -> [ItemLines] {
        [ItemLines(kind: .lists, lines: wants(item: item) + (wearing.map { adornmentLines(item: item, wearing: $0) } ?? [])),
         ItemLines(kind: .onIt, lines: wearing?.qualityLines ?? [])].filter { !$0.lines.isEmpty }
    }
}

extension Wishlist {
    /// What makes one adornment or item better than another of its kind for a build.
    public struct Rule: Equatable {
        private static let low = ":low"
        public var priority: [String] = []

        public init(priority: [String] = []) { self.priority = priority }

        /// The first stat of the priority, when the build wants it low: "defense".
        public var lowFirst: String? {
            priority.first.flatMap { $0.hasSuffix(Self.low) ? String($0.dropLast(Self.low.count)) : nil }
        }

        /// The quality word first, then the first stat of the priority that either has, in its direction. A list
        /// whose first stat is wanted low goes by the stats first: the lower piece is usually the one of lower
        /// quality. Alike in both, the one that gives most of a stat.
        public func prefers(_ a: (quality: String?, stats: [String: Int]), over b: (quality: String?, stats: [String: Int])) -> Bool {
            let (first, second) = (Adornments.rank(a.quality), Adornments.rank(b.quality))
            let byQuality: Bool? = first == second ? nil : first > second
            var byStat: Bool?
            for wanted in priority {
                let low = wanted.hasSuffix(Self.low), stat = low ? String(wanted.dropLast(Self.low.count)) : wanted
                guard a.stats[stat] != nil || b.stats[stat] != nil else { continue }
                // A stat a piece does not give is none of it, which is as low as it gets short of a penalty.
                let (mine, theirs) = (a.stats[stat] ?? 0, b.stats[stat] ?? 0)
                if mine != theirs { byStat = low ? mine < theirs : mine > theirs }
                break
            }
            return (lowFirst == nil ? byQuality ?? byStat : byStat ?? byQuality) ?? (a.stats.values.max() ?? 0 > b.stats.values.max() ?? 0)
        }
    }

    /// The entry's own priority wins over the list's.
    public func rule(for entry: Entry) -> Rule { Rule(priority: entry.statPriority ?? statPriority ?? []) }

    /// How much of one wanted adornment is on.
    public struct Met: Equatable {
        public var wanted: Adornment
        public var on: Int
        /// Pieces of a wanted name that are on, under the wanted quality, the lowest first.
        public var below: [Adornments.Piece] = []
        public var count: Int { wanted.count ?? 1 }
    }

    /// Each wanted adornment that is named, against what is on. The one that asks most is given
    /// first, and a piece that is on counts once. A want that is advice, such as "any 2% ward adorns", is left out.
    /// Alternatives count together: any of them, or some of each, makes up the number.
    public static func compare(_ wanted: [Adornment], to wearing: Adornments.Wearing, catalog: Catalog = .bundled) -> [Met] {
        let rank = Adornments.rank
        var left = wearing.worn
        let advice = #/\b(any|best|anything|that|if|or|etc|needed|preferred|otherwise)\b|%/#.ignoresCase()
        let checkable = wanted.enumerated().compactMap { at, want -> (at: Int, want: Adornment, spellings: Set<String>)? in
            let spellings = Set(([want] + (want.or ?? [])).compactMap { one -> String? in
                let listed = catalog.items.first { $0.id == one.item }?.name ?? Adornments.name(one.name)?.name
                if listed == nil, one.name.contains(advice) { return nil }
                return Adornments.spelling(listed ?? one.name)
            })
            return spellings.isEmpty ? nil : (at, want, spellings)
        }
        return checkable.sorted { ($0.want.quality.map(rank) ?? -1) > ($1.want.quality.map(rank) ?? -1) }.map { at, want, spellings in
            var on = 0
            for index in left.indices.sorted(by: { rank(left[$0].quality) > rank(left[$1].quality) }) {
                guard spellings.contains(Adornments.spelling(left[index].name)), want.quality.map({ rank(left[index].quality) >= rank($0) }) ?? true else { continue }
                let taken = min(left[index].count, (want.count ?? 1) - on)
                left[index].count -= taken
                on += taken
            }
            let below = on >= (want.count ?? 1) ? [] : wearing.pieces.filter { piece in
                spellings.contains(Adornments.spelling(piece.name)) && want.quality.map { rank(piece.quality) < rank($0) } ?? false
            }.sorted { ($0.percent?.lowerBound ?? .max, rank($0.quality)) < ($1.percent?.lowerBound ?? .max, rank($1.quality)) }
            return (at, Met(wanted: want, on: on, below: below))
        }.sorted { $0.0 < $1.0 }.map(\.1)
    }
}

extension [Wishlist] {
    /// What the first list that names adornments for the item wants, against what is on, one short line each.
    public func adornmentLines(item: String, wearing: Adornments.Wearing, catalog: Catalog = .bundled) -> [String] {
        comparison(item: item, wearing: wearing, catalog: catalog).map(\.text)
    }

    /// The same, each with whether the want is met.
    private func comparison(item: String, wearing: Adornments.Wearing, catalog: Catalog = .bundled) -> [(text: String, met: Bool, allBelow: [String])] {
        guard let entry = matches(item: item).lazy.flatMap(\.entries).first(where: { $0.adornments != nil }) else { return [] }
        let met = Wishlist.compare(entry.adornments!, to: wearing, catalog: catalog)
        var lines = met.map { met -> (text: String, met: Bool, allBelow: [String]) in
            let under = met.below.map { $0.told() }.joined(separator: ", ")
            func line() -> String {
                let either = (met.wanted.or ?? []).reduce(met.wanted.name) { String(localized: "\($0) or \($1.name)") }
                let name = (met.wanted.quality.map { $0.capitalized + " " } ?? "") + either
                let (on, count) = (met.on, met.count)
                // Wanted for the armor as a whole: one piece cannot tell what is missing.
                if met.wanted.shared != nil { return String(localized: "\(on) of \(count) \(name) on this piece, for the whole armor.") }
                if on >= count { return String(localized: "\(on) of \(count) \(name).") }
                if on == 0, wearing.unread == 1 { return String(localized: "\(name): none seen, 1 adornment not read.") }
                if on == 0, wearing.unread > 1 { return String(localized: "\(name): none seen, \(wearing.unread) adornments not read.") }
                if wearing.unread > 0 { return String(localized: "At least \(on) of \(count) \(name).") }
                return String(localized: "\(on) of \(count) \(name), \(count - on) missing.")
            }
            let whole = met.wanted.shared == nil && met.on >= met.count
            let allBelow = Set(met.below.map(\.name)).filter { name in wearing.pieces.filter { $0.name == name }.allSatisfy(met.below.contains) }
            return (under.isEmpty ? line() : line() + " " + String(localized: "On the item in lower quality: \(under)."), whole, [String](allBelow))
        }
        if !lines.isEmpty, wearing.unread > 0, !met.contains(where: { $0.wanted.shared == nil && $0.on == 0 && $0.count > 0 }) {
            lines.append((wearing.unread == 1 ? String(localized: "1 adornment was not read.") : String(localized: "\(wearing.unread) adornments were not read."), false, []))
        }
        return lines
    }
}
