import Foundation

/// What the game's Player Record screen says about the player: the three ranks, and the player's own
/// details when they are in view above them.
public struct PlayerRecord: Equatable, Codable {
    public var global, regional, competitive: Int
    public var level, ascension: Int?
    public var kingdom, faction, playerClass, created, playtime: String?

    public init(global: Int, regional: Int, competitive: Int) {
        (self.global, self.regional, self.competitive) = (global, regional, competitive)
    }

    private static let labels = [
        "global rank", "regional rank", "competitive rank",
        "level", "ascension level", "kingdom", "faction", "class", "date created", "playtime",
    ]

    /// `rows` is each text line with its height on the screen (0 at the top, 1 at the bottom).
    /// Nil unless RANKINGS and all three ranks are read: a screen scrolled halfway gives no measurement.
    public init?(rows: [(y: Double, text: String)]) {
        guard rows.contains(where: { $0.text.uppercased() == "RANKINGS" }) else { return nil }
        // A value stands on its label's line, at the other side of the screen: it is paired by height, not by order.
        func value(_ label: String) -> String? {
            guard let at = rows.first(where: { $0.text.lowercased() == label })?.y else { return nil }
            return rows
                .filter { abs($0.y - at) < 0.012 && !Self.labels.contains($0.text.lowercased()) }
                .min { abs($0.y - at) < abs($1.y - at) }?.text
        }
        // The game writes thousands with a space, "#2 516". Without the "#" it is some other number.
        func rank(_ label: String) -> Int? {
            guard let text = value(label), text.hasPrefix("#") else { return nil }
            let digits = text.dropFirst().filter { $0 != " " }
            return digits.count < 10 && digits.allSatisfy(\.isNumber) ? Int(digits) : nil
        }
        guard let global = rank("global rank"), let regional = rank("regional rank"),
              let competitive = rank("competitive rank") else { return nil }
        self.init(global: global, regional: regional, competitive: competitive)
        level = value("level").flatMap { Int($0) }
        ascension = value("ascension level").flatMap { Int($0) }
        (kingdom, faction, playerClass) = (value("kingdom"), value("faction"), value("class"))
        (created, playtime) = (value("date created"), value("playtime"))
    }
}

/// The player's ranks over time, one measurement a day.
public struct RankLog: Equatable, Codable {
    public struct Measurement: Equatable, Codable {
        /// The day, as "2026-12-27".
        public var day: String
        public var record: PlayerRecord
        /// Where the phone was, when the player has let the app know, and the region's name when it is known.
        public var latitude, longitude: Double?
        public var region: String?
        public init(day: String, record: PlayerRecord, latitude: Double? = nil, longitude: Double? = nil, region: String? = nil) {
            (self.day, self.record, self.latitude, self.longitude, self.region) = (day, record, latitude, longitude, region)
        }
    }

    public private(set) var measurements: [Measurement] = []
    public init() {}

    /// The boards change once a day, so a later reading on the same day replaces the earlier one.
    public mutating func add(_ measurement: Measurement) {
        measurements.removeAll { $0.day == measurement.day }
        measurements.append(measurement)
        measurements.sort { $0.day < $1.day }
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
            if !measurements.contains(where: { $0.day == day }) {
                add(Measurement(day: day, record: PlayerRecord(global: numbers[0], regional: numbers[1], competitive: numbers[2])))
            }
        }
        return unread
    }
}
