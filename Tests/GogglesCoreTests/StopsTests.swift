import XCTest
@testable import GogglesCore

final class StopsTests: XCTestCase {
    /// A look of one shade: two shades a step apart differ 1/255, under the limit, and ten apart far over it.
    private func look(_ shade: UInt8) -> [UInt8] { [UInt8](repeating: shade, count: 100) }

    /// The stops told when the shades are looked at a tenth of a second apart, by the number of the look.
    private func stops(_ shades: [UInt8], hold: Double = 0.25) -> [Int] {
        var detector = StopDetector(hold: hold)
        return shades.enumerated().filter { detector.take(look($0.element), at: Double($0.offset) / 10) }.map(\.offset)
    }

    func testAStillPageIsToldOnceWhenItHasHeld() {
        XCTAssertEqual(stops([0, 1, 0, 1, 0, 1, 0]), [3])
        XCTAssertEqual(stops([0, 0, 0, 0], hold: 0.2), [2])
    }

    func testAShortPauseIsNoStop() {
        XCTAssertEqual(stops([0, 20, 20, 20, 40, 60]), [])
    }

    func testABannerOverAStillPageIsNoStop() {
        var detector = StopDetector(), time = 0.0
        let page = look(10), covered = [UInt8](repeating: 200, count: 30) + [UInt8](repeating: 10, count: 70)
        var taken = 0
        for grey in [page, page, page, covered, covered, covered, page, page, page] {
            if detector.take(grey, at: time) { taken += 1 }
            time += 0.25
        }
        XCTAssertEqual(taken, 1)
    }

    func testEachNewPlaceIsAStop() {
        XCTAssertEqual(stops([0, 0, 0, 0, 20, 40, 60, 60, 60, 60]), [3, 9])
    }

    func testTheSamePlaceIsNotToldAgain() {
        // Something passes over the page, which then stands as it did.
        XCTAssertEqual(stops([0, 0, 0, 0, 90, 1, 1, 1, 1]), [3])
    }

    /// A still page of one shade, looked at for half a second: what the looks gave besides nothing.
    private func stand(_ reader: inout StopReader, _ shade: UInt8, _ time: inout Int) -> [StopReader.Look] {
        (0..<5).compactMap { _ in
            time += 1
            let seen = reader.look(look(shade), at: Double(time) / 10)
            return seen == .nothing ? nil : seen
        }
    }

    func testTheReadingThatFellBehindTellsWhenItHasCaughtUp() {
        var reader = StopReader(), time = 0
        // In step with the player: nothing to tell.
        XCTAssertEqual(stand(&reader, 10, &time), [.keep])
        XCTAssertNil(reader.read(counted: true))
        for shade in [30, 50, 70] as [UInt8] { XCTAssertEqual(stand(&reader, shade, &time), [.keep]) }
        XCTAssertNil(reader.read(counted: true))
        XCTAssertNil(reader.read(counted: false))
        let told = reader.read(counted: true)
        XCTAssertEqual(told?.stops, 2)
        XCTAssertEqual(told?.missed, 0)
        // Behind on screens that are not of the page: nothing to tell either.
        XCTAssertEqual(stand(&reader, 90, &time) + stand(&reader, 110, &time), [.keep, .keep])
        XCTAssertNil(reader.read(counted: false))
        XCTAssertNil(reader.read(counted: false))
    }

    func testStopsWithoutRoomArePassedOverAndSaid() {
        // Eight whole screens are some 100 MB, which is what the app may hold in the background.
        XCTAssertEqual(StopReader.room, 8)
        var reader = StopReader(), time = 0
        let seen = (1...12).flatMap { stand(&reader, UInt8($0 * 20), &time) }
        XCTAssertEqual(seen, Array(repeating: .keep, count: 8) + Array(repeating: .passed, count: 4))
        XCTAssertEqual(reader.waiting, 8)
        // The player still stands at the twelfth: it is taken when room comes, and three are lost.
        XCTAssertNil(reader.read(counted: true))
        XCTAssertEqual(stand(&reader, 240, &time), [.keep])
        XCTAssertEqual(reader.missed, 3)
        var told: (stops: Int, missed: Int)?
        for _ in 0..<8 { told = reader.read(counted: true) }
        XCTAssertEqual(told?.stops, 9)
        XCTAssertEqual(told?.missed, 3)
        XCTAssertEqual(reader.missed, 0)
    }

    func testAPageThatStandsWhileTheRoomIsFullIsTakenAfterwards() {
        var reader = StopReader(), time = 0
        for shade in 1...8 { _ = stand(&reader, UInt8(shade * 20), &time) }
        XCTAssertEqual(stand(&reader, 200, &time) + stand(&reader, 200, &time), [.passed])
        XCTAssertNil(reader.read(counted: true))
        XCTAssertEqual(stand(&reader, 200, &time), [.keep])
        XCTAssertEqual(reader.missed, 0)
    }

    func testAFrameThatCouldNotBeKeptIsMissed() {
        var reader = StopReader(), time = 0
        XCTAssertEqual(stand(&reader, 10, &time) + stand(&reader, 30, &time), [.keep, .keep])
        reader.lose()
        XCTAssertEqual(reader.read(counted: true)?.missed, 1)
    }

    func testAKeptFrameIsReadOnce() {
        var readings = 0, handed: [String] = []
        func read(_ screen: String, lastRead: TimeInterval) -> Bool {
            StopReader.read(seen: Date(timeIntervalSince1970: 10), lastRead: Date(timeIntervalSince1970: lastRead),
                            recognise: { readings += 1; return screen }, page: { $0 == "war" }, other: { handed.append($0) })
        }
        XCTAssertTrue(read("war", lastRead: 0))
        XCTAssertFalse(read("item", lastRead: 0))
        // A frame seen later than this one has been read: the item on it is not put back.
        XCTAssertFalse(read("older item", lastRead: 11))
        XCTAssertEqual(readings, 3)
        XCTAssertEqual(handed, ["item"])
    }

    func testAChangeOverTheLimitIsMovement() {
        // Two shades two steps apart differ 2/255, over the limit of 0.005.
        XCTAssertEqual(stops([0, 2, 0, 2, 0, 2, 0, 2]), [])
    }

    func testASlowDriftIsOneStop() {
        // Each look a step from the one before it, under the limit, however far the page goes: one stop, told once.
        XCTAssertEqual(stops([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]), [3])
    }

    func testDifference() {
        XCTAssertEqual(StopDetector.difference(look(0), look(255)), 1)
        XCTAssertEqual(StopDetector.difference(look(7), look(7)), 0)
        XCTAssertEqual(StopDetector.difference(look(7), [7]), 1)
    }

    /// A page of 150 by 326 with lines and a spacing of its own, seen `down` rows further down.
    private func page(_ seed: Int, spacing: Int = 11, down: Int) -> [UInt8] {
        (0..<326).flatMap { row in
            (0..<150).map { column in
                // Lines of text with words of their own, as a page has: which cells are lit is scattered, without a period.
                let (line, cell) = ((row + down) / spacing, column / 9)
                var mixed = UInt64(line * 1_000 + cell * 7 + seed * 1_000_003) &* 0x9E37_79B9_7F4A_7C15
                mixed = (mixed ^ (mixed >> 29)) &* 0xBF58_476D_1CE4_E5B9
                return (row + down) % spacing < 5 && (mixed >> 40) % 2 == 0 ? 220 : 12
            }
        }
    }

    private func scrolled(_ last: [UInt8], _ next: [UInt8]) -> Bool { StopDetector.change(from: last, to: next, width: 150) < StopDetector.scrollLimit }

    func testAScrolledPageIsToldFromAnother() {
        let here = page(3, down: 200)
        for down in [200, 203, 260, 320, 140] { XCTAssertTrue(scrolled(here, page(3, down: down)), "\(down)") }
        for down in [0, 200, 260] { XCTAssertFalse(scrolled(here, page(5, spacing: 14, down: down)), "\(down)") }
        // Nothing to compare: an empty page, and pictures of two sizes.
        XCTAssertFalse(scrolled(here, [UInt8](repeating: 12, count: 326 * 150)))
        XCTAssertFalse(scrolled(here, [7]))
    }

    func testTheStopBeforeIsKept() {
        var detector = StopDetector()
        for (time, shade) in [0, 0, 0, 0, 90, 90, 90, 90].enumerated() { _ = detector.take(look(UInt8(shade)), at: Double(time) / 10) }
        XCTAssertEqual(detector.before, look(0))
    }
}
