import XCTest
@testable import GogglesCore

/// A phone's readings of 2027-01-01 that told "No stat on the screen gives a quality." of items that have one: a page
/// read while the list was sliding away, and one under the game's question before a dismantle.
final class HalfReadItemTests: XCTestCase {
    private var tracker = Tracker()
    private var announcer = Announcer()

    private func see(_ tick: Int, still: Bool = false) throws -> Announcer.Notice? {
        let file = try XCTUnwrap(Bundle.module.url(forResource: "item-half-read", withExtension: "tsv"))
        let row = try XCTUnwrap(String(contentsOf: file, encoding: .utf8).split(separator: "\n").first { $0.hasPrefix("\(tick)\t") })
        let fields = row.split(separator: "\t")
        let covered = try XCTUnwrap(Int(fields[1]))
        let found = fields[2].components(separatedBy: " | ").dropFirst(covered)
        let lines = found.map { $0.hasPrefix("~") ? String($0.dropFirst()) : $0 }
        let reading = tracker.read(lines: lines, whole: found.filter { !$0.hasPrefix("~") }, underNotice: covered > 0)
        return announcer.take(reading, items: tracker.items, template: NameTemplate.standard, still: still)
    }

    override func setUpWithError() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
    }

    func testTheQuestionBeforeADismantleLeavesTheItemAsItWas() throws {
        XCTAssertNil(try see(310))
        XCTAssertEqual(try see(311)?.title, "100% High Draconian Armor")
        XCTAssertNil(try see(312))
        let held = tracker.held
        XCTAssertNil(try see(313))
        XCTAssertEqual(tracker.held, held)
        XCTAssertFalse(announcer.doubtful)
        XCTAssertEqual(announcer.insert, "100% High Draconian Armor")
        XCTAssertEqual(announcer.outcome, .assessed)
        XCTAssertNil(try see(314))
        // An item with no stats in the catalog is told at once: its name decides that.
        XCTAssertEqual(try see(315)?.detail, "The catalog has no stats for this item.")
    }

    func testAPageReadInMovementIsNotToldBeforeASecondReading() throws {
        XCTAssertNil(try see(347))
        XCTAssertNil(try see(348))
        XCTAssertTrue(announcer.doubtful)
        XCTAssertNil(announcer.outcome)
        XCTAssertEqual(announcer.insert, "")
        XCTAssertEqual(try see(349)?.title, "95% Ember-Plumed Greaves")
        XCTAssertFalse(announcer.doubtful)
        XCTAssertNil(try see(350))
    }

    func testASecondReadingThatSaysTheSameIsTold() throws {
        XCTAssertNil(try see(348))
        XCTAssertEqual(try see(348)?.detail, "No stat on the screen gives a quality.")
        XCTAssertEqual(announcer.outcome, .unassessable)
        XCTAssertFalse(announcer.doubtful)
    }

    func testAScreenshotIsToldAtOnce() throws {
        XCTAssertEqual(try see(348, still: true)?.detail, "No stat on the screen gives a quality.")
    }
}
