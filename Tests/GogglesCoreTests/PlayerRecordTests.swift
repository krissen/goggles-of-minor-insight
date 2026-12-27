import XCTest
@testable import GogglesCore

final class PlayerRecordTests: XCTestCase {
    /// The screen as the text reader gives it: all labels first, then the values, each with its height.
    private let screen: [(y: Double, text: String)] = [
        (0.113, "PLAYER"), (0.169, "Level"), (0.203, "Ascension Level"), (0.238, "Kingdom"), (0.271, "Faction"),
        (0.305, "Class"), (0.339, "Date created"), (0.374, "Playtime"), (0.428, "RANKINGS"),
        (0.483, "Global Rank"), (0.520, "Regional rank"), (0.556, "Competitive rank"), (0.600, "EQUIPMENT"),
        (0.171, "120"), (0.205, "7"), (0.240, "Testhold"), (0.273, "Frozenguard"), (0.307, "Mage • Seer"),
        (0.341, "2024-01-02"), (0.376, "12d, 3h"), (0.486, "#4 321"), (0.521, "#87"), (0.559, "#1 005"),
    ]

    func testRanksAndDetailsArePairedByHeight() throws {
        let record = try XCTUnwrap(PlayerRecord(rows: screen))
        XCTAssertEqual([record.global, record.regional, record.competitive], [4321, 87, 1005])
        XCTAssertEqual(record.level, 120)
        XCTAssertEqual(record.ascension, 7)
        XCTAssertEqual(record.kingdom, "Testhold")
        XCTAssertEqual(record.playerClass, "Mage • Seer")
        XCTAssertEqual(record.playtime, "12d, 3h")
    }

    func testAScreenScrolledHalfwayGivesNothing() {
        // The last rank is below the edge: two ranks are not a measurement.
        XCTAssertNil(PlayerRecord(rows: screen.filter { $0.text != "#1 005" }))
        XCTAssertNil(PlayerRecord(rows: screen.filter { $0.text != "RANKINGS" }))
    }

    func testANumberWithoutItsSignIsNotARank() {
        XCTAssertNil(PlayerRecord(rows: screen.map { $0.text == "#87" ? ($0.y, "87") : $0 }))
    }

    func testRanksAloneAreEnough() throws {
        let record = try XCTUnwrap(PlayerRecord(rows: screen.filter { $0.y > 0.4 }))
        XCTAssertEqual(record.global, 4321)
        XCTAssertNil(record.level)
    }

    func testOneMeasurementADay() {
        var log = RankLog()
        log.add(.init(day: "2026-01-02", record: PlayerRecord(global: 10, regional: 2, competitive: 5)))
        log.add(.init(day: "2026-01-01", record: PlayerRecord(global: 12, regional: 3, competitive: 6)))
        log.add(.init(day: "2026-01-02", record: PlayerRecord(global: 9, regional: 2, competitive: 5)))
        XCTAssertEqual(log.measurements.map(\.day), ["2026-01-01", "2026-01-02"])
        XCTAssertEqual(log.measurements.last?.record.global, 9)
    }

    func testImportOfTheOldFile() {
        var log = RankLog()
        log.add(.init(day: "2025-03-02", record: PlayerRecord(global: 1, regional: 1, competitive: 1), region: "Here"))
        let unread = log.importCSV("Date;Global;Regional;Competitive;\n2025-03-01;700;30;120;\n2025-03-02;699;30;121;\n2025-03-03;No match;No match;No match;\n\n")
        XCTAssertEqual(unread, ["2025-03-03;No match;No match;No match;"])
        XCTAssertEqual(log.measurements.map(\.day), ["2025-03-01", "2025-03-02"])
        XCTAssertEqual(log.measurements[0].record.regional, 30)
        // The day the app had read itself is kept.
        XCTAssertEqual(log.measurements[1].region, "Here")
    }

    func testTheLogSurvivesBeingSaved() throws {
        var log = RankLog()
        log.add(.init(day: "2026-01-02", record: try XCTUnwrap(PlayerRecord(rows: screen)), latitude: 59.4, longitude: 13.5))
        XCTAssertEqual(try JSONDecoder().decode(RankLog.self, from: JSONEncoder().encode(log)), log)
    }

    /// The player's own file, when it is on this machine.
    func testThePlayersOwnFileIsReadWhole() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("local/rank/orna_rank.csv")
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { throw XCTSkip("no local rank file") }
        var log = RankLog()
        XCTAssertEqual(log.importCSV(text), [])
        XCTAssertEqual(log.measurements.count, 80)
        XCTAssertEqual(log.measurements.first?.day, "2024-08-14")
    }
}
