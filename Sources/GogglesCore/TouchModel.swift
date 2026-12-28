import Foundation

/// Where one player's touches land on the keyboard, learned from a text typed with the aimed keys known.
/// A finger lands off the point it aims at, by an amount that differs between people and across the screen
/// (see docs/developer/prior-art.md), so the offset is measured per key and the key is chosen with it.
public enum TouchModel {
    public struct Touch: Codable, Equatable {
        public let aimed: String
        public let x, y: Double
        public init(aimed: String, x: Double, y: Double) { (self.aimed, self.x, self.y) = (aimed, x, y) }
    }
    /// A key by its centre and size.
    public struct Key {
        public let x, y, width, height: Double
        public init(x: Double, y: Double, width: Double, height: Double) { (self.x, self.y, self.width, self.height) = (x, y, width, height) }
    }
    public struct Offset: Equatable {
        public let dx, dy: Double
        public init(dx: Double, dy: Double) { (self.dx, self.dy) = (dx, dy) }
    }
    /// The entry that holds the mean over all keys, used for keys with no touches of their own.
    public static let every = "*"
    /// The file of touches a debug build leaves in the app's documents.
    public static let touchesFile = "calibration-touches.txt"

    /// Run by every build: a release installed over a debug build keeps the file.
    public static func removeTouchesFile(in directory: URL) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(touchesFile))
    }

    /// The touches without those far from the others for the same key: one slip can pull a key's offset a long way.
    /// Far is more than three times the usual distance from the middle of the key's touches, and more than 10 points.
    public static func withoutStrays(_ touches: [Touch]) -> [Touch] {
        func median(_ values: [Double]) -> Double {
            let sorted = values.sorted()
            return (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
        }
        let limits = Dictionary(grouping: touches, by: \.aimed).compactMapValues { group -> (x: Double, y: Double, far: Double)? in
            // Among three touches or fewer there is no telling which one is off.
            guard group.count > 3 else { return nil }
            let x = median(group.map(\.x)), y = median(group.map(\.y))
            return (x, y, max(3 * median(group.map { hypot($0.x - x, $0.y - y) }), 10))
        }
        return touches.filter { touch in limits[touch.aimed].map { hypot(touch.x - $0.x, touch.y - $0.y) <= $0.far } ?? true }
    }

    /// The mean offset per key, strays left out. A key with few touches leans on the mean of all keys, as if it had `weight` touches there.
    public static func fit(_ touches: [Touch], keys: [String: Key], weight: Double = 5) -> [String: Offset] {
        let offsets = withoutStrays(touches).compactMap { touch in keys[touch.aimed].map { (key: touch.aimed, dx: touch.x - $0.x, dy: touch.y - $0.y) } }
        guard !offsets.isEmpty else { return [:] }
        // No key is moved further than half its size: more than that is a stray touch, not a habit.
        func capped(_ dx: Double, _ dy: Double, width: Double, height: Double) -> Offset {
            Offset(dx: min(max(dx, -width / 2), width / 2), dy: min(max(dy, -height / 2), height / 2))
        }
        // The mean also moves the keys without touches, so the smallest key bounds it.
        let all = capped(offsets.map(\.dx).reduce(0, +) / Double(offsets.count), offsets.map(\.dy).reduce(0, +) / Double(offsets.count),
                         width: keys.values.map(\.width).min() ?? 0, height: keys.values.map(\.height).min() ?? 0)
        var fitted = [every: all]
        for (key, group) in Dictionary(grouping: offsets, by: \.key) {
            let count = Double(group.count) + weight
            fitted[key] = capped((group.map(\.dx).reduce(0, +) + weight * all.dx) / count, (group.map(\.dy).reduce(0, +) + weight * all.dy) / count,
                                 width: keys[key]?.width ?? 0, height: keys[key]?.height ?? 0)
        }
        return fitted
    }

    /// How far a touch is from a key moved to where its touches land: to its edge, then to its centre, which
    /// decides between two moved keys that overlap. The keyboard chooses its key by this too.
    public static func distance(x: Double, y: Double, to key: Key, moved offset: Offset) -> (Double, Double) {
        let fromX = abs(x - key.x - offset.dx), fromY = abs(y - key.y - offset.dy)
        let dx = max(fromX - key.width / 2, 0), dy = max(fromY - key.height / 2, 0)
        return ((dx * dx + dy * dy).squareRoot(), (fromX * fromX + fromY * fromY).squareRoot())
    }

    /// The key nearest to a touch once every key is moved to where its touches land.
    public static func key(atX x: Double, y: Double, keys: [String: Key], offsets: [String: Offset], fallback: Offset = Offset(dx: 0, dy: 0)) -> String? {
        func distance(_ name: String, _ key: Key) -> (Double, Double) {
            Self.distance(x: x, y: y, to: key, moved: offsets[name] ?? offsets[every] ?? fallback)
        }
        // Sorted so that a tie always goes the same way.
        return keys.sorted { $0.key < $1.key }.min { distance($0.key, $0.value) < distance($1.key, $1.value) }?.key
    }

    /// How many touches give another key than the aimed one.
    public static func wrong(_ touches: [Touch], keys: [String: Key], offsets: [String: Offset], fallback: Offset = Offset(dx: 0, dy: 0)) -> Int {
        touches.filter { key(atX: $0.x, y: $0.y, keys: keys, offsets: offsets, fallback: fallback) != $0.aimed }.count
    }

    /// The same count for the fitted offsets, each half of the touches judged by offsets fitted on the other half,
    /// so that the figure is not flattered by touches the fit has already seen.
    public static func wrongCrossChecked(_ touches: [Touch], keys: [String: Key]) -> Int {
        let halves = [0, 1].map { half in touches.enumerated().filter { $0.offset % 2 == half }.map(\.element) }
        return wrong(halves[0], keys: keys, offsets: fit(halves[1], keys: keys)) + wrong(halves[1], keys: keys, offsets: fit(halves[0], keys: keys))
    }
}
