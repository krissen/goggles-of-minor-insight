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
                             ("chartLines", "Global Rank"), ("chartScale", "change"), ("chartRange", "All"), ("warTracker", "example.org"), ("warQuiet", 900.0), ("qualityChoice", "middle")] as [(String, Any)] {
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
        for key in [RaidLog.key, RaidLog.periodsKey, RaidLog.twoKey] { old.set(true, forKey: key) }
        old.set(false, forKey: RaidLog.calendarKey)
        let file = try throughAFile(Choices.current(in: old))
        XCTAssertTrue(file.changesSections(in: new))
        file.restore(to: new)
        XCTAssertTrue(RaidLog.isOn(in: new))
        XCTAssertEqual(Choices.current(in: new), file)
        XCTAssertEqual([file.raidCalendar, file.raidPeriods, file.raidsByTwo], [false, true, true])
        XCTAssertFalse(file.changesSections(in: new))
    }

    func testAKingdomNeverChosenIsNotWritten() throws {
        XCTAssertNil(try throughAFile(Choices.current(in: old)).kingdom)
        XCTAssertFalse(Choices.current(in: old).changesSections(in: new))
    }

    func testAFileFromBeforeChangesNothing() throws {
        new.set(false, forKey: Part.inventory.key)
        let file = try JSONDecoder().decode(Choices.self, from: Data("{}".utf8))
        XCTAssertFalse(file.changesSections(in: new))
        file.restore(to: new)
        XCTAssertEqual(Part.tabs(open: .start, in: new), [.start, .record])
    }
}
