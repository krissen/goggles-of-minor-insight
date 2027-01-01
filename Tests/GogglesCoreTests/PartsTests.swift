import XCTest
@testable import GogglesCore

final class PartsTests: XCTestCase {
    private let suite = UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    func testANewPlayerHasNoKingdomTab() {
        XCTAssertEqual(Part.tabs(open: .start, in: defaults), [.start, .inventory, .record])
    }

    func testAPartTurnedOffHasNoTabAndStartStays() {
        defaults.set(false, forKey: Part.inventory.key)
        defaults.set(false, forKey: Part.record.key)
        defaults.set(false, forKey: Part.start.key)
        XCTAssertEqual(Part.tabs(open: .start, in: defaults), [.start])
    }

    func testTheRaidsAloneGiveKingdomItsTab() {
        defaults.set(true, forKey: RaidLog.key)
        XCTAssertEqual(Part.tabs(open: .start, in: defaults), [.start, .inventory, .record, .kingdom])
        // The war is still not scanned.
        XCTAssertFalse(Part.kingdom.isOn(in: defaults))
    }

    func testTheOpenTabStaysUntilItIsLeft() {
        defaults.set(false, forKey: Part.record.key)
        XCTAssertEqual(Part.tabs(open: .record, in: defaults), [.start, .inventory, .record])
        XCTAssertFalse(Part.record.isOn(in: defaults))
    }

    func testSavedWarsTurnKingdomOnForAPlayerWhoHasNotChosen() {
        Part.adopt(hasWars: false, in: defaults)
        XCTAssertFalse(Part.kingdom.isOn(in: defaults))
        Part.adopt(hasWars: true, in: defaults)
        XCTAssertTrue(Part.kingdom.isOn(in: defaults))
        // The last war removed: the choice stands.
        Part.adopt(hasWars: false, in: defaults)
        XCTAssertTrue(Part.kingdom.isOn(in: defaults))
    }

    func testAKingdomTurnedOffStaysOffWhateverIsImported() {
        defaults.set(false, forKey: Part.kingdom.key)
        Part.adopt(hasWars: true, in: defaults)
        XCTAssertFalse(Part.kingdom.isOn(in: defaults))
    }

    func testATappedNoticeOpensItsPageOfKingdomWhenThatPartIsOn() {
        XCTAssertNil(KingdomSide.of(notice: "raid", in: defaults))
        XCTAssertNil(KingdomSide.of(notice: "war", in: defaults))
        defaults.set(true, forKey: RaidLog.key)
        defaults.set(true, forKey: Part.kingdom.key)
        XCTAssertEqual(KingdomSide.of(notice: "raid", in: defaults), .raids)
        for id in ["war", "stop", "stops-read"] { XCTAssertEqual(KingdomSide.of(notice: id, in: defaults), .war, id) }
        XCTAssertNil(KingdomSide.of(notice: "rank", in: defaults))
        XCTAssertNil(KingdomSide.of(notice: "capture-stopped", in: defaults))
    }
}
