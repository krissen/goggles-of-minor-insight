import Foundation

/// What the chart of the record draws, apart from the drawing itself.
public enum RankChart {
    public struct Point: Equatable {
        public let date: Date
        public let value: Double
        public init(date: Date, value: Double) { (self.date, self.value) = (date, value) }
    }

    /// Lines that lie on each other for the whole time: one line in the chart, with all their names.
    public struct Line: Equatable {
        public var names: [String]
        public let points: [Point]
    }

    /// The height of the chart's plot, in points.
    public static let height = 200.0
    /// A changed line that moves less than this many points of that height looks flat.
    public static let flat = 4.0

    /// Each value as the change in per cent since the first one that is not zero.
    public static func change(_ values: [Double]) -> [Double] {
        let first = values.first { $0 != 0 } ?? 1
        return values.map { ($0 / first - 1) * 100 }
    }

    /// How many of the lines that have changed would look flat, all drawn in one chart.
    public static func flatLines(_ lines: [[Double]], under: Double = flat) -> Int {
        let all = lines.joined()
        guard let low = all.min(), let high = all.max(), high > low else { return 0 }
        return lines.filter { line in
            let moved = line.max()! - line.min()!
            return moved > 0 && moved / (high - low) * height < under
        }.count
    }

    /// The labels of a heading that its preset draws: those of the latest measurement that has any of them. A label
    /// that is not there, such as a misreading of one day, is left out.
    public static func current(_ labels: [String], in measurements: [RankLog.Measurement]) -> [String] {
        guard let latest = measurements.last(where: { day in labels.contains { day.stats[$0] != nil } }) else { return labels }
        return labels.filter { latest.stats[$0] != nil }
    }

    /// The preset whose lines exactly are the chosen ones, however they were chosen: a heading of the game, "Changed",
    /// or "own" when no preset has them. Of two with the same lines, the first.
    public static func preset(of lines: [String], in presets: [(name: String, labels: [String])]) -> String {
        presets.first { Set($0.labels) == Set(lines) }?.name ?? "own"
    }

    /// What Auto draws. It is fixed for five presets. For the other lines it is change in per cent when that leaves
    /// fewer changed lines looking flat, otherwise values.
    public static func drawsChange(_ values: [[Double]], preset: String, under: Double = flat) -> Bool {
        switch preset {
        case "PLAYER", "EVENTS", "ANGUISH": false
        case "GUILDS", "STATISTICS": true
        default: flatLines(values.map(change), under: under) < flatLines(values, under: under)
        }
    }

    /// The lines as they are seen: those with the same days and values are one. The order is that of the first of each.
    public static func merged(_ lines: [(name: String, points: [Point])]) -> [Line] {
        var merged: [Line] = []
        for line in lines where !line.points.isEmpty {
            if let at = merged.firstIndex(where: { $0.points == line.points }) {
                merged[at].names.append(line.name)
            } else {
                merged.append(Line(names: [line.name], points: line.points))
            }
        }
        return merged
    }

    /// Whether the first line lies above the second at the right-hand end, or where they last differ.
    public static func above(_ one: Line, _ other: Line, reversed: Bool) -> Bool {
        for (a, b) in zip(one.points.reversed(), other.points.reversed()) where a.value != b.value {
            return (a.value > b.value) != reversed
        }
        return false
    }

    /// The scale chosen for a preset, from what is kept as one "preset=scale" a line. Nil when none has been chosen.
    public static func scale(of preset: String, in kept: String) -> String? {
        kept.split(separator: "\n").first { $0.hasPrefix(preset + "=") }.map { String($0.dropFirst(preset.count + 1)) }
    }

    public static func keeping(_ scale: String, of preset: String, in kept: String) -> String {
        (kept.split(separator: "\n").map(String.init).filter { !$0.hasPrefix(preset + "=") } + ["\(preset)=\(scale)"]).joined(separator: "\n")
    }
}
