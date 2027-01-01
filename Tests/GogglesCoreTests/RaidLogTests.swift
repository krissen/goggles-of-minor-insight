import XCTest
@testable import GogglesCore

final class RaidLogTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        return calendar
    }()

    private func at(_ day: String, _ time: String = "12:00") -> Date {
        try! Date("\(day)T\(time):00+01:00", strategy: .iso8601)
    }

    private func entry(_ day: String, _ time: String = "12:00", cost: Int = 650, duo: Bool = false) -> RaidLog.Entry {
        .init(date: at(day, time), raid: "DRACON", cost: cost, duo: duo)
    }

    private func log(_ entries: [RaidLog.Entry]) -> RaidLog {
        var log = RaidLog()
        for entry in entries { _ = log.add(entry, calendar: calendar) }
        return log
    }

    private func sums(_ log: RaidLog, _ day: String) -> [Decimal] {
        RaidLog.Period.allCases.map { log.sum($0, of: at(day), calendar: calendar) }
    }

    func testSumsByDayWeekAndMonth() {
        // 2026-11-30 is a Monday: the month ends that day, the week goes on into December.
        let log = log([
            entry("2026-11-29", "23:59", cost: 1), entry("2026-11-30", "00:00", cost: 10), entry("2026-11-30", "23:59", cost: 100),
            entry("2026-12-01", "00:00", cost: 1000),
        ])
        XCTAssertEqual(sums(log, "2026-11-29"), [1, 1, 111])
        XCTAssertEqual(sums(log, "2026-11-30"), [110, 1110, 111])
        XCTAssertEqual(sums(log, "2026-12-01"), [1000, 1110, 1000])
        var sunday = calendar
        sunday.firstWeekday = 1
        XCTAssertEqual(log.sum(.week, of: at("2026-11-29"), calendar: sunday), 1111)
    }

    func testADuoCountsHalfAndScrollsApart() {
        var log = log([entry("2026-12-29", duo: true)])
        var scroll = entry("2026-12-29", cost: 1)
        scroll.unit = .scrolls
        XCTAssertNil(log.add(scroll, calendar: calendar))
        XCTAssertEqual(sums(log, "2026-12-29"), [325, 325, 325])
        XCTAssertEqual(log.sum(.day, of: at("2026-12-29"), calendar: calendar, unit: .scrolls), 1)
        XCTAssertNil(log.mark(log.entries[0].id, duo: false, calendar: calendar))
        XCTAssertEqual(sums(log, "2026-12-29"), [650, 650, 650])
    }

    func testHalvesSurviveTheSum() {
        var log = log([entry("2026-12-29", cost: 651, duo: true)])
        for _ in 0..<2 {
            var scroll = entry("2026-12-29", cost: 1, duo: true)
            scroll.unit = .scrolls
            _ = log.add(scroll, calendar: calendar)
        }
        XCTAssertEqual(log.sum(.day, of: at("2026-12-29"), calendar: calendar, unit: .scrolls), 1)
        XCTAssertEqual(sums(log, "2026-12-29")[0], Decimal(651) / 2)
        _ = log.add(entry("2026-12-29", cost: 651, duo: true), calendar: calendar)
        XCTAssertEqual(sums(log, "2026-12-29")[0], 651)
    }

    func testAHalfPassesTheAllowance() {
        var log = RaidLog()
        log.allowance = .init(amount: 650, period: .day)
        XCTAssertNil(log.add(entry("2026-12-29", cost: 1299, duo: true), calendar: calendar))
        XCTAssertNil(log.add(entry("2026-12-29", cost: 1, duo: true), calendar: calendar))
        XCTAssertEqual(sums(log, "2026-12-29")[0], 650)
        XCTAssertEqual(log.add(entry("2026-12-29", cost: 1, duo: true), calendar: calendar)?.sum, Decimal(1301) / 2)
    }

    func testAResetKeepsTheEntriesAndCountsFromThere() {
        var log = log([entry("2026-12-29", "10:00")])
        log.reset(at: at("2026-12-29", "11:00"))
        // The calendar and the periods are shown at the same time, so a new period changes nothing in the calendar.
        XCTAssertEqual(sums(log, "2026-12-29"), [650, 650, 650])
        _ = log.add(entry("2026-12-29", "12:00"), calendar: calendar)
        XCTAssertEqual(sums(log, "2026-12-29"), [1300, 1300, 1300])
        XCTAssertEqual(log.spans.map { RaidLog.orns($0.entries) }, [650, 650])
        XCTAssertEqual(log.entries.count, 2)
    }

    func testTheDaysOfAPeriodAreTheNewestFirst() {
        var log = log([entry("2026-12-27"), entry("2026-12-28", "10:00"), entry("2026-12-28", "20:00"), entry("2026-12-30")])
        // Monday 28 December to Sunday 3 January.
        let week = log.days(.week, of: at("2026-12-30"), calendar: calendar)
        XCTAssertEqual(week.map(\.day), ["2026-12-30", "2026-12-28"].map { calendar.startOfDay(for: at($0)) })
        XCTAssertEqual(week.map { $0.entries.map(\.date) }, [[at("2026-12-30")], [at("2026-12-28", "20:00"), at("2026-12-28", "10:00")]])
        XCTAssertEqual(log.days(.day, of: at("2026-12-29"), calendar: calendar).count, 0)
        log.remove(week[0].entries[0].id)
        XCTAssertEqual(log.days(.week, of: at("2026-12-30"), calendar: calendar).count, 1)
    }

    func testAStepFromTheEndOfAMonthSkipsNoMonth() {
        XCTAssertEqual(RaidLog.Period.month.step(-1, from: at("2027-03-31"), calendar: calendar), at("2027-02-01", "00:00"))
        XCTAssertEqual(RaidLog.Period.month.step(1, from: at("2027-01-31"), calendar: calendar), at("2027-02-01", "00:00"))
    }

    func testTheResetsPartThePeriods() {
        let raids = ["10:00", "12:00", "16:00"].map { entry("2026-12-29", $0) }
        var log = log(raids)
        XCTAssertEqual(log.spans, [.init(start: nil, end: nil, entries: raids)])
        // Two resets with no raid between them leave no empty period, and the one going on is there though empty.
        let resets = ["11:00", "13:00", "14:00", "17:00"].map { at("2026-12-29", $0) }
        for time in resets { log.reset(at: time) }
        XCTAssertEqual(log.spans, [
            .init(start: resets[3], end: nil, entries: []), .init(start: resets[2], end: resets[3], entries: [raids[2]]),
            .init(start: resets[0], end: resets[1], entries: [raids[1]]), .init(start: nil, end: resets[0], entries: [raids[0]]),
        ])
    }

    func testTellsOfAPassedAllowanceOnceAPeriod() {
        var log = RaidLog()
        log.allowance = .init(amount: 1300, period: .day)
        let added = ["10:00", "11:00", "12:00", "13:00"].map { log.add(entry("2026-12-29", $0), calendar: calendar)?.sum }
        // Reaching the allowance is not passing it.
        XCTAssertEqual(added, [nil, nil, 1950, nil])
        XCTAssertNil(log.mark(log.entries[0].id, duo: true, calendar: calendar))
        XCTAssertNil(log.mark(log.entries[0].id, duo: false, calendar: calendar))
        XCTAssertEqual(log.add(entry("2026-12-30", cost: 2000), calendar: calendar)?.sum, 2000)
        log.allowance = .init(amount: 100, period: .week)
        XCTAssertEqual(log.add(entry("2026-12-30"), calendar: calendar)?.sum, 5250)
    }

    func testMarkingSoloCanPassTheAllowance() {
        var log = RaidLog()
        log.allowance = .init(amount: 600, period: .month)
        XCTAssertNil(log.add(entry("2026-12-29", duo: true), calendar: calendar))
        XCTAssertEqual(log.mark(log.entries[0].id, duo: false, calendar: calendar)?.sum, 650)
    }

    func testARowAName() {
        func raid(_ name: String, _ time: String, _ cost: Int, duo: Bool = false) -> RaidLog.Entry {
            .init(date: at("2026-12-29", time), raid: name, cost: cost, duo: duo)
        }
        // The game's capitals and the list's spelling are one raid.
        let entries = [raid("DRACON", "10:00", 650), raid("FOMOR", "11:00", 650), raid("Dracon", "12:00", 650),
                       raid("DRACON", "13:00", 650), raid("FOMOR", "14:00", 650, duo: true)]
        let kinds = RaidLog.kinds(entries, keeping: 2)
        XCTAssertEqual(kinds.map(\.name), ["Dracon", "Fomor"])
        XCTAssertEqual(kinds.map(\.count), [3, 2])
        XCTAssertEqual(kinds.map(\.sum), [1950, 975])
        // A Duo among them: they did not cost the same.
        XCTAssertEqual(kinds.map(\.share), [650, nil])
        XCTAssertEqual(kinds[0].entries, [entries[3], entries[2]])
        XCTAssertEqual(RaidLog.kinds(entries)[0].entries, [entries[3], entries[2], entries[0]])
    }

    func testTheRowsStandInTheOrderAskedFor() {
        func raid(_ name: String, _ time: String, _ cost: Int = 650, duo: Bool = false) -> RaidLog.Entry {
            .init(date: at("2026-12-29", time), raid: name, cost: cost, duo: duo)
        }
        var log = self.log([raid("Dracon", "10:00"), raid("Scruug", "11:00", 1300), raid("Dracon", "12:00"), raid("Aries", "13:00", 2300, duo: true)])
        // Added after the later ones, as from a file or by hand: the time counts, not the place in the log.
        _ = log.merge(self.log([raid("Fomor", "09:00")]))
        _ = log.add(raid("Fomor", "11:30"), calendar: calendar)
        _ = log.add(raid("Aries", "08:00", 150), calendar: calendar)
        func names(_ order: RaidLog.Order) -> [String] { RaidLog.kinds(log.entries, order: order).map(\.name) }
        XCTAssertEqual(names(.latest), ["Aries", "Dracon", "Fomor", "Scruug"])
        // Alike in number, by name.
        XCTAssertEqual(names(.most), ["Aries", "Dracon", "Fomor", "Scruug"])
        // 1150 + 150 with the Duo; Dracon, Fomor and Scruug 1300 each, the latest first.
        XCTAssertEqual(names(.spent), ["Aries", "Dracon", "Fomor", "Scruug"])
        XCTAssertEqual(names(.alphabetical), ["Aries", "Dracon", "Fomor", "Scruug"])
        _ = log.add(raid("Balor", "14:00", 5000, duo: true), calendar: calendar)
        _ = log.add(raid("Scruug", "07:00", 1300), calendar: calendar)
        XCTAssertEqual(names(.latest), ["Balor", "Aries", "Dracon", "Fomor", "Scruug"])
        XCTAssertEqual(names(.most), ["Aries", "Dracon", "Fomor", "Scruug", "Balor"])
        XCTAssertEqual(names(.spent), ["Scruug", "Balor", "Aries", "Dracon", "Fomor"])
        XCTAssertEqual(names(.alphabetical), ["Aries", "Balor", "Dracon", "Fomor", "Scruug"])
        XCTAssertEqual(RaidLog.kinds(log.entries, keeping: 1, order: .latest)[3].entries[0].date, at("2026-12-29", "11:30"))
    }

    func testRemovingAllLeavesAsInANewApp() {
        var log = self.log([entry("2026-12-28"), entry("2026-12-29", "09:00")])
        let id = log.entries[0].id
        log.reset(at: at("2026-12-29"))
        log.restartTotal(at: at("2026-12-29"), calendar: calendar)
        log.removeAll()
        XCTAssertEqual(log, RaidLog())
        // A button of a notice sent before.
        XCTAssertNil(log.mark(id, duo: true, calendar: calendar))
    }

    func testStartingTheTotalAgainRemovesNoRaid() throws {
        var log = log([entry("2026-12-28"), entry("2026-12-29", "09:00"), entry("2026-12-29", "15:00")])
        let before = log
        log.restartTotal(at: at("2026-12-29"), calendar: calendar)
        XCTAssertEqual(log.entries, before.entries)
        XCTAssertEqual(log.counted, Array(before.entries.dropFirst()))
        XCTAssertEqual(try JSONDecoder().decode(RaidLog.self, from: JSONEncoder().encode(log)), log)
        // A file from before the restart does not undo it.
        _ = log.merge(before)
        XCTAssertEqual(log.counted.count, 2)
    }

    /// raids.json as the versions before Total wrote it.
    func testReadsAFileWithoutTheStartOfTheTotal() throws {
        let file = #"{"version":1,"noticed":[],"resets":[],"entries":[{"id":"00000000-0000-0000-0000-000000000001","date":800000000,"raid":"DRACON","cost":650,"unit":"orns","duo":false,"byHand":false,"berserk":false}]}"#
        let log = try JSONDecoder().decode(RaidLog.self, from: Data(file.utf8))
        XCTAssertNil(log.totalFrom)
        XCTAssertEqual(log.counted.count, 1)
    }

    func testSurvivesCoding() throws {
        var log = log([entry("2026-12-29", duo: true)])
        log.allowance = .init(amount: 100, period: .day)
        _ = log.add(entry("2026-12-29"), calendar: calendar)
        log.reset(at: at("2026-12-28"))
        XCTAssertEqual(try JSONDecoder().decode(RaidLog.self, from: JSONEncoder().encode(log)), log)
    }

    func testAnImportAddsWhatIsNotThere() {
        var mine = log([entry("2026-12-29")])
        var theirs = mine
        _ = theirs.add(entry("2026-12-28"), calendar: calendar)
        theirs.reset(at: at("2026-12-01"))
        mine.reset(at: at("2026-12-02"))
        theirs.allowance = .init(amount: 100, period: .day)
        XCTAssertEqual(mine.merge(theirs), 1)
        XCTAssertEqual(mine.merge(theirs), 0)
        XCTAssertEqual(mine.entries.map(\.date), [at("2026-12-28"), at("2026-12-29")])
        XCTAssertEqual(mine.resets, [at("2026-12-01"), at("2026-12-02")])
        XCTAssertEqual(mine.allowance, theirs.allowance)
    }

    func testLinesLeaveOutATypedName() {
        let typed = RaidLog.Entry(date: at("2026-12-29"), raid: "Alder's raid", cost: 650, byHand: true)
        XCTAssertEqual(RaidLog.addedLine(typed), "raid: added by hand, 650 orns")
        XCTAssertEqual(RaidReader.Event.notCounted(raid: "DRACON", .otherName("FOMOR")).line,
                       "raid: DRACON not counted: the cost page was of FOMOR")
    }
}
