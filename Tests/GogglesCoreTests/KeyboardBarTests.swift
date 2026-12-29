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

    func testTheProbeClosesOnlyAKeyboardThatWasUpAllAlong() {
        func returns(_ events: (inout DismissProbe) -> Void, on: Bool = true, inWindow: Bool = true) -> String? {
            var probe = DismissProbe()
            events(&probe)
            return probe.hostReturns(on: on, inWindow: inWindow)
        }
        let left: (inout DismissProbe) -> Void = { $0.appeared(); $0.hostResigns() }
        XCTAssertNil(returns(left))
        XCTAssertEqual(returns(left, on: false), "the switch is off")
        XCTAssertEqual(returns(left, inWindow: false), "in no window")
        XCTAssertEqual(returns { $0.appeared() }, "the host was not seen to leave")
        XCTAssertEqual(returns { $0.hostResigns() }, "not up when the host left")
        XCTAssertEqual(returns { $0.appeared(); $0.willDisappear(); $0.hostResigns() }, "not up when the host left")
        XCTAssertEqual(returns { $0.appeared(); $0.hostResigns(); $0.willDisappear() }, "told it was going in between")
        // One return uses up one leaving.
        var probe = DismissProbe()
        left(&probe)
        _ = probe.hostReturns(on: true, inWindow: true)
        XCTAssertNotNil(probe.hostReturns(on: true, inWindow: true))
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
