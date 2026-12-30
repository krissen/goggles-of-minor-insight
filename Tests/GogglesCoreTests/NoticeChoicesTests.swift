import XCTest
@testable import GogglesCore

final class NoticeChoicesTests: XCTestCase {
    private let suite = UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!

    override func tearDown() { UserDefaults.standard.removePersistentDomain(forName: suite) }

    func testEveryKindIsSentUntilASwitchIsTurnedOff() {
        for kind in NoticeKind.allCases { XCTAssertTrue(kind.isSent(in: defaults), kind.rawValue) }
    }

    /// Every switch off alone, against every kind.
    func testASwitchSilencesItsKindsAndNoOther() {
        let silenced: [NoticeChoice: Set<NoticeKind>] = [
            .item: [.item], .record: [.record], .raid: [.raid], .captureStopped: [.captureStopped],
            .war: [.warStart, .warList, .warRead, .warAgain, .warScrollAgain, .stop],
            .warStart: [.warStart], .warList: [.warList], .warRead: [.warRead], .warAgain: [.warAgain],
        ]
        for choice in NoticeChoice.allCases {
            defaults.set(false, forKey: choice.key)
            XCTAssertEqual(Set(NoticeKind.allCases.filter { !$0.isSent(in: defaults) }), silenced[choice], choice.rawValue)
            defaults.removeObject(forKey: choice.key)
        }
    }

    func testEachNoticeOfTheWarHasItsKind() {
        let notices: [(WarNotice, NoticeKind)] = [
            (.begun, .warStart), (.ended(.attack), .warList), (.read(pairs: 3), .warRead), (.known(seen: 1, of: 1, open: 0), .warAgain),
            (.changed(1, seen: 1, of: 1, open: 0), .warAgain), (.short(.attack, attack: 1, defence: 2), .warScrollAgain), (.unplaced(1, nil), .warScrollAgain),
        ]
        for (notice, kind) in notices {
            XCTAssertEqual(notice.kind, kind)
            XCTAssertEqual(notice.scrollAgain != nil, kind == .warScrollAgain)
        }
    }
}
