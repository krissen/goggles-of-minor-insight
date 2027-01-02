import XCTest
@testable import GogglesCore

final class ChoicesTests: XCTestCase {
    private let suites = [UUID().uuidString, UUID().uuidString]
    private lazy var old = UserDefaults(suiteName: suites[0])!
    private lazy var new = UserDefaults(suiteName: suites[1])!

    override func tearDown() { for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) } }

    private func throughAFile(_ choices: Choices) throws -> Choices {
        try JSONDecoder().decode(Choices.self, from: JSONEncoder().encode(choices))
    }

    func testTheSectionsGoThroughAFile() throws {
        old.set(false, forKey: Part.record.key)
        old.set(true, forKey: Part.kingdom.key)
        let file = try throughAFile(Choices.current(in: old))
        XCTAssertTrue(file.changesSections(in: new))
        file.restore(to: new)
        XCTAssertEqual(Part.tabs(open: .start, in: new), [.start, .inventory, .kingdom])
        XCTAssertFalse(file.changesSections(in: new))
    }

    func testTheOtherSettingsGoThroughAFile() throws {
        for (key, value) in [("captureByStops", false), ("stopHold", 0.5), ("stopLimit", 0.01), ("stopSignal", "vibration"),
                             ("chartLines", "Global Rank"), ("chartScales", "EVENTS=values"), ("chartRange", "All"), ("warTracker", "example.org"), ("quietAfterReading", 900.0), ("qualityChoice", "middle")] as [(String, Any)] {
            old.set(value, forKey: key)
        }
        let file = try throughAFile(Choices.current(in: old))
        file.restore(to: new)
        XCTAssertEqual(Choices.current(in: new), file)
        XCTAssertEqual([file.captureByStops.map(String.init(describing:)), file.stopSignal, file.warTracker], ["false", "vibration", "example.org"])
        XCTAssertEqual(new.double(forKey: "stopHold"), 0.5)
    }

    func testTheRaidCountGoesThroughAFile() throws {
        XCTAssertNil(try throughAFile(Choices.current(in: old)).raids)
        for key in [RaidLog.key, RaidLog.Pane.week.key, RaidLog.duoKey] { old.set(true, forKey: key) }
        old.set(false, forKey: RaidLog.Pane.day.key)
        let file = try throughAFile(Choices.current(in: old))
        XCTAssertTrue(file.changesSections(in: new))
        file.restore(to: new)
        XCTAssertTrue(RaidLog.isOn(in: new))
        XCTAssertEqual(Choices.current(in: new), file)
        XCTAssertEqual(file.raidViews, ["day": false, "week": true])
        XCTAssertEqual(file.raidsDuo, true)
        XCTAssertEqual(RaidLog.Pane.allCases.filter { $0.isOn(in: new) }, [.week, .period, .total])
        XCTAssertFalse(file.changesSections(in: new))
    }

    func testTheRaidOrdersGoThroughAFile() throws {
        // Never chosen, they are not written, and a file without them leaves the app's.
        XCTAssertNil(Choices.current(in: old).raidOrderInDay)
        new.set("spent", forKey: RaidLog.Order.dayKey)
        try throughAFile(Choices.current(in: old)).restore(to: new)
        XCTAssertEqual(new.string(forKey: RaidLog.Order.dayKey), "spent")
        old.set("most", forKey: RaidLog.Order.dayKey)
        old.set("alphabetical", forKey: RaidLog.Order.spanKey)
        try throughAFile(Choices.current(in: old)).restore(to: new)
        XCTAssertEqual([RaidLog.Order.dayKey, RaidLog.Order.spanKey].map { new.string(forKey: $0) }, ["most", "alphabetical"])
    }

    /// An export from before the views: the two switches it holds are no longer read.
    func testReadsTheRaidSwitchesOfAnEarlierExport() throws {
        let file = try JSONDecoder().decode(Choices.self, from: Data(#"{"raids":true,"raidCalendar":false,"raidPeriods":true,"raidsDuo":true}"#.utf8))
        XCTAssertEqual([file.raids, file.raidsDuo], [true, true])
        XCTAssertNil(file.raidViews)
    }

    func testTheNoticeSwitchesGoThroughAFile() throws {
        old.set(false, forKey: NoticeChoice.war.key)
        old.set(false, forKey: NoticeChoice.captureStopped.key)
        try throughAFile(Choices.current(in: old)).restore(to: new)
        XCTAssertEqual(NoticeChoice.allCases.filter { !$0.isOn(in: new) }, [.war, .captureStopped])
    }

    func testHowAStopAndAReadWarAreToldGoesThroughAFile() throws {
        old.set("whenRead", forKey: "stopSignalTime")
        old.set("twice", forKey: "stopVibration")
        old.set(true, forKey: NoticeKind.warReadVibrationKey)
        old.set(false, forKey: NoticeKind.stopSignalInReadWarKey)
        try throughAFile(Choices.current(in: old)).restore(to: new)
        XCTAssertEqual(new.object(forKey: NoticeKind.stopSignalInReadWarKey) as? Bool, false)
        XCTAssertEqual(new.string(forKey: "stopSignalTime"), "whenRead")
        XCTAssertEqual(new.string(forKey: "stopVibration"), "twice")
        XCTAssertTrue(new.bool(forKey: NoticeKind.warReadVibrationKey))
    }

    func testAKingdomNeverChosenIsNotWritten() throws {
        XCTAssertNil(try throughAFile(Choices.current(in: old)).kingdom)
        XCTAssertFalse(Choices.current(in: old).changesSections(in: new))
    }

    /// An export from before each preset had its own scale: the one choice it holds is no longer read.
    func testReadsTheOneScaleOfAnEarlierExport() throws {
        let file = try JSONDecoder().decode(Choices.self, from: Data(#"{"chartScale":"change","chartRange":"All"}"#.utf8))
        file.restore(to: new)
        XCTAssertEqual(new.string(forKey: "chartRange"), "All")
        XCTAssertNil(new.string(forKey: "chartScale"))
    }

    func testAFileFromBeforeChangesNothing() throws {
        new.set(false, forKey: Part.inventory.key)
        let file = try JSONDecoder().decode(Choices.self, from: Data("{}".utf8))
        XCTAssertFalse(file.changesSections(in: new))
        file.restore(to: new)
        XCTAssertEqual(Part.tabs(open: .start, in: new), [.start, .record])
    }
}
