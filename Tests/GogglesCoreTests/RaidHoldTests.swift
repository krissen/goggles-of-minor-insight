import CoreVideo
import XCTest
@testable import GogglesCore

final class RaidHoldTests: XCTestCase {
    /// The colours as the recordings have them, at full light and as the page fades in and out.
    private static let orange = [(172, 131, 46), (230, 103, 32), (95, 72, 25)], rest = [(89, 124, 91), (202, 73, 73), (49, 68, 50)]
    private static let dark = (11, 9, 8)

    /// The area looked at, with a button at `y` of the screen that is orange up to `filled`, from `left` on.
    private func pixels(_ y: Double, _ filled: Double, _ colour: Int = 0, left: Double = 0.556, text: Bool = true) -> [UInt8] {
        let area = RaidHold.area
        return (0..<RaidHold.height).flatMap { row in
            (0..<RaidHold.width).flatMap { column -> [UInt8] in
                let x = area.minX + (Double(column) + 0.5) / Double(RaidHold.width) * area.width
                let at = area.minY + (Double(row) + 0.5) / Double(RaidHold.height) * area.height
                var (red, green, blue) = Self.dark
                if abs(at - y) < 0.027, x > left, x < 0.935 {
                    (red, green, blue) = x < left + (0.935 - left) * max(filled, 0.06) ? Self.orange[colour] : Self.rest[colour]
                    if text, abs(at - y) < 0.006, x > 0.64, x < 0.84 { (red, green, blue) = (230, 230, 230) }
                }
                return [UInt8(red), UInt8(green), UInt8(blue), 255]
            }
        }
    }

    func testTheButtonIsMeasuredFromItsLeftEnd() {
        for colour in 0..<3 {
            for y in [0.451, 0.511, 0.57, 0.805, 0.834] {
                for part in [0.3, 0.5, 0.95, 1] {
                    XCTAssertEqual(RaidHold.filled(RaidHold.rows(pixels(y, part, colour)), at: y), part, accuracy: 0.05, "colour \(colour) at \(y)")
                }
                XCTAssertLessThan(RaidHold.filled(RaidHold.rows(pixels(y, 0, colour)), at: y), RaidHold.orange, "at rest")
            }
        }
    }

    /// A frame of the capture with the area drawn as `pixels` has it, each of its pixels a block. The rest is a colour that would show.
    private func frame(_ pixels: [UInt8], _ format: OSType) -> CVPixelBuffer {
        var frame: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1206, 2622, format, nil, &frame)
        CVPixelBufferLockBaseAddress(frame!, [])
        defer { CVPixelBufferUnlockBaseAddress(frame!, []) }
        func colour(_ x: Int, _ y: Int) -> [Double] {
            let column = Int(((Double(x) + 0.5) / 1206 - RaidHold.area.minX) / RaidHold.area.width * Double(RaidHold.width))
            let row = Int(((Double(y) + 0.5) / 2622 - RaidHold.area.minY) / RaidHold.area.height * Double(RaidHold.height))
            guard (0..<RaidHold.width).contains(column), (0..<RaidHold.height).contains(row) else { return [255, 0, 255] }
            return (0..<3).map { Double(pixels[(row * RaidHold.width + column) * 4 + $0]) }
        }
        let planar = format != kCVPixelFormatType_32BGRA, video = format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        for y in 0..<2622 {
            for x in 0..<1206 {
                let rgb = colour(x, y)
                guard planar else {
                    let at = CVPixelBufferGetBaseAddress(frame!)! + y * CVPixelBufferGetBytesPerRow(frame!) + x * 4
                    for part in 0..<3 { at.storeBytes(of: UInt8(rgb[2 - part]), toByteOffset: part, as: UInt8.self) }
                    continue
                }
                let light = 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2]
                let at = CVPixelBufferGetBaseAddressOfPlane(frame!, 0)! + y * CVPixelBufferGetBytesPerRowOfPlane(frame!, 0) + x
                at.storeBytes(of: UInt8(video ? 16 + light * 219 / 255 : light), as: UInt8.self)
                guard x % 2 == 0, y % 2 == 0 else { continue }
                let pair = CVPixelBufferGetBaseAddressOfPlane(frame!, 1)! + y / 2 * CVPixelBufferGetBytesPerRowOfPlane(frame!, 1) + x
                for (part, apart) in [(rgb[2] - light) / 1.8556, (rgb[0] - light) / 1.5748].enumerated() {
                    pair.storeBytes(of: UInt8(clamping: Int((128 + apart * (video ? 224.0 / 255 : 1)).rounded())), toByteOffset: part, as: UInt8.self)
                }
            }
        }
        return frame!
    }

    func testAFrameIsReadInTheFormatsTheCaptureGives() {
        for format in [kCVPixelFormatType_32BGRA, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange] {
            for (colour, part) in [(0, 0.5), (1, 0.9), (1, 0)] {
                let drawn = pixels(0.511, part, colour), read = RaidHold.pixels(of: frame(drawn, format))
                XCTAssertEqual(read?.count, drawn.count)
                XCTAssertEqual(RaidHold.filled(RaidHold.rows(read ?? []), at: 0.511), RaidHold.filled(RaidHold.rows(drawn), at: 0.511), accuracy: 0.02, "\(format), \(part) of colour \(colour)")
            }
        }
    }

    func testAFrameInAnotherFormatIsLeftToTheApp() {
        var frame: CVPixelBuffer?
        CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_420YpCbCr10BiPlanarFullRange, nil, &frame)
        XCTAssertNil(RaidHold.pixels(of: frame!))
    }

    func testOrangeElsewhereIsNotTheButtons() {
        // Options opened since the button was read, a place outside the area, and HOLD TO BATTLE, which is wider.
        XCTAssertEqual(RaidHold.filled(RaidHold.rows(pixels(0.805, 1)), at: 0.511), 0)
        XCTAssertEqual(RaidHold.filled(RaidHold.rows(pixels(0.511, 1)), at: 0.259), 0)
        XCTAssertEqual(RaidHold.filled(RaidHold.rows(pixels(0.526, 0.8, left: 0.3)), at: 0.511), 0)
    }

    private static func page(_ raid: String, started: Bool) -> [String] {
        ["Kingdom Raid", raid] + (started ? ["Difficulty: Easy Started: 2026-12-29", "HOLD TO BATTLE"] : ["Costs: $ 650 orns", "START RAID"])
    }

    /// The events of a cost page read at 0 s, and at `again`, and a started page at 6 s, with the button held at `place` from 2
    /// to 4 s. The screen is looked at ten times a second, but not in `away`, and is as in a fight, orange, from `fight` on.
    private func events(held: ClosedRange<Double>? = 2...4, place: Double = 0.511, list: Double? = nil, again: Double? = nil, away: ClosedRange<Double>? = nil,
                        fight: Double = .infinity, startedAt: Double = 6) -> [RaidReader.Event] {
        func at(_ seconds: Double) -> Date { Date(timeIntervalSince1970: seconds) }
        var hold = RaidHold(), reader = RaidReader()
        let (full, rest) = (pixels(place, 0.9), pixels(0.511, 0))
        for tenth in -70...Int(startedAt * 10) + 10 {
            let now = Double(tenth) / 10
            if away?.contains(now) != true { hold.look(held?.contains(now) == true || now >= fight ? full : rest, at: at(now)) }
        }
        var events = reader.read(Self.page("DRACON", started: false), at: at(0), hold: hold)
        if let list { events += reader.read(["KINGDOM RAIDS"], at: at(list), hold: hold) + reader.read(Self.page("DRACON", started: false), at: at(list + 0.5), hold: hold) }
        if let again { events += reader.read(Self.page("DRACON", started: false), at: at(again), hold: hold) }
        // The started page is read again and again, and the hold is said once.
        for more in [0, 0.5, 1] { events += reader.read(more == 0.5 ? ["ATTACK"] : Self.page("DRACON", started: true), at: at(startedAt + more), hold: hold) }
        return events
    }

    private func seen(_ events: [RaidReader.Event]) -> [RaidHold.Seen] { events.compactMap { if case .held(_, let seen) = $0 { seen } else { nil } } }

    private func counted(_ events: [RaidReader.Event]) -> Int { events.count { if case .started = $0 { true } else { false } } }

    func testWhatWasSeenOfAHoldIsSaidOnceForEachStart() throws {
        let seen = try XCTUnwrap(seen(events()).first)
        XCTAssertEqual([seen.orange, seen.looks], [21, 119])
        XCTAssertEqual([seen.most, seen.first, seen.last, seen.gap], [0.9, 4, 2, 0.1], accuracy: 0.03)
        XCTAssertEqual(self.seen(events()).count, 1)
        XCTAssertEqual(events().first { if case .held = $0 { true } else { false } }?.line,
                       "raid: hold on DRACON: orange in 21 of 119 looks, up to \(Int(seen.most * 100)) %, from 4.0 to 2.0 s before its started page was seen, at most 0.1 s between looks")
    }

    func testARaidStartedWithoutAHoldIsNotCounted() {
        XCTAssertEqual(counted(events()), 1)
        // Let go before the list, long before the cost page was last read, and orange after the started page.
        for (kind, events) in [("none", events(held: nil)), ("list", events(held: 0...1, list: 2)), ("old", events(held: 0...1, again: 8, startedAt: 10)),
                               ("after", events(held: nil, fight: 6.1))] {
            XCTAssertEqual(seen(events).map(\.orange), [0], kind)
            XCTAssertEqual(counted(events), 0, kind)
            XCTAssertEqual(events.count { $0 == .notCounted(raid: "DRACON", .noHold) }, 1, kind)
        }
        XCTAssertEqual(events(held: nil).compactMap { if case .held = $0 { $0.line } else { nil } }, ["raid: hold on DRACON: no orange, 119 looks, at most 0.1 s between looks"])
    }

    func testAHoldCountsWhereTheButtonWasNotRead() {
        XCTAssertEqual(counted(events(place: 0.805)), 1)
    }

    func testARaidCountsWhenAHoldCanHaveBeenMissed() {
        XCTAssertEqual(counted(events(away: 1.9...4.1)), 1)
        XCTAssertEqual(counted(events(away: -7...6)), 1)
        XCTAssertEqual(counted(events(held: nil, away: 2...2.4)), 0)
        XCTAssertEqual(events(away: 1.95...4.05).compactMap { if case .held = $0 { $0.line } else { nil } },
                       ["raid: hold on DRACON: no orange, 98 looks, at most 2.2 s between looks, so a hold can have been missed"])
    }
}

private func XCTAssertEqual(_ a: [Double], _ b: [Double], accuracy: Double, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(a.count, b.count, file: file, line: line)
    for (x, y) in zip(a, b) { XCTAssertEqual(x, y, accuracy: accuracy, file: file, line: line) }
}
