// Reads Orna's item screen from the text lines that OCR returns.

import Foundation

public struct ItemScreen: Equatable {
    /// The name as the game shows it in the header, with its quality word: "Ornate Arisen Deathbringer".
    public let displayName: String
    /// The quality word in front of the name, lowercased, or nil for a regular item.
    public let qualityWord: String?
    /// The name without the quality word. Element prefixes such as "Arisen" are still in it.
    public let name: String
    public let level: Int
    /// False when the level line could not be read, contradicts a forge word in the name, or is missing beside one.
    public let levelCertain: Bool
    /// Keys follow the codex: attack, magic, defense, resistance, dexterity, ward, crit, hp, mana, foresight.
    public let stats: [String: Int]
    /// The game's own rating out of 100, shown on an item that the Appraiser's Loupe has been used on.
    public let rating: Double?
    /// The page says the item is randomly generated: it has no base to assess it against.
    public internal(set) var random = false

    /// The item's own stats: those shown less what its adornments add. A stat that the page leaves out, being zero,
    /// is what the adornments add taken from nothing.
    func stats(without sum: [String: Int]) -> [String: Int] { stats.merging(sum.mapValues { -$0 }, uniquingKeysWith: +) }

    static let statKeys = [
        "Att": "attack", "Mag": "magic", "Def": "defense", "Res": "resistance", "Dex": "dexterity",
        "Ward": "ward", "Crit": "crit", "HP": "hp", "Mana": "mana", "Foresight": "foresight",
    ]
    /// The qualities that the word in front of the name allows, as YACO's getQualityCode maps them.
    /// The forge words name the level and not the quality, and what a bare name means above level 10 is
    /// not known, so those two only get the game's cap of 200.
    /// True when `other` is a reading of this item's screen with at most one value missing or different. A level line that was read before and not now is such a value, as is a rating gone or changed; a rating that turns up is news.
    func differsInOneValue(from other: ItemScreen) -> Bool {
        // A level line that went unread leaves the level of a forge word, uncertain, or else level 1.
        let lostLevel = (level != other.level || levelCertain != other.levelCertain)
            && (other.level == 1 || (other.level == level && !other.levelCertain))
        guard name == other.name, qualityWord == other.qualityWord,
              lostLevel || (level == other.level && levelCertain == other.levelCertain),
              rating != nil || other.rating == nil else { return false }
        let stats = Set(stats.keys).union(other.stats.keys).filter { self.stats[$0] != other.stats[$0] }.count
        return stats + (lostLevel ? 1 : 0) + (rating != other.rating ? 1 : 0) <= 1
    }

    /// The highest quality the game gives any item.
    public static let qualityCap = 200

    public var qualityClass: ClosedRange<Int> {
        switch qualityWord {
        case "broken", "poor": return 0...99
        case "superior": return 101...119
        case "famed": return 120...139
        case "legendary": return 140...169
        case "ornate": return 170...Self.qualityCap
        case nil where level <= 10: return 100...100
        default: return 0...Self.qualityCap
        }
    }

    static let qualityWords = [
        "Broken", "Poor", "Superior", "Famed", "Legendary", "Ornate", "Masterforged", "Demonforged", "Godforged",
    ]
    /// What may stand for the space between thousands, on a phone that writes numbers in another form.
    static let separators = ",.'’\u{00A0}\u{202F}"
    /// "Att: 1 654 (+1 641)": a label, then a number with optional thousands separators. OCR reads a lone 0 as "o",
    /// and can put a space after a minus sign: "Mag: - 62".
    /// The game writes them as the phone is set, so a comma, full stop or apostrophe before exactly three digits
    /// is one too. Only in a stat line: the rating has a real decimal.
    /// The parenthesis is the difference to the equipped item and is not matched. "Damage to Ward" and "Def/Res" are bonuses, not stats.
    static let statPattern = try! NSRegularExpression(
        pattern: #"(?<!to |/)\b(Att|Mag|Def|Res|Dex|Ward|Crit|HP|Mana|Foresight):\s*((?:- ?)?\d{1,3}(?:[ \#(separators)]\d{3})*|(?:- ?)?\d+|[oO])(?![\d.])"#)

    /// The value of a number that `statPattern` matched. A lone 0 misread as "o" is zero.
    static func statNumber(_ text: Substring) -> Int { Int(text.filter { $0.isNumber || $0 == "-" }) ?? 0 }

    /// The first thousands separator other than a space in the frame's stat lines: a phone that writes numbers
    /// in another form than the one the app was built on.
    static func separator(in lines: [String]) -> Character? {
        lines.lazy.flatMap { line in
            statPattern.matches(in: line, range: NSRange(line.startIndex..., in: line)).compactMap { match in
                Range(match.range(at: 2), in: line).flatMap { line[$0].first { separators.contains($0) && !$0.isWhitespace } }
            }
        }.first
    }

    /// The rename dialog and the loupe's result dim the item screen behind them, and what is read through them
    /// is not to be trusted. The loupe's result also lists the item's stats in a row of its own.
    public static func isRenaming(_ lines: [String]) -> Bool {
        lines.contains {
            $0.hasPrefix("RENAME ITEM") || $0.hasPrefix("Please enter a new name") || $0.hasPrefix("You have found")
        }
    }

    /// An item's screen scrolled past "Inventory", which gives no item: the header is what anchors the name.
    public static func isHeadless(_ lines: [String]) -> Bool {
        !lines.contains("Inventory") && !isRenaming(lines) && statBlock(lines) != nil && ItemScreen(lines: lines) == nil
    }

    /// An item's screen with its header in view that all the same gives no item, its name read two ways.
    public static func isUnread(_ lines: [String]) -> Bool {
        lines.contains("Inventory") && !isRenaming(lines) && statBlock(lines) != nil && ItemScreen(lines: lines) == nil
    }

    /// The lines without an "ABILITY" read right under "STATS": it is the heading of the box further down, read ahead
    /// of the stat rows, and would end the Stats box before its first row.
    static func inOrder(_ lines: [String]) -> [String] {
        lines.indices.filter { lines[$0] != "ABILITY" || $0 == 0 || !lines[$0 - 1].hasPrefix("STATS") }.map { lines[$0] }
    }

    /// The stats in the STATS box, or nil when the box is not on screen. OCR also reads the header as "STATS-".
    public static func statBlock(_ lines: [String]) -> [String: Int]? {
        let lines = inOrder(lines)
        guard let statsStart = lines.firstIndex(where: { $0.hasPrefix("STATS") }) else { return nil }
        // The stat block ends where the next section starts; the anguished block repeats the labels.
        // OCR also reads that header as "ANGUISIED STATS-".
        let statsEnd = lines[statsStart...].firstIndex { $0.hasPrefix("ANGUIS") || $0.hasPrefix("ADORN") || $0 == "DETAILS" || $0 == "ABILITY" }
            ?? lines.endIndex
        var stats: [String: Int] = [:]
        for line in lines[statsStart..<statsEnd] {
            let range = NSRange(line.startIndex..., in: line)
            for match in Self.statPattern.matches(in: line, range: range) {
                guard let label = Range(match.range(at: 1), in: line), let number = Range(match.range(at: 2), in: line),
                      let key = Self.statKeys[String(line[label])]
                else { continue }
                if stats[key] == nil { stats[key] = statNumber(line[number]) }
            }
        }
        return stats.isEmpty ? nil : stats
    }

    /// True when one is the other with one character changed, added or lost. Short lines are too alike for this to say anything.
    static func oneApart(_ a: String, _ b: String) -> Bool {
        let (long, short) = a.count >= b.count ? (Array(a), Array(b)) : (Array(b), Array(a))
        guard short.count >= 8, long.count - short.count <= 1, long != short else { return false }
        let same = zip(long, short).prefix { $0 == $1 }.count
        return long.dropFirst(same + 1).elementsEqual(short.dropFirst(same + (long.count == short.count ? 1 : 0)))
    }

    /// Whether the catalogue has the name, with its quality word and element words in front or not.
    private static func isListed(_ name: String) -> Bool {
        let words = name.split(separator: " ")
        return words.indices.contains { !Catalog.bundled.matches(name: words[$0...].joined(separator: " ")).isEmpty }
    }

    /// The game's toast over the top of the screen, "Renamed: …" or "Used: …": it hides the name and "Inventory"
    /// above the picture. OCR may run the status bar's numbers into it.
    private static func isToast(_ line: String) -> Bool { line.contains(#/^[^A-Za-z]*[A-Z][a-z]+ed: /#) }

    /// Where the name under the picture stands when a toast hides the header. It must look like an item's name:
    /// on a page scrolled past it, something else stands under the toast.
    private static func nameUnderToast(_ lines: [String], before end: Int) -> Int? {
        guard let toast = lines[..<end].firstIndex(where: isToast),
              let at = lines[(toast + 1)..<end].firstIndex(where: { $0 != "Inventory" && $0.contains(where: \.isLetter) })
        else { return nil }
        return looksLikeName(lines[at]) ? at : nil
    }

    /// The last line of one of the app's own notices lying over the top of the screen, told by the words that were
    /// sent: its title, and after it what is left of the body, line by line.
    private static func endOfNotice(_ lines: [String], before end: Int, notices: [(title: String, body: String)]) -> Int? {
        for at in lines[..<end].indices {
            for notice in notices where lines[at] == notice.title {
                var left = notice.body[...], last = at
                // A time ("nu", "now") may stand between the two.
                for next in (at + 1)..<min(at + 6, end) where !left.isEmpty {
                    guard left.hasPrefix(lines[next]) else { continue }
                    left = left.dropFirst(lines[next].count).drop { $0 == " " }
                    last = next
                }
                if last > at { return last }
            }
        }
        return nil
    }

    private static func looksLikeName(_ name: String) -> Bool {
        let first = name.prefix { $0 != " " }.lowercased()
        // A name half under a banner is read from somewhere inside it, as "mate Asgard Helmet".
        return name.first?.isLowercase == false && !name.hasSuffix(".") && (qualityWords.contains { $0.lowercased() == first } || isListed(name))
    }

    /// What lies over the top of an item screen, in words for the log: one of the app's own notices or the game's toast.
    public static func cover(of lines: [String], notices: [(title: String, body: String)]) -> String? {
        guard let end = lines.firstIndex(where: { $0.hasPrefix("STATS") }) else { return nil }
        if endOfNotice(lines, before: end, notices: notices) != nil { return "the app's own notice" }
        return lines[..<end].contains(where: isToast) ? "the game's toast" : nil
    }

    /// Returns nil unless the lines are a readable item screen. A dimmed screen behind the rename dialog,
    /// a covered header or another app must not replace the last good scan.
    public init?(lines: [String], notices: [(title: String, body: String)] = []) {
        guard !Self.isRenaming(lines),
              let statsStart = lines.firstIndex(where: { $0.hasPrefix("STATS") })
        else { return nil }
        // The name stands above "Inventory" and again under the picture; a toast leaves only the second.
        // The app's own notice hides what a toast does, and what it says of the item before must not be taken for a name.
        let notice = Self.endOfNotice(lines, before: statsStart, notices: notices)
        let inventory = lines.firstIndex(of: "Inventory").flatMap { $0 > 0 && $0 < statsStart && !Self.isToast(lines[$0 - 1]) && $0 > (notice.map { $0 + 1 } ?? 0) ? $0 : nil }
        let covered = inventory != nil ? nil : notice.flatMap { end in lines[(end + 1)..<statsStart].firstIndex(where: Self.looksLikeName) }
            ?? Self.nameUnderToast(lines, before: statsStart)
        guard let header = inventory ?? covered else { return nil }
        // An item with no stats (some accessories) can still be assessed when the game shows its rating.
        let stats = Self.statBlock(lines) ?? [:]
        // The rating shares a row with "Locked" on screen, and OCR may read the two as one line.
        // The decimal point is also read as ",", "•", "-" or a space. The game writes one decimal, 0 or 5, except on
        // "100/100": without it the point or the decimal was lost, and the number is not the rating.
        rating = lines[header..<statsStart].lazy.compactMap { line -> Double? in
            guard let read = line.firstMatch(of: #/Rating: (\d{1,3})(?:[.,•·\- ]+([05])(?!\d)|(?=/100))/#) else { return nil }
            guard let decimal = read.2 else { return read.1 == "100" ? 100 : nil }
            return Double("\(read.1).\(decimal)")
        }.first.flatMap { $0 <= 100 ? $0 : nil }  // the rating is out of 100; more is a misread
        guard !stats.isEmpty || rating != nil else { return nil }
        // Of an item held in more than one, the name under the picture ends in the count: "Bag of Tricks (2)".
        let between = lines[header..<statsStart].map { $0.replacing(#/ \(\d+\)$/#, with: "") }[...]
        random = between.joined(separator: " ").contains("randomly generated")
        // The game repeats the name under the item's picture. A header that is sliding under the status
        // bar reads as "07:00 | Inventory", and the clock is not repeated.
        // A long name takes two lines above "Inventory" and one under the picture.
        var shown = covered.map { between[$0 - header] } ?? lines[header - 1]
        if covered == nil {
            // The two readings of the name may differ in one letter ("Surt's" over "Surtr's"). The one under the picture
            // is taken, unless only the header's is a name in the catalogue.
            if !between.dropFirst().contains(where: { $0.hasSuffix(shown) }),
               let copy = between.dropFirst().first(where: { Self.oneApart($0, shown) }) {
                if !Self.isListed(shown) || Self.isListed(copy) { shown = copy }
            } else {
                if !between.dropFirst().contains(shown), header > 1 {
                    let joined = lines[header - 2] + " " + shown
                    guard between.dropFirst().contains(where: { $0.count == joined.count && $0.hasSuffix(shown) }) else { return nil }
                    shown = joined
                }
                guard between.dropFirst().contains(where: { $0.hasSuffix(lines[header - 1]) }) else { return nil }
            }
        }
        // OCR reads "Demonforged" as "Demontorged": one wrong letter in the first word is still the quality word.
        let first = shown.prefix { $0 != " " }
        let word = Self.qualityWords.first { word in
            word.count == first.count && first.count < shown.count && zip(word, first).filter { $0 != $1 }.count <= 1
        }
        displayName = word.map { $0 + shown.dropFirst($0.count) } ?? shown
        qualityWord = word?.lowercased()
        name = word.map { String(shown.dropFirst($0.count + 1)) } ?? shown
        // "Level 13 Locked" still reads as 13; "Level l3" is a level line that could not be read.
        let levelLine = between.first { $0.hasPrefix("Level") }
        // No level has three digits, and a huge one would overflow the arithmetic.
        let read = levelLine.flatMap { Int($0.dropFirst(5).drop { $0 == " " }.prefix(while: \.isNumber)) }.flatMap { $0 < 100 ? $0 : nil }
        let forged = ["masterforged": 11, "demonforged": 12, "godforged": 13][qualityWord ?? ""]
        level = read ?? forged ?? 1
        // Above 13 only celestial weapons remain, and what word they carry is not known. A forge word without a level line, as on an accessory, does not prove the level: such an item may not be upgradable at all.
        // shortcut: a level 1 item shows no level line either, so a missed line on an upgraded item without a forge word goes unnoticed unless the class or the cap catches it
        levelCertain = levelLine == nil ? forged == nil : read != nil && (forged == nil || level == forged || level > 13)
        self.stats = stats
    }
}
