import Foundation

/// One look at the game's Player Record screen: every line that has a label at the left and a value at the
/// right, whatever the label is. The game adds statistics now and then, and none of them needs to be known here.
public struct PlayerScreen: Equatable {
    public static let headers: Set<String> = ["PLAYER", "RANKINGS", "EQUIPMENT", "EVENTS", "GUILDS", "ANGUISH", "STATISTICS"]
    /// The lines the game has had under these headings, as they stand in recordings of the whole record. The player's own
    /// details and the ranks are not here: "Level", "Class" and "Kingdom" are short, and words of other pages are near them.
    static let lines = [
        "GUILDS": ["Traveler's Guild", "Angler's Guild", "Circle of Anguish", "Titanfelled Guild", "Blades of Finesse", "Spelunking Guild",
                   "Seer's Guild", "Conqueror's Guild", "Monumental Guild", "King's Guard"],
        "ANGUISH": ["Path of Despair", "Path of Melancholy", "Path of Agony", "Path of Torment"],
        "STATISTICS": ["Monsters slain", "Bosses slain", "Players defeated", "Quests completed", "Areas explored", "Areas taken", "Dungeons cleared",
                       "Monuments cleared", "Towers cleared", "Coliseum wins", "Items upgraded", "Fish caught", "Distance travelled", "Reputation",
                       "Endless record", "Entries completed"],
    ]
    public var stats: [String: String] = [:]
    /// The heading each label stood under, for the labels that had one in view.
    public var under: [String: String] = [:]
    /// The section headings in view. Without one the lines could be from any screen.
    public var sections: Set<String> = []
    public var headed: Bool { !sections.isEmpty }
    /// The labels of the rows left out because no number could be read at their right.
    public var unread: [String] = []
    /// The labels of the rows at the list's upper and lower edge, where a row can be half hidden and read as another: in a
    /// film of the record half of the labels below 0.95 of the screen were misread, and hardly any between the two.
    public var atEdge: Set<String> = []
    /// Where the lowest line at the left edge stands, where the labels are.
    public var lowest: Double?
    /// How many phone screens the picture is tall, see `War.screens`. Places are measured in those.
    private var screens = 1.0
    /// The list ends on this screen: its last line is read, wherever it stands, or nothing follows the lowest one. In three
    /// scrolls through the record the lowest line stood at 0.87 or lower while there was more below it. The last one can
    /// come to rest as low as that, at 0.935 in one of them, so its name counts too.
    public var reachesEnd: Bool { stats["Entries completed"] != nil || lowest.map { $0 < screens - 0.14 } ?? false }

    /// `rows` is each text with its place on the screen: its left and right edge and its height, all 0 to 1,
    /// with y counted from the top.
    public init(rows: [(left: Double, right: Double, y: Double, text: String)], screens: Double = 1) {
        self.screens = screens
        let rows = screens == 1 ? rows : rows.map { (left: $0.left, right: $0.right, y: $0.y * screens, text: $0.text) }
        // In capitals only: the app's own page has a "Rankings" too, and must not be read as the game.
        let tops = rows.filter { Self.headers.contains($0.text) }.sorted { $0.y < $1.y }
        sections = Set(tops.map(\.text))
        lowest = rows.filter { $0.left < 0.15 && $0.right < 0.6 }.map(\.y).max()
        // The player's own details are words; everywhere else a value has a digit in it.
        let player = tops.firstIndex { $0.text == "PLAYER" }
            .map { tops[$0].y...(tops.dropFirst($0 + 1).first?.y ?? screens) }
        // A value stands on its label's line, at the right edge: it is paired by height, not by order.
        for value in rows where value.right > 0.85 && value.left > 0.5 && value.y > (tops.first?.y ?? 0) {
            // The question mark in a ring after a value is read as a character of its own: "84 3", "2 ?".
            var words = value.text.split(separator: " ")
            if words.count > 1, words.last!.count < 3, words[words.count - 2].last?.isNumber == true { words.removeLast() }
            let text = words.joined(separator: " ")
            // A label starts at the left edge. What the close button cuts a heading into does not, and an icon
            // read as letters is shorter than the label beside it.
            let label = rows.filter { $0.left < 0.15 && $0.right < 0.6 && abs($0.y - value.y) < 0.012 }
                .map { String($0.text.drop { !$0.isLetter }) }.max { $0.count < $1.count }
            // While the record slides in or out, the screen behind it shows through. Its labels are in capitals
            // (ATTACK, DEFENSE), which no label of the record is.
            // An item's STATS box has two columns too, "Def: 1 001" beside "Dex: 40": no line of the record reads so.
            if let label, label.count > 2, label != label.uppercased(),
               ItemScreen.statPattern.firstMatch(in: label, range: NSRange(label.startIndex..., in: label)) == nil {
                // A row half hidden at the edge of the list is read as nonsense, "Rank 1.I.".
                guard RankLog.number(text) != nil || player?.contains(value.y) == true else {
                    unread.append(label)
                    continue
                }
                stats[label] = text
                if !(0.085...(screens - 0.05)).contains(value.y) { atEdge.insert(label) }
                under[label] = tops.last { $0.y < value.y }?.text
            }
        }
    }

    /// Gives misread labels their listed names, and returns what was corrected. A label is compared with the names under its
    /// heading, or with all of them when no heading is in view. One whose right name is on the screen as well is left, since they are two rows.
    @discardableResult
    public mutating func correct(events: [String]) -> [(read: String, name: String)] {
        var corrected: [(read: String, name: String)] = []
        for label in stats.keys.sorted() {
            guard let name = Self.listed(label, in: Self.names(under: under[label], events: events)), name != label, stats[name] == nil else { continue }
            (stats[name], under[name]) = (stats.removeValue(forKey: label), under.removeValue(forKey: label))
            if atEdge.remove(label) != nil { atEdge.insert(name) }
            corrected.append((label, name))
        }
        // A label whose value could not be read is compared with the saved ones too, by `unread`.
        unread = unread.map { Self.listed($0, in: Self.names(under: nil, events: events)) ?? $0 }
        return corrected
    }

    static func names(under heading: String?, events: [String]) -> [String] {
        guard let heading else { return events + lines.values.joined() }
        return heading == "EVENTS" ? events : lines[heading] ?? []
    }

    /// The listed name that a label stands for: the only nearest one, at most two letters and a fourth of the name away.
    /// No two listed names are less than four letters apart. Further than two from its name stood mostly what was half
    /// hidden, and its value is wrong too: "Bosses sram" with 70 303 for 98 363. Nil for a label with more after the name
    /// or with other digits, "Riftfall II": a line of its own.
    static func listed(_ label: String, in names: [String]) -> String? {
        if names.contains(label) { return label }
        let read = War.letters(label)
        func digits(_ text: String) -> String { text.filter(\.isNumber) }
        let near = names.compactMap { listed in
            let name = War.letters(listed), apart = RaidReader.distance(read, name)
            return apart <= min(2, min(read.count, name.count) / 4) && digits(read) == digits(name) && (apart == 0 || !read.hasPrefix(name))
                ? (apart: apart, name: listed) : nil
        }.sorted { $0.apart < $1.apart }
        guard let best = near.first, near.count == 1 || near[1].apart > best.apart else { return nil }
        return best.name
    }
}

/// The player's record over time, one measurement a day.
public struct RankLog: Equatable, Codable {
    public static let global = "Global Rank", regional = "Regional rank", competitive = "Competitive rank"

    public struct Measurement: Equatable, Codable {
        /// The day, as "2026-12-27".
        public var day: String
        /// Label and value as the game writes them, "Global Rank" and "#2 516".
        public var stats: [String: String]
        /// Where the phone was, when the player has let the app know.
        public var latitude, longitude: Double?
        /// How many times each spelling of a label was read that day. The text reader misspells now and then,
        /// and the spelling read most often is the one kept.
        var seen: [String: Int]?
        /// Whether the last section, STATISTICS, has been seen that day, and when the day was last read. Nil in days
        /// saved before these were kept, and in those of a list of ranks; `read` also for a screenshot of another day.
        public internal(set) var complete: Bool?
        public internal(set) var read: Date?
        public init(day: String, stats: [String: String], latitude: Double? = nil, longitude: Double? = nil) {
            (self.day, self.stats, self.latitude, self.longitude) = (day, stats, latitude, longitude)
        }
        /// The square of the map that the place is in, as "50–60°N 10–20°E"; nil without a place. A community guide
        /// from 2020 says that the regional board takes players by squares of ten degrees. That the squares
        /// start at whole tens is assumed here, and the game has not confirmed either.
        public var region: String? {
            guard let latitude, let longitude else { return nil }
            func band(_ degrees: Double, _ plus: String, _ minus: String) -> String {
                let low = Int((abs(degrees) / 10).rounded(.down)) * 10
                return "\(low)–\(low + 10)°\(degrees < 0 ? minus : plus)"
            }
            return band(latitude, "N", "S") + " " + band(longitude, "E", "W")
        }

        /// The value as a number, when it is one: "#2 516" is 2516, "Rank 65" is 65 and "2 464 687m" is 2464687.
        /// A length of time, such as "85d", and a date are not numbers. The game writes thousands in groups of three, so in "84 3" the
        /// last part is not of the number: it is the question mark beside it, read as a digit.
        public func number(_ label: String) -> Int? {
            // Only here: where two readings are compared, "84d" and "85d" still differ.
            stats[label].flatMap { $0.range(of: #"\d\s?[dh](?!\p{L})"#, options: .regularExpression) == nil ? RankLog.number($0) : nil }
        }
    }

    static func number(_ text: String) -> Int? {
        // A comma, full stop and the like before exactly three digits stands between thousands as a space does.
        let spaced = text.replacingOccurrences(of: #"(?<=\d)[\#(ItemScreen.separators)](?=\d{3}(?!\d))"#, with: " ", options: .regularExpression)
        let groups = spaced.drop { !$0.isNumber }.split(separator: " ")
        guard let first = groups.first else { return nil }
        var digits = String(first)
        for group in groups.dropFirst() {
            guard group.prefix(3).allSatisfy(\.isNumber), group.count >= 3, group.dropFirst(3).allSatisfy(\.isLetter) else { break }
            digits += group.prefix(3)
        }
        if groups.count == 1 { digits = String(digits.prefix { $0.isNumber }) + digits.drop { $0.isNumber }.filter { !$0.isLetter } }
        return digits.count < 12 && digits.allSatisfy(\.isNumber) ? Int(digits) : nil
    }

    /// The game's heading for each label that has been read under one, so that the values can be shown in the game's order.
    public private(set) var sections: [String: String]?

    public private(set) var measurements: [Measurement] = []
    /// When the record was last read to its last line. Nil in files saved before this was kept.
    public var whole: Date?
    public init() {}

    /// How long ago the record was read to its last line, when that is less than the quiet time and on the same day:
    /// a new day begins with nothing read.
    public func quietSince(at now: Date, quiet: TimeInterval = QuietTime.current()) -> Int? {
        whole.map { Self.day(of: $0) } == Self.day(of: now) ? QuietTime.since(whole, at: now, quiet: quiet) : nil
    }

    /// The labels the log keeps a number for whose row on this screen has none that can be read. Only those:
    /// a label the log knows is the game's, so it can be written to the diagnostics log.
    public func unread(_ screen: PlayerScreen) -> [String] {
        let known = Set([Self.global, Self.regional, Self.competitive] + measurements.flatMap { day in day.stats.keys.filter { day.number($0) != nil } })
        return screen.unread.filter(known.contains).sorted()
    }

    /// Takes what one screen showed. The boards change once a day, so the day has one measurement, which grows
    /// as the player scrolls. A screen without a heading counts only when it continues what the day already has,
    /// with two values the same: the end of a long list has no heading above it, and neither has any other screen.
    /// Returns whether anything was added or changed, the moment of the reading aside.
    @discardableResult
    public mutating func take(_ screen: PlayerScreen, day: String, at moment: Date? = nil, latitude: Double? = nil, longitude: Double? = nil) -> Bool {
        let at = measurements.firstIndex { $0.day == day }
        var today = at.map { measurements[$0] } ?? Measurement(day: day, stats: [:], latitude: latitude, longitude: longitude)
        let before = today.stats, headed = sections, whole = today.complete
        // A day first read without a place, as from a screenshot, takes the place of a later reading.
        let placed = today.latitude == nil && latitude != nil && longitude != nil
        if placed { (today.latitude, today.longitude) = (latitude, longitude) }
        // A statistic stays one series over time: a label is first looked for among those of earlier days.
        let earlier = Set(measurements.filter { $0.day != day }.flatMap(\.stats.keys))
        let read = screen.stats.compactMap { label, value -> (known: String, label: String, value: String)? in
            let known = before[label] != nil || earlier.contains(label) ? label
                : (earlier.sorted() + before.keys.sorted()).first { Self.near($0, label, sameValue: before[$0] == value) }
            // A row at the edge may be half hidden: it renews a line that is known and adds none. Scrolled on, it is read whole.
            if known == nil, screen.atEdge.contains(label) { return nil }
            return (known: known ?? label, label: label, value: value)
        }
        guard !read.isEmpty, screen.headed || read.filter({ before[$0.known] == $0.value }).count >= 2 else { return false }
        var seen = today.seen ?? [:]
        // A spelling counts for the times it was read, and for the times another label was read with one of its
        // long words: "Frosttallen" may be read more often than "Frostfallen", but not "Frostfallen: Chapter 4".
        func weight(_ label: String) -> Int {
            let words = Set(label.split { !$0.isLetter }.filter { $0.count >= 6 })
            return seen.reduce(0) { sum, other in
                other.key == label ? sum + other.value : words.isDisjoint(with: other.key.split { !$0.isLetter }) ? sum : sum + 2 * other.value
            }
        }
        for (known, label, value) in read {
            seen[label, default: 0] += 1
            var key = known
            if key != label, !earlier.contains(key), weight(label) > weight(key) {
                today.stats[key] = nil
                key = label
            }
            today.stats[key] = value
            if let heading = screen.under[label] { sections = (sections ?? [:]).merging([key: heading]) { $1 } }
        }
        today.seen = seen
        // Never unsaid: a shorter look later in the day leaves the day read.
        if screen.sections.contains("STATISTICS") { today.complete = true } else if at == nil { today.complete = false }
        if let moment, Self.day(of: moment) == day { today.read = max(moment, today.read ?? moment) }
        if let at { measurements[at] = today } else { measurements.append(today) }
        measurements.sort { $0.day < $1.day }
        // A heading learnt for a known line moves it on the page, so that counts as a change too.
        return today.stats != before || placed || sections != headed || today.complete != whole
    }

    /// Whether two labels are one, misread: a few letters apart, and a letter more when their values are the same.
    static func near(_ a: String, _ b: String, sameValue: Bool) -> Bool {
        let (a, b) = (Array(a.lowercased()), Array(b.lowercased()))
        guard min(a.count, b.count) >= 6 else { return a == b }
        var row = Array(0...b.count)
        for (i, letter) in a.enumerated() {
            var last = row[0]
            row[0] = i + 1
            for (j, other) in b.enumerated() {
                (last, row[j + 1]) = (row[j + 1], min(row[j + 1] + 1, row[j] + 1, last + (letter == other ? 0 : 1)))
            }
        }
        return row[b.count] <= min(sameValue ? 3 : 2, min(a.count, b.count) / 4)
    }

    /// The day a picture belongs to, from its EXIF date "2026:12:27 11:17:34"; nil when it has none that is a date.
    public static func day(exif: String?) -> String? {
        let parts = (exif ?? "").prefix(10).split(separator: ":").compactMap { Int($0) }
        guard parts.count == 3, DateComponents(calendar: Calendar(identifier: .gregorian), year: parts[0], month: parts[1], day: parts[2]).isValidDate
        else { return nil }
        return String(format: "%04d-%02d-%02d", parts[0], parts[1], parts[2])
    }

    /// The day of a moment, as the player's own clock and the Gregorian calendar have it.
    public static func day(of date: Date, in zone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    /// Whether the screen is evidently of the record, and so worth asking the day of: it has a heading, or it
    /// continues a day the log has, with two values the same. The log's lines have their listed names, so the
    /// screen's are given theirs first.
    public func holds(_ screen: PlayerScreen, events: [String]) -> Bool {
        var screen = screen
        screen.correct(events: events)
        return !screen.stats.isEmpty && (screen.headed || measurements.contains { day in
            screen.stats.filter { day.stats[$0.key] == $0.value }.count >= 2
        })
    }

    /// Gives the days without a place the square of the latest day that has one, at the square's middle, and
    /// returns how many days that was. For measurements from before places were saved that are from the same region.
    @discardableResult public mutating func placeUnplaced() -> Int {
        guard let last = measurements.last(where: { $0.region != nil }), let latitude = last.latitude, let longitude = last.longitude else { return 0 }
        let unplaced = measurements.indices.filter { measurements[$0].region == nil }
        for at in unplaced {
            (measurements[at].latitude, measurements[at].longitude) = ((latitude / 10).rounded(.down) * 10 + 5, (longitude / 10).rounded(.down) * 10 + 5)
        }
        return unplaced.count
    }

    /// Adds the rows of a file written as "Date;Global;Regional;Competitive", and returns the rows it could not read.
    /// A day the log already has is kept as it is; to bring a file into the record, read it into an empty log and `merge`.
    public mutating func importCSV(_ text: String) -> [String] {
        var unread: [String] = []
        for line in text.split(whereSeparator: \.isNewline).map(String.init) {
            let fields = line.split(separator: ";", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            if fields.first?.lowercased() == "date" { continue }
            let day = fields.first ?? ""
            let numbers = fields.dropFirst().prefix(3).compactMap { Int($0) }
            let isDay = day.count == 10 && day.split(separator: "-").map(\.count) == [4, 2, 2] && day.allSatisfy { $0.isNumber || $0 == "-" }
            guard isDay, numbers.count == 3 else { unread.append(line); continue }
            guard !measurements.contains(where: { $0.day == day }) else { continue }
            let labels = [Self.global, Self.regional, Self.competitive]
            measurements.append(Measurement(day: day, stats: Dictionary(uniqueKeysWithValues: zip(labels, numbers.map { "#\($0)" }))))
            measurements.sort { $0.day < $1.day }
        }
        return unread
    }

    /// The days of this log that merging the file would change or take values from.
    public func daysLost(to file: RankLog, wholeDays: Bool) -> Int {
        file.measurements.filter { new in
            guard let own = measurements.first(where: { $0.day == new.day }) else { return false }
            if wholeDays { return own.stats.contains { new.stats[$0.key] != $0.value } }
            return own.stats.contains { label, value in new.stats[label].map { Self.number($0) != Self.number(value) } ?? false }
        }.count
    }

    /// Takes a value out of a day: for a line the text reader got wrong.
    public mutating func remove(_ label: String, day: String) {
        guard let at = measurements.firstIndex(where: { $0.day == day }) else { return }
        measurements[at].stats[label] = nil
        measurements[at].seen?[label] = nil
        if !measurements.contains(where: { $0.stats[label] != nil }) { sections?[label] = nil }
    }

    /// Merges saved lines under a misread name into the right one's, day by day, and returns what was corrected. A day where
    /// the two have different values keeps both lines: which one is right is not known here.
    public mutating func correct(events: [String]) -> [(read: String, name: String, days: Int, kept: Int)] {
        Set(measurements.flatMap(\.stats.keys)).sorted().compactMap { label in
            guard let name = PlayerScreen.listed(label, in: PlayerScreen.names(under: sections?[label], events: events)), name != label else { return nil }
            var (days, kept) = (0, 0)
            for at in measurements.indices {
                guard let value = measurements[at].stats[label] else { continue }
                if let own = measurements[at].stats[name], own != value, Self.number(own) == nil || Self.number(own) != Self.number(value) {
                    kept += 1
                    continue
                }
                if measurements[at].stats[name] == nil { measurements[at].stats[name] = value }
                measurements[at].stats[label] = nil
                if let times = measurements[at].seen?.removeValue(forKey: label) { measurements[at].seen?[name, default: 0] += times }
                days += 1
            }
            if let heading = sections?[label], sections?[name] == nil { sections?[name] = heading }
            if kept == 0 { sections?[label] = nil }
            return (label, name, days, kept)
        }
    }

    /// Adds another log's days, as from a file the player brings in. Where both have a day, the file's values
    /// are taken; ask first when `daysLost` says that some of this log's would go. With `wholeDays` the file
    /// holds each day as it was, as the app's export does; without, only some values of it, as a list of ranks.
    public mutating func merge(_ other: RankLog, wholeDays: Bool = true) {
        for new in other.measurements {
            guard let at = measurements.firstIndex(where: { $0.day == new.day }) else {
                measurements.append(new)
                continue
            }
            var day = measurements[at]
            if wholeDays, day.stats != new.stats {
                day = new
                // A day without a place, as from a screenshot, does not take away the one the phone has.
                if new.latitude == nil { (day.latitude, day.longitude) = (measurements[at].latitude, measurements[at].longitude) }
            } else {
                for (label, value) in new.stats where day.stats[label] == nil || Self.number(day.stats[label]!) != Self.number(value) {
                    day.stats[label] = value
                }
                // The day keeps its own values, so it has been read as far as either says, and when the later one does.
                if new.complete == true { day.complete = true }
                day.read = [day.read, new.read].compactMap { $0 }.max()
            }
            measurements[at] = day
        }
        measurements.sort { $0.day < $1.day }
        // The headings come along, so that a restored record is not all under Other. This log's own are kept.
        if let theirs = other.sections { sections = theirs.merging(sections ?? [:]) { _, own in own } }
    }
}
