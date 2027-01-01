import Foundation

/// How far START RAID was filled with orange in each look at the screen. The button fills from the left while the player
/// holds it, green or red alike. docs/developer/prior-art.md says how the limits were measured.
public struct RaidHold {
    /// The part of the screen that is looked at, in parts from its top left: the right half of every row the button has
    /// stood on, its options open or not. It is shrunk to `width` by `height` pixels.
    public static let area = CGRect(x: 0.46, y: 0.4, width: 0.48, height: 0.5)
    public static let width = 72, height = 164
    /// The button at rest has an orange edge, which measures up to an eighth of it.
    static let orange = 0.2
    /// How long before "Started:" the orange counts.
    static let window: TimeInterval = 10
    /// shortcut: looks this much older than the newest are forgotten; longer only if stops are ever read later.
    private static let kept: TimeInterval = 60

    /// What was seen of a button before its raid was started: in how many of the looks it was orange and how far, and how
    /// long before the started page was seen, in seconds.
    public struct Seen: Equatable {
        public let orange: Int, looks: Int
        public let most: Double
        public let first, last: TimeInterval
    }

    private var looks: [(seen: Date, rows: [Double])] = []

    public init() {}

    /// `pixels` is `area` as red, green, blue and alpha, a byte each.
    public mutating func look(_ pixels: [UInt8], at seen: Date) {
        looks.removeAll { $0.seen < seen - Self.kept }
        looks.append((seen, Self.rows(pixels)))
    }

    /// How much of the button is orange from its left end, 0 to 1, if it stands at `y`, a part of the screen from the top.
    public static func filled(_ rows: [Double], at y: Double) -> Double {
        // Above and below the text, which is white.
        [y - 0.018, y + 0.018].map { y in
            let row = Int((y - area.minY) / area.height * Double(height))
            return rows.indices.contains(row) ? rows[row] : 0
        }.min()!
    }

    /// For each row, the orange from the button's left end. None in a row that is orange to the left of it too: HOLD TO
    /// BATTLE is wider, and fills in the same way.
    public static func rows(_ pixels: [UInt8]) -> [Double] {
        func column(_ x: Double) -> Int { Int((x - area.minX) / area.width * Double(width)) }
        let before = column(0.475)..<column(0.545), button = column(0.565)..<column(0.93)
        return (0..<height).map { row in
            func orange(_ column: Int) -> Bool {
                let at = (row * width + column) * 4, (red, green, blue) = (Int(pixels[at]), Int(pixels[at + 1]), Int(pixels[at + 2]))
                return red > 50 && red >= green && (green - blue) * 5 > red
            }
            guard before.count(where: orange) * 2 <= before.count else { return 0 }
            return Double(button.prefix(while: orange).count) / Double(button.count)
        }
    }

    /// What the looks from after `since` to `time` saw of the button, which was read at the places `ys`.
    func seen(at ys: [Double], since: Date, to time: Date) -> Seen {
        let between = looks.filter { $0.seen > max(since, time - Self.window) && $0.seen < time }
        let filled = between.map { look in (seen: look.seen, part: ys.map { Self.filled(look.rows, at: $0) }.max() ?? 0) }
        let orange = filled.filter { $0.part >= Self.orange }
        return Seen(orange: orange.count, looks: between.count, most: filled.map(\.part).max() ?? 0,
                    first: orange.first.map { time.timeIntervalSince($0.seen) } ?? 0, last: orange.last.map { time.timeIntervalSince($0.seen) } ?? 0)
    }
}
