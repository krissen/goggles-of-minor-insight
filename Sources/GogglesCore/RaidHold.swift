import CoreVideo
import Foundation

/// How far START RAID was filled with orange in each look at the screen. The button fills from the left while the player
/// holds it, green or red alike. docs/developer/prior-art.md says how the limits were measured.
public struct RaidHold {
    /// The part of the screen that is looked at, in parts from its top left: the right half of every row the button has
    /// stood on, its options open or not. It is shrunk to `width` by `height` pixels.
    public static let area = CGRect(x: 0.46, y: 0.4, width: 0.48, height: 0.5)
    public static let width = 72, height = 164
    /// The button at rest has an orange edge, which measures up to an eighth of it.
    public static let orange = 0.2
    /// How long before the cost page was last read the orange counts. The first orange of a hold is at most 5 s from the started page.
    static let window: TimeInterval = 6
    /// Shorter than the 0.77 s that a finished hold is orange without a break, so a look at least this often sees it.
    static let blind: TimeInterval = 0.7
    /// shortcut: looks this much older than the newest are forgotten; longer only if stops are ever read later.
    private static let kept: TimeInterval = 60

    /// What was seen of a button before its raid was started: in how many of the looks it was orange and how far, how
    /// long before the started page was seen, in seconds, and the longest time without a look.
    public struct Seen: Equatable {
        public let orange: Int, looks: Int
        public let most: Double
        public let first, last, gap: TimeInterval

        /// No orange, though the looks came often enough to have seen a hold.
        public var unheld: Bool { orange == 0 && gap < RaidHold.blind }
    }

    private var looks: [(seen: Date, part: Double)] = []

    public init() {}

    /// `pixels` is `area` as red, green, blue and alpha, a byte each.
    public mutating func look(_ pixels: [UInt8], at seen: Date) {
        look(filled: Self.filled(Self.rows(pixels)), at: seen)
    }

    mutating func look(filled: Double, at seen: Date) {
        looks.removeAll { $0.seen < seen - Self.kept }
        looks.append((seen, filled))
    }

    /// As `filled(_:at:)`, wherever in the area the button stands: it moves with the options, and a slow phone may not have read where it was held.
    public static func filled(_ rows: [Double]) -> Double {
        (0..<height).map { filled(rows, at: area.minY + (Double($0) + 0.5) / Double(height) * area.height) }.max()!
    }

    /// `area` of a frame, as `look` takes it, or nil if the frame is neither BGRA nor 420 in two planes of bytes. Read
    /// straight from the frame's memory: drawn by Core Image a look took 44 ms on the phone while text was being read.
    public static func pixels(of frame: CVPixelBuffer) -> [UInt8]? {
        let format = CVPixelBufferGetPixelFormatType(frame), bgra = format == kCVPixelFormatType_32BGRA
        let video = format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        guard bgra || video || format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
              CVPixelBufferLockBaseAddress(frame, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(frame, .readOnly) }
        guard let first = bgra ? CVPixelBufferGetBaseAddress(frame) : CVPixelBufferGetBaseAddressOfPlane(frame, 0) else { return nil }
        let stride = bgra ? CVPixelBufferGetBytesPerRow(frame) : CVPixelBufferGetBytesPerRowOfPlane(frame, 0)
        let colours = bgra ? nil : CVPixelBufferGetBaseAddressOfPlane(frame, 1), colourStride = bgra ? 0 : CVPixelBufferGetBytesPerRowOfPlane(frame, 1)
        let (across, down) = (Double(CVPixelBufferGetWidth(frame)), Double(CVPixelBufferGetHeight(frame)))
        let columns = (0..<width).map { Int((area.minX + (Double($0) + 0.5) / Double(width) * area.width) * across) }
        var rgba = [UInt8](repeating: 255, count: width * height * 4), at = 0
        for row in 0..<height {
            let y = Int((area.minY + (Double(row) + 0.5) / Double(height) * area.height) * down)
            for x in columns {
                if let colours {
                    // shortcut: BT.709's matrix whatever the frame says; the log's line on the format names another if one comes.
                    let colour = colours + y / 2 * colourStride + x / 2 * 2, light = Int(first.load(fromByteOffset: y * stride + x, as: UInt8.self))
                    let blue = Int(colour.load(as: UInt8.self)) - 128, red = Int(colour.load(fromByteOffset: 1, as: UInt8.self)) - 128
                    let (grey, scale) = video ? ((light - 16) * 1192, 1166) : (light * 1024, 1024)
                    rgba[at] = UInt8(clamping: (grey + scale * red * 1575 / 1000) / 1024)
                    rgba[at + 1] = UInt8(clamping: (grey - scale * (blue * 187 + red * 468) / 1000) / 1024)
                    rgba[at + 2] = UInt8(clamping: (grey + scale * blue * 1856 / 1000) / 1024)
                } else {
                    for part in 0..<3 { rgba[at + part] = first.load(fromByteOffset: y * stride + x * 4 + 2 - part, as: UInt8.self) }
                }
                at += 4
            }
        }
        return rgba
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

    /// What the looks between `since` and `time` saw.
    func seen(since: Date, to time: Date) -> Seen {
        let between = looks.filter { $0.seen > since && $0.seen < time }
        let orange = between.filter { $0.part >= Self.orange }
        let times = [since] + between.map(\.seen) + [time]
        return Seen(orange: orange.count, looks: between.count, most: between.map(\.part).max() ?? 0,
                    first: orange.first.map { time.timeIntervalSince($0.seen) } ?? 0, last: orange.last.map { time.timeIntervalSince($0.seen) } ?? 0,
                    gap: zip(times, times.dropFirst()).map { $1.timeIntervalSince($0) }.max()!)
    }
}
