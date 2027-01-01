import XCTest
@testable import GogglesCore

/// What the rows of Start say: read, unfinished, and when the mark of an unfinished one goes.
final class LastReadTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        return calendar
    }()
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 12, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    func testWhen() {
        func when(_ date: Date, timed: Bool = true) -> String { LastRead("", isLeft: false, date: date, timed: timed).when(now: self.date(31, 0, 5), calendar: calendar) }
        XCTAssertTrue(when(date(31, 0, 1)).hasPrefix("today "))
        XCTAssertTrue(when(date(30, 23, 59)).hasPrefix("yesterday "))
        XCTAssertEqual(when(date(31, 0), timed: false), "today")
        XCTAssertEqual(when(date(30, 0), timed: false), "yesterday")
        XCTAssertTrue(when(date(28, 10)).contains("28"))
        XCTAssertFalse(when(date(28, 10)).contains("2026"))
        XCTAssertTrue(when(date(28, 10, year: 2025)).contains("2025"))
    }

    // MARK: Raids

    func testTheRaidRowNamesTheLatestRaidThatWasRead() {
        XCTAssertNil(RaidLog().lastRead)
        var log = RaidLog()
        _ = log.add(RaidLog.Entry(date: date(31, 12), raid: "SCRUUG", cost: 1300), calendar: calendar)
        _ = log.add(RaidLog.Entry(date: date(30, 12), raid: "MORRIGAN", cost: 900), calendar: calendar)
        _ = log.add(RaidLog.Entry(date: date(31, 13), raid: "Added", cost: 5, byHand: true), calendar: calendar)
        XCTAssertEqual(log.lastRead?.what, "Scruug, \(1300.formatted()) orns")
        XCTAssertEqual(log.lastRead?.isLeft, false)
        // A shared raid shows the player's own part, an odd cost with its half, as on the raid page.
        for (cost, part) in [(1300, Decimal(650)), (1301, Decimal(1301) / 2)] {
            _ = log.add(RaidLog.Entry(date: date(31, cost - 1286), raid: "SCRUUG", cost: cost, duo: true), calendar: calendar)
            XCTAssertEqual(log.lastRead?.what, "Scruug, \(part.formatted()) orns")
        }
    }

    // MARK: Items

    func testAnItemIsUnfinishedOnlyWhileItsQualityWaitsForSlots() {
        for outcome in ItemOutcome.allCases {
            let last = LastItem(name: "Balor Helmet", outcome: outcome, read: date(31, 12)).lastRead
            XCTAssertEqual(last.isLeft, outcome == .scroll, outcome.rawValue)
            XCTAssertEqual(last.what, outcome == .scroll ? "Balor Helmet has no quality yet. Scroll slowly down to Slots in the game." : "Balor Helmet")
        }
    }

    func testTheItemIsKeptAndAnOlderFileDoesNotReplaceIt() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "LastReadTests"))
        defer { defaults.removePersistentDomain(forName: "LastReadTests") }
        XCTAssertNil(LastItem.load(from: defaults))
        let waiting = LastItem(name: "Balor Helmet", outcome: .scroll, read: date(31, 12)), read = LastItem(name: "172% Balor Helmet", outcome: .assessed, read: date(31, 13))
        waiting.restore(in: defaults)
        XCTAssertEqual(LastItem.load(from: defaults), waiting)
        read.save(in: defaults)
        waiting.restore(in: defaults)
        XCTAssertEqual(LastItem.load(from: defaults), read)
        // An outcome of a later build is an item read, and no fault of the file.
        let later = try JSONDecoder().decode(LastItem.self, from: Data(#"{"name":"Lute","became":"sung","read":0}"#.utf8))
        XCTAssertFalse(later.lastRead.isLeft)
    }

    // MARK: Player record

    private func screen(_ heading: String?, _ rows: [(String, String)]) -> PlayerScreen {
        var all: [(left: Double, right: Double, y: Double, text: String)] = []
        for (at, row) in rows.enumerated() {
            let y = 0.2 + Double(at) / 10
            all.append((0.1, 0.3, y, row.0))
            all.append((0.8, 0.96, y, row.1))
        }
        if let heading { all.append((0.4, 0.6, 0.1, heading)) }
        return PlayerScreen(rows: all)
    }
    private var player: PlayerScreen { screen("PLAYER", [("Level", "120")]) }
    private var ranks: PlayerScreen { screen("RANKINGS", [("Global Rank", "#4 321"), ("Regional rank", "#87"), ("Competitive rank", "#1 005")]) }
    private var end: PlayerScreen { screen("STATISTICS", [("Monsters slain", "9 876")]) }

    func testARecordIsUnfinishedUntilItsLastSectionIsSeen() throws {
        var log = RankLog()
        func last(_ now: Date) throws -> LastRead { try XCTUnwrap(log.lastRead(now: now, calendar: calendar)) }
        XCTAssertNil(log.lastRead(now: date(31, 12), calendar: calendar))
        let day = RankLog.day(of: Date())
        // By the phone's own clock and zone, as the app files it.
        calendar = Calendar(identifier: .gregorian)
        let now = Date()
        XCTAssertTrue(log.take(player, day: day, at: now))
        XCTAssertEqual(try last(now).what, "Scroll Player Record to its end in the game.")
        log.take(ranks, day: day, at: now)
        XCTAssertEqual(try last(now).what, "The ranks are read. Scroll Player Record to its end in the game.")
        XCTAssertTrue(try last(now).isLeft)
        XCTAssertTrue(try last(now).timed)
        // The day after nothing can be added to it.
        XCTAssertFalse(try last(now + 86400).isLeft)
        XCTAssertEqual(try last(now + 86400).what, "4 values")
        log.take(end, day: day, at: now)
        XCTAssertFalse(try last(now).isLeft)
        XCTAssertEqual(try last(now).what, "5 values")
        // A shorter look later the same day.
        XCTAssertFalse(log.take(ranks, day: day, at: now + 1))
        XCTAssertFalse(try last(now + 1).isLeft)
        XCTAssertEqual(try last(now + 1).date, now + 1)
    }

    func testAScreenshotOfAnotherDayHasNoTime() throws {
        var log = RankLog()
        log.take(ranks, day: "2026-12-30", at: Date(timeIntervalSince1970: 0))
        let last = try XCTUnwrap(log.lastRead(now: date(31, 12), calendar: calendar))
        XCTAssertFalse(last.timed)
        XCTAssertEqual(last.date, date(30, 0))
    }

    func testARecordFromBeforeThisWasKept() throws {
        // As rank.json was written: no word of the last section or of the time.
        let old = Data(##"{"measurements":[{"day":"2026-12-31","stats":{"Global Rank":"#4 321","Level":"120"},"seen":{"Level":2}}],"sections":{"Level":"PLAYER"}}"##.utf8)
        var log = try JSONDecoder().decode(RankLog.self, from: old)
        let last = try XCTUnwrap(log.lastRead(now: date(31, 12), calendar: calendar))
        XCTAssertFalse(last.isLeft)
        XCTAssertFalse(last.timed)
        XCTAssertEqual(last.what, "2 values")
        // Written again it says no more than it did, and a part of it read again the same day does not unsay it.
        XCTAssertEqual(try JSONSerialization.jsonObject(with: JSONEncoder().encode(log)) as? NSDictionary, try JSONSerialization.jsonObject(with: old) as? NSDictionary)
        log.take(player, day: "2026-12-31")
        XCTAssertFalse(try XCTUnwrap(log.lastRead(now: date(31, 12), calendar: calendar)).isLeft)
        // Out and in again with the new fields.
        log.take(end, day: "2026-12-31")
        var other = RankLog()
        other.merge(try JSONDecoder().decode(RankLog.self, from: JSONEncoder().encode(log)))
        XCTAssertEqual(other.measurements, log.measurements)
        XCTAssertEqual(other.measurements[0].complete, true)
    }

    /// One day in the app and in a file, each with or without the marks of when it was read and whether to its end.
    func testTheMarksOfADayFollowItsValuesFromAFile() throws {
        let (early, late) = (date(31, 9), date(31, 18))
        func one(_ stats: [String: String], _ complete: Bool?, _ read: Date?) -> RankLog {
            var day = RankLog.Measurement(day: "2026-12-31", stats: stats)
            (day.complete, day.read) = (complete, read)
            let json = try! JSONEncoder().encode(["measurements": [day]])
            return try! JSONDecoder().decode(RankLog.self, from: json)
        }
        let marks: [Bool?] = [nil, false, true], times: [Date?] = [nil, early, late]
        for own in marks { for file in marks { for mine in times { for theirs in times {
            for (values, whole) in [(["Wins": "3"], true), (["Wins": "3"], false), (["Wins": "4"], true), (["Wins": "4"], false)] {
                var log = one(["Wins": "3"], own, mine)
                log.merge(one(values, file, theirs), wholeDays: whole)
                let day = log.measurements[0], what = "\(values) whole \(whole), read whole \(String(describing: own)) and \(String(describing: file))"
                XCTAssertEqual(day.stats, values)
                if whole, values["Wins"] == "4" {
                    // The file's values take the place of the app's, and the marks are theirs.
                    XCTAssertEqual(day.complete, file, what)
                    XCTAssertEqual(day.read, theirs, what)
                } else {
                    XCTAssertEqual(day.complete, own == true || file == true ? true : own, what)
                    XCTAssertEqual(day.read, [mine, theirs].compactMap { $0 }.max(), what)
                }
            }
        } } } }
    }

    /// The owner's record, which is not in the repository, as the export holds it: the app's day is unfinished and the file's is not.
    func testASavedRecordBringsItsMarks() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("local")
        let data = try? Data(contentsOf: folder.appendingPathComponent("diag-2026-12-31h-659d64c/rank.json"))
        try XCTSkipIf(data == nil, "no saved record")
        func marked(_ complete: Bool, _ read: Date) throws -> RankLog {
            var json = try JSONSerialization.jsonObject(with: data!) as! [String: Any]
            var days = json["measurements"] as! [[String: Any]]
            (days[days.count - 1]["complete"], days[days.count - 1]["read"]) = (complete, read.timeIntervalSinceReferenceDate)
            json["measurements"] = days
            return try JSONDecoder().decode(RankLog.self, from: JSONSerialization.data(withJSONObject: json))
        }
        let day = try XCTUnwrap(try JSONDecoder().decode(RankLog.self, from: data!).measurements.last?.day)
        let moment = try XCTUnwrap(ISO8601DateFormatter().date(from: day + "T10:00:00Z"))
        var app = try marked(false, moment)
        let file = try marked(true, moment + 3600)
        XCTAssertEqual(app.lastRead(now: moment, calendar: calendar)?.isLeft, true)
        app.merge(file)
        XCTAssertEqual(app.lastRead(now: moment, calendar: calendar)?.isLeft, false)
        XCTAssertEqual(app.measurements, file.measurements)
    }

    // MARK: Kingdom war

    private func log(_ attack: Int, _ defence: Int, ends: Date? = nil, ended: Set<War.List>, done: Bool? = nil) -> WarLog {
        func pairs(_ count: Int, _ list: War.List) -> [War.Battle] {
            (0..<count).map { War.Battle(attacker: "\(list) \($0) one", defender: "\(list) \($0) two", list: list, bottom: $0 == count - 1 && ended.contains(list)) }
        }
        var log = WarLog(), entry = WarLog.Entry(day: "2026-12-31", read: date(31, 14, 5))
        entry.war = War(of: pairs(attack, .attack) + pairs(defence, .defence))
        (entry.war.theirs, entry.ends, entry.done) = ("SOUTHMARCH", ends, done)
        log.wars = [entry]
        return log
    }

    func testAWarIsUnfinishedUntilBothListsAreReadAndAsLong() throws {
        let now = date(31, 15)
        XCTAssertNil(WarLog().lastRead(now: now))
        let left: [(WarLog, String)] = [
            (log(3, 0, ended: []), "Scroll Attack and Defense to their ends in the game."),
            (log(3, 1, ended: [.attack]), "Attack is read. Scroll Defense to its end in the game."),
            (log(1, 3, ended: [.defence]), "Defense is read. Scroll Attack to its end in the game."),
            (log(2, 3, ended: [.attack, .defence]), "Scroll Attack again in the game: it has fewer pairs than Defense."),
            (log(3, 2, ended: [.attack, .defence]), "Scroll Defense again in the game: it has fewer pairs than Attack."),
        ]
        for (log, what) in left {
            let last = try XCTUnwrap(log.lastRead(now: now))
            XCTAssertTrue(last.isLeft, what)
            XCTAssertEqual(last.what, what)
            XCTAssertEqual(last.date, date(31, 14, 5))
        }
        for whole in [log(3, 3, ended: [.attack, .defence]), log(3, 3, ended: [], done: true)] {
            XCTAssertEqual(whole.lastRead(now: now), LastRead("SOUTHMARCH, 3 pairs in each list", isLeft: false, date: date(31, 14, 5)))
        }
    }

    func testAWarThatHasEndedHasNothingLeft() throws {
        let part = log(3, 1, ends: date(31, 16), ended: [.attack])
        XCTAssertEqual(part.lastRead(now: date(31, 15, 59))?.isLeft, true)
        XCTAssertEqual(part.lastRead(now: date(31, 16)), LastRead("SOUTHMARCH, 3 pairs in Attack and 1 in Defense", isLeft: false, date: date(31, 14, 5)))
    }

    /// A war first read after its end shows its result and no countdown.
    func testAWarWithItsResultHasNothingLeft() throws {
        for outcome in ["VICTORY", "DEFEAT", "DRAW"] {
            for (attack, defence, ended) in [(3, 1, [.attack]), (2, 0, []), (3, 2, [.attack, .defence])] as [(Int, Int, Set<War.List>)] {
                var part = log(attack, defence, ended: ended)
                XCTAssertEqual(part.lastRead(now: date(31, 15))?.isLeft, true)
                part.wars[0].war.outcome = outcome
                XCTAssertEqual(part.lastRead(now: date(31, 15)),
                               LastRead("SOUTHMARCH, \(attack) pairs in Attack and \(defence) in Defense", isLeft: false, date: date(31, 14, 5)))
            }
        }
    }

    /// Wars of the owner's phone, which are not in the repository: three of them were first read after their end.
    func testSavedWarsWithTheirResultHaveNothingLeft() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("local")
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.lastPathComponent.hasPrefix("diag-") }
        let wars = files.compactMap { try? Data(contentsOf: $0.appendingPathComponent("wars.json")) }.compactMap { try? JSONDecoder().decode(WarLog.self, from: $0).wars }.joined()
        let over = wars.filter { $0.war.outcome != nil && !$0.isRead }
        try XCTSkipIf(over.isEmpty, "no saved wars")
        for entry in over {
            var log = WarLog()
            log.wars = [entry]
            XCTAssertEqual(log.lastRead(now: entry.read)?.isLeft, false, "\(entry.id)")
        }
    }

    /// Saved files of the owner's phone, which are not in the repository.
    func testSavedFilesOfThePhone() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("local")
        let saved = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.lastPathComponent.hasPrefix("diag-") }
        let ranks = saved.compactMap { try? Data(contentsOf: $0.appendingPathComponent("rank.json")) }
        try XCTSkipIf(ranks.isEmpty, "no saved files in local/")
        for data in ranks {
            let log = try JSONDecoder().decode(RankLog.self, from: data)
            guard let measured = log.measurements.last else { continue }
            let parts = measured.day.split(separator: "-").compactMap { Int($0) }
            let last = try XCTUnwrap(log.lastRead(now: date(parts[2], 12, month: parts[1], year: parts[0]), calendar: calendar))
            // Older files have neither.
            XCTAssertEqual(last.isLeft, measured.complete == false)
            XCTAssertEqual(last.timed, measured.read != nil)
            XCTAssertEqual(try JSONSerialization.jsonObject(with: JSONEncoder().encode(log)) as? NSDictionary, try JSONSerialization.jsonObject(with: data) as? NSDictionary)
        }
        print("rank.json read unchanged: \(ranks.count)")
    }
}
