import Foundation

/// One look at the game's Player Record screen: every line that has a label at the left and a value at the
/// right, whatever the label is. The game adds statistics now and then, and none of them needs to be known here.
public struct PlayerScreen: Equatable {
    public static let headers: Set<String> = ["PLAYER", "RANKINGS", "EQUIPMENT", "EVENTS", "GUILDS", "ANGUISH", "STATISTICS"]
    public var stats: [String: String] = [:]
    /// Whether a section heading is in view. Without one the lines could be from any screen.
    public var headed = false

    /// `rows` is each text with its place on the screen: its left and right edge and its height, all 0 to 1,
    /// with y counted from the top.
    public init(rows: [(left: Double, right: Double, y: Double, text: String)]) {
        let tops = rows.filter { Self.headers.contains($0.text.uppercased()) }.sorted { $0.y < $1.y }
        headed = !tops.isEmpty
        // The player's own details are words; everywhere else a value has a digit in it.
        let player = tops.firstIndex { $0.text.uppercased() == "PLAYER" }
            .map { tops[$0].y...(tops.dropFirst($0 + 1).first?.y ?? 1) }
        // A value stands on its label's line, at the right edge: it is paired by height, not by order.
        for value in rows where value.right > 0.85 && value.left > 0.5 && value.y > (tops.first?.y ?? 0) {
            guard value.text.contains(where: \.isNumber) || player?.contains(value.y) == true else { continue }
            // A label starts at the left edge. What the close button cuts a heading into does not, and an icon
            // read as letters is shorter than the label beside it.
            let label = rows.filter { $0.left < 0.15 && $0.right < 0.6 && abs($0.y - value.y) < 0.012 }
                .map { String($0.text.drop { !$0.isLetter }) }.max { $0.count < $1.count }
            if let label, label.count > 2 { stats[label] = value.text }
        }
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
        public init(day: String, stats: [String: String], latitude: Double? = nil, longitude: Double? = nil) {
            (self.day, self.stats, self.latitude, self.longitude) = (day, stats, latitude, longitude)
        }
        /// The value as a number, when it is one: "#2 516" is 2516, "Rank 65" is 65 and "2 464 687m" is 2464687.
        /// "84d, 5h" and a date are not numbers. The game writes thousands in groups of three, so in "84 3" the
        /// last part is not of the number: it is the question mark beside it, read as a digit.
        public func number(_ label: String) -> Int? {
            let groups = (stats[label] ?? "").drop { !$0.isNumber }.split(separator: " ")
            guard let first = groups.first else { return nil }
            var digits = String(first)
            for group in groups.dropFirst() {
                guard group.prefix(3).allSatisfy(\.isNumber), group.count >= 3, group.dropFirst(3).allSatisfy(\.isLetter) else { break }
                digits += group.prefix(3)
            }
            if groups.count == 1 { digits = String(digits.prefix { $0.isNumber }) + digits.drop { $0.isNumber }.filter { !$0.isLetter } }
            return digits.count < 12 && digits.allSatisfy(\.isNumber) ? Int(digits) : nil
        }
    }

    public private(set) var measurements: [Measurement] = []
    public init() {}

    /// Takes what one screen showed. The boards change once a day, so the day has one measurement, which grows
    /// as the player scrolls. A screen without a heading counts only when it continues what the day already has:
    /// the end of a long list has no heading above it, and neither has any other screen in the game.
    /// Returns whether anything was added or changed.
    @discardableResult
    public mutating func take(_ screen: PlayerScreen, day: String, latitude: Double? = nil, longitude: Double? = nil) -> Bool {
        let at = measurements.firstIndex { $0.day == day }
        let known = at.map { measurements[$0].stats } ?? [:]
        guard !screen.stats.isEmpty else { return false }
        // The text reader spells a label differently now and then ("Frosttallen"). The spelling the log already
        // has is kept, so that a statistic stays one series over time.
        let labels = Set(measurements.flatMap(\.stats.keys))
        var read: [String: String] = [:]
        for (label, value) in screen.stats {
            read[labels.contains(label) ? label : labels.first { Self.near($0, label) } ?? label] = value
        }
        guard screen.headed || read.keys.filter({ known[$0] != nil }).count >= 2 else { return false }
        let merged = known.merging(read) { $1 }
        guard merged != known else { return false }
        if let at {
            measurements[at].stats = merged
        } else {
            measurements.append(Measurement(day: day, stats: merged, latitude: latitude, longitude: longitude))
            measurements.sort { $0.day < $1.day }
        }
        return true
    }

    /// Whether two labels differ by a letter or two in one place.
    static func near(_ a: String, _ b: String) -> Bool {
        guard min(a.count, b.count) >= 6 else { return false }
        let head = a.commonPrefix(with: b).count
        let tail = String(a.dropFirst(head).reversed()).commonPrefix(with: String(b.dropFirst(head).reversed())).count
        return max(a.count, b.count) - head - tail <= 2
    }

    /// Adds the rows of a file written as "Date;Global;Regional;Competitive", and returns the rows it could not read.
    /// A day the log already has is kept as it is: what the app read itself holds more than the file does.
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

    /// Adds another log's days, as from a file the player exported. A day this log already has is kept.
    public mutating func merge(_ other: RankLog) {
        measurements += other.measurements.filter { new in !measurements.contains { $0.day == new.day } }
        measurements.sort { $0.day < $1.day }
    }
}
