import Foundation

/// One look at the game's Player Record screen: every line that has a label at the left and a value at the
/// right, whatever the label is. The game adds statistics now and then, and none of them needs to be known here.
public struct PlayerScreen: Equatable {
    public static let headers: Set<String> = ["PLAYER", "RANKINGS", "EQUIPMENT", "EVENTS", "GUILDS", "ANGUISH", "STATISTICS"]
    public var stats: [String: String] = [:]
    /// Whether a section heading is in view. Without one the lines could be from any screen.
    public var headed = false

    /// `rows` is each text with its place on the screen: x from the left edge and y from the top, both 0 to 1.
    public init(rows: [(x: Double, y: Double, text: String)]) {
        let top = rows.filter { Self.headers.contains($0.text.uppercased()) }.map(\.y).min()
        headed = top != nil
        // Above the first heading are the tabs and the banner, which also have words side by side.
        for label in rows where label.x < 0.5 && label.y > (top ?? 0) && label.text.contains(where: \.isLetter) {
            // A value stands on its label's line, at the other side: it is paired by height, not by order.
            let value = rows.filter { $0.x > 0.5 && abs($0.y - label.y) < 0.012 }.max { $0.x < $1.x }
            if let value { stats[label.text] = value.text }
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
        /// The value as a number, when it is one: "#2 516" is 2516 and "Rank 65" is 65. "84d, 5h" is not one.
        public func number(_ label: String) -> Int? {
            guard let text = stats[label] else { return nil }
            let rest = text.drop { !$0.isNumber }
            let digits = rest.filter { $0 != " " }
            return !digits.isEmpty && digits.count < 12 && digits.allSatisfy(\.isNumber) ? Int(digits) : nil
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
        guard !screen.stats.isEmpty, screen.headed || screen.stats.keys.filter({ known[$0] != nil }).count >= 2 else { return false }
        let merged = known.merging(screen.stats) { $1 }
        guard merged != known else { return false }
        if let at {
            measurements[at].stats = merged
        } else {
            measurements.append(Measurement(day: day, stats: merged, latitude: latitude, longitude: longitude))
            measurements.sort { $0.day < $1.day }
        }
        return true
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
