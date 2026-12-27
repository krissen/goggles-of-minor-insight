import XCTest
@testable import GogglesCore

final class ImportTests: XCTestCase {
    private let offsets = ["a": [1.0, 2.0]]

    private func loss(phone: [String: [Double]], file: [String: [Double]]?, fileTouches: [Int]? = [7]) -> CalibrationLoss? {
        CalibrationLoss.of(phone: phone, layout: "English", touches: [7], rounds: 1,
                           file: file, fileLayout: nil, fileTouches: fileTouches, fileRounds: nil)
    }

    func testAnEmptyCalibrationRemovesAndAnAbsentOneDoesNot() {
        XCTAssertEqual(loss(phone: offsets, file: [:]), .removed)
        XCTAssertNil(loss(phone: offsets, file: nil))
        XCTAssertNil(loss(phone: [:], file: offsets))
        XCTAssertNil(loss(phone: [:], file: [:]))
    }

    func testAnotherCalibrationReplacesAndTheSameDoesNot() {
        XCTAssertEqual(loss(phone: offsets, file: ["a": [1, 3]]), .replaced)
        XCTAssertEqual(loss(phone: offsets, file: offsets, fileTouches: []), .replaced)
        XCTAssertNil(loss(phone: offsets, file: offsets))
        XCTAssertNil(loss(phone: offsets, file: offsets, fileTouches: nil))
    }

    private func log(_ days: (String, [String: String])..., place: Double? = nil) -> RankLog {
        var log = RankLog()
        for (day, stats) in days {
            var one = RankLog()
            _ = one.importCSV("\(day);1;1;1")
            var file = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(one)) as! [String: Any]
            var measurement: [String: Any] = ["day": day, "stats": stats]
            if let place { (measurement["latitude"], measurement["longitude"]) = (place, place) }
            file["measurements"] = [measurement]
            log.merge(try! JSONDecoder().decode(RankLog.self, from: JSONSerialization.data(withJSONObject: file)))
        }
        return log
    }

    func testADayThatDiffersIsCountedAndThenTheFileWins() {
        var phone = log(("2026-01-01", ["Global Rank": "#5", "Wins": "3"]), ("2026-01-02", ["Wins": "4"]), place: 59)
        let file = log(("2026-01-01", ["Global Rank": "#6", "Wins": "3"]), ("2026-01-03", ["Wins": "9"]))
        XCTAssertEqual(phone.daysLost(to: file, wholeDays: true), 1)
        phone.merge(file)
        XCTAssertEqual(phone.measurements.map(\.day), ["2026-01-01", "2026-01-02", "2026-01-03"])
        XCTAssertEqual(phone.measurements[0].number(RankLog.global), 6)
        XCTAssertEqual(phone.measurements[0].latitude, 59)
    }

    func testNothingIsLostToTheSameDaysOrToDaysWithMore() {
        let phone = log(("2026-01-01", ["Wins": "3"]))
        XCTAssertEqual(phone.daysLost(to: phone, wholeDays: true), 0)
        XCTAssertEqual(phone.daysLost(to: log(("2026-01-01", ["Wins": "3", "Losses": "1"])), wholeDays: true), 0)
        XCTAssertEqual(phone.daysLost(to: log(("2026-01-02", ["Wins": "8"])), wholeDays: true), 0)
        XCTAssertEqual(phone.daysLost(to: log(("2026-01-01", ["Losses": "1"])), wholeDays: true), 1)
    }

    func testAListOfRanksChangesOnlyItsValues() {
        var phone = log(("2026-01-01", ["Global Rank": "#2 516", "Wins": "3"]))
        var same = RankLog(), other = RankLog()
        _ = same.importCSV("2026-01-01;2516;30;120")
        _ = other.importCSV("2026-01-01;9;30;120")
        XCTAssertEqual(phone.daysLost(to: same, wholeDays: false), 0)
        XCTAssertEqual(phone.daysLost(to: other, wholeDays: false), 1)
        phone.merge(other, wholeDays: false)
        XCTAssertEqual(phone.measurements[0].number(RankLog.global), 9)
        XCTAssertEqual(phone.measurements[0].number("Wins"), 3)
        XCTAssertEqual(phone.measurements[0].number(RankLog.regional), 30)
    }
}
