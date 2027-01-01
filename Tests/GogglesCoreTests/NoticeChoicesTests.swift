import XCTest
@testable import GogglesCore

final class NoticeChoicesTests: XCTestCase {
    private let suite = UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!

    override func tearDown() { UserDefaults.standard.removePersistentDomain(forName: suite) }

    func testEveryKindIsSentUntilASwitchIsTurnedOff() {
        defaults.set("silent", forKey: NoticeKind.stopSignalKey)
        for kind in NoticeKind.allCases { XCTAssertTrue(kind.isSent(in: defaults), kind.rawValue) }
    }

    /// Every switch off alone, against every kind.
    func testASwitchSilencesItsKindsAndNoOther() {
        defaults.set("silent", forKey: NoticeKind.stopSignalKey)
        let silenced: [NoticeChoice: Set<NoticeKind>] = [
            .item: [.item, .itemStop], .record: [.record, .recordStop], .raid: [.raid], .captureStopped: [.captureStopped],
            .war: [.warStart, .warList, .warRead, .warAgain, .warScrollAgain, .stop],
            .warStart: [.warStart], .warList: [.warList], .warRead: [.warRead], .warAgain: [.warAgain],
        ]
        for choice in NoticeChoice.allCases {
            defaults.set(false, forKey: choice.key)
            XCTAssertEqual(Set(NoticeKind.allCases.filter { !$0.isSent(in: defaults) }), silenced[choice], choice.rawValue)
            defaults.removeObject(forKey: choice.key)
        }
    }

    func testNoticesAboutStopsNeedASignalAndThePagesOwnSwitch() {
        for (page, choice) in [(ScrolledPage.war, NoticeChoice.war), (.record, .record), (.item, .item)] {
            for on in [true, false] {
                defaults.set(on, forKey: choice.key)
                for signal in [nil, "none", "silent", "sound", "vibration"] {
                    defaults.set(signal, forKey: NoticeKind.stopSignalKey)
                    let chosen = signal != nil && signal != "none"
                    XCTAssertEqual(page.stop.isSent(in: defaults), on && chosen, "\(page) \(on) \(signal ?? "unchosen")")
                }
            }
            defaults.removeObject(forKey: choice.key)
        }
    }

    func testMissedStopsOfTheWarAreToldWithoutASignal() {
        for war in [true, false] {
            defaults.set(war, forKey: NoticeChoice.war.key)
            for signal in [nil, "none", "silent", "sound", "vibration"] {
                defaults.set(signal, forKey: NoticeKind.stopSignalKey)
                XCTAssertEqual(NoticeKind.warScrollAgain.isSent(in: defaults), war, "\(war) \(signal ?? "unchosen")")
            }
        }
    }

    func testOnlyAPageThatIsReadVibratesAndOnlyWhenChosen() {
        XCTAssertFalse(NoticeKind.warRead.vibrates(in: defaults))
        defaults.set(true, forKey: NoticeKind.warReadVibrationKey)
        XCTAssertEqual(NoticeKind.allCases.filter { $0.vibrates(in: defaults) }, [.item, .record, .warRead])
        for choice in [NoticeChoice.war, .warRead] {
            defaults.set(false, forKey: choice.key)
            XCTAssertFalse(NoticeKind.warRead.vibrates(in: defaults), choice.rawValue)
            defaults.removeObject(forKey: choice.key)
        }
    }

    func testEachNoticeOfTheWarHasItsKind() {
        let notices: [(WarNotice, NoticeKind)] = [
            (.begun, .warStart), (.ended(.attack), .warList), (.read(pairs: 3), .warRead), (.already(read: .now, closed: false), .warAgain), (.known(seen: 1, of: 1, open: 0), .warAgain),
            (.changed(1, seen: 1, of: 1, open: 0), .warAgain), (.short(.attack, attack: 1, defence: 2), .warScrollAgain), (.unplaced(1, nil), .warScrollAgain),
        ]
        for (notice, kind) in notices {
            XCTAssertEqual(notice.kind, kind)
            XCTAssertEqual(notice.scrollAgain != nil, kind == .warScrollAgain)
        }
    }
}
