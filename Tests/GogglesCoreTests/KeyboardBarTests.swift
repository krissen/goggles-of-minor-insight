import XCTest
@testable import GogglesCore

final class KeyboardBarTests: XCTestCase {
    func testWhatTheBarShows() {
        XCTAssertEqual(KeyboardBar(name: nil, status: nil), .nothing)
        XCTAssertEqual(KeyboardBar(name: "", status: ", frame 3 at 12:00, 9 text lines"), .nothing)
        XCTAssertEqual(KeyboardBar(name: "190% Thing", status: "frame 3"), .item("190% Thing", nil))
        XCTAssertEqual(KeyboardBar(name: "", status: "unread, frame 3"), .unread)
        for outcome in ItemOutcome.allCases where outcome != .unread {
            XCTAssertEqual(KeyboardBar(name: "Thing", status: outcome.rawValue + ", frame 3"), .item("Thing", outcome))
        }
        XCTAssertEqual(Set(ItemOutcome.allCases.map(\.symbol)).count, ItemOutcome.allCases.count)
        XCTAssertEqual(Set(ItemOutcome.allCases.map(\.spoken)).count, ItemOutcome.allCases.count)
    }

    func testTheIconHasAFieldOfItsOwnBetweenClearAndTheName() {
        XCTAssertEqual(KeyboardBar.parts(clearsBeforeInsert: false, outcome: .assessed), [.clear, .icon, .name])
        XCTAssertEqual(KeyboardBar.parts(clearsBeforeInsert: true, outcome: .assessed), [.icon, .name])
        XCTAssertEqual(KeyboardBar.parts(clearsBeforeInsert: false, outcome: nil), [.clear, .name])
        XCTAssertEqual(KeyboardBar.parts(clearsBeforeInsert: true, outcome: nil), [.name])
    }

    func testEveryOutcomeHasItsIconInTheBar() {
        let icons: [ItemOutcome: String] = [.assessed: "checkmark", .celestial: "star", .scroll: "arrow.down", .unexplained: "questionmark",
                                            .random: "die.face.5", .unlisted: "book.closed", .unassessable: "minus", .unread: "eye.slash"]
        for outcome in ItemOutcome.allCases {
            let bar = KeyboardBar(name: outcome == .unread ? "" : "Thing", status: outcome.rawValue + ", frame 3")
            XCTAssertEqual(bar.outcome?.symbol, icons[outcome], outcome.rawValue)
        }
        XCTAssertNil(KeyboardBar(name: nil, status: nil).outcome)
        XCTAssertNil(KeyboardBar(name: "Thing", status: "frame 3").outcome)
    }

    func testAHideThatNeverEndsWhileTheHostIsInFrontIsAHang() throws {
        var probe = HangProbe()
        probe.appeared()
        let hide = try XCTUnwrap(probe.willHide(inWindow: true))
        XCTAssertTrue(probe.hung(hide))
        probe.hidden()
        XCTAssertFalse(probe.hung(hide))
        XCTAssertNil(probe.willHide(inWindow: false))
        // Left behind by its host, it may be told nothing more.
        let left = try XCTUnwrap(probe.willHide(inWindow: true))
        probe.host(active: false)
        XCTAssertFalse(probe.hung(left))
        probe.host(active: true)
        probe.appeared()
        XCTAssertFalse(probe.hung(left))
    }

    func testARandomItemGivesItsNameAndOutcomeUntilAnotherItemIsRead() {
        var tracker = Tracker(), announcer = Announcer()
        func read(_ page: String) {
            let lines = page.components(separatedBy: " | ")
            _ = announcer.take(tracker.read(lines: lines, whole: lines), items: tracker.items, template: NameTemplate.standard)
        }
        read("Thing | Inventory | Thing | A piece of unknown origin. (This is a randomly generated | item) | STATS | Ward: 54% | DETAILS")
        XCTAssertEqual(announcer.outcome, .random)
        XCTAssertEqual(announcer.insert, "Thing")
        read("Other | Inventory | Other | STATS | Att: 40 | DETAILS")
        XCTAssertEqual(announcer.outcome, .unlisted)
    }
}
