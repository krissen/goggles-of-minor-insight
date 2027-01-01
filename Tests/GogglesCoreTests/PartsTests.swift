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

    func testATappedNoticeOpensThePageOfKingdomThatItIsAbout() {
        for kind in NoticeKind.allCases { XCTAssertNil(KingdomSide.of(kind, in: defaults), kind.rawValue) }
        defaults.set(true, forKey: RaidLog.key)
        defaults.set(true, forKey: Part.kingdom.key)
        let sides: [NoticeKind: KingdomSide] = [.warStart: .war, .warList: .war, .warRead: .war, .warAgain: .war, .warScrollAgain: .war, .stop: .war, .raid: .raids]
        for kind in NoticeKind.allCases { XCTAssertEqual(KingdomSide.of(kind, in: defaults), sides[kind], kind.rawValue) }
    }

    func testATappedNoticeOfTheRecordOpensRecordUnlessItIsOff() {
        defaults.set(true, forKey: RaidLog.key)
        defaults.set(true, forKey: Part.kingdom.key)
        for kind in NoticeKind.allCases { XCTAssertEqual(Part.of(kind, in: defaults), [.record, .recordStop].contains(kind) ? .record : nil, kind.rawValue) }
        defaults.set(false, forKey: Part.record.key)
        for kind in NoticeKind.allCases { XCTAssertNil(Part.of(kind, in: defaults), kind.rawValue) }
    }

    func testASignalAtAStopOpensKingdomForTheWarOnly() {
        defaults.set(true, forKey: Part.kingdom.key)
        XCTAssertEqual(KingdomSide.of(ScrolledPage.war.stop, in: defaults), .war)
        XCTAssertNil(KingdomSide.of(ScrolledPage.record.stop, in: defaults))
        XCTAssertNil(KingdomSide.of(ScrolledPage.item.stop, in: defaults))
    }
}
