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

    /// Each value as the change in per cent since the first one that is not zero.
    public static func change(_ values: [Double]) -> [Double] {
        let first = values.first { $0 != 0 } ?? 1
        return values.map { ($0 / first - 1) * 100 }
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
}
