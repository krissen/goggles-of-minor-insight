import XCTest
@testable import GogglesCore

final class RaidReaderTests: XCTestCase {
    private typealias Row = (t: Double, lines: [String])
    /// `seen`: the shorter of the cost page's and the started page's time on the screen, which a slower pace can miss.
    private typealias Start = (t: Double, raid: String, cost: Int, seen: Double)

    private static func cost(_ raid: String, _ orns: String = "650 orns") -> [String] {
        ["Kingdom Raid", raid, "Costs: % \(orns)", "START RAID"]
    }
    private static func started(_ raid: String) -> [String] {
        ["Kingdom Raid", raid, "Difficulty: Easy Started: 2026-12-29", "HOLD TO BATTLE", "Battle with Kingdom"]
    }
    private static let list = ["KINGDOM RAIDS", "SUMMON A RAID"]
    /// A scrolled list of raids has no heading that can be read.
    private static let scrolled = ["Dracon", "Fomor", "Arisen Morrigan"]
    private static let lobby = ["Dracon (Kingdom Raid)", "LOBBY", "CANCEL", "START"]
    private static let complete = ["RAID COMPLETE!", "• 317 orns"]

    /// Screens one after another, each shown for its seconds.
    private static func timeline(_ screens: [(Double, [String])]) -> [Row] {
        var t = 0.0
        return screens.map { seconds, lines in
            defer { t += seconds }
            return (t, lines)
        } + [(t, [])]
    }

    private static func recording(_ name: String) throws -> [Row] {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "raid-\(name)", withExtension: "txt"), name)
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map { line in
            let parts = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
            return (try XCTUnwrap(Double(parts[0])), parts[1].components(separatedBy: " | "))
        }
    }

    /// The rows read at a pace: a changed screen at once when the pace allows, else what is shown when it does.
    private static func paced(_ rows: [Row], _ pace: Double, phase: Double) -> [Row] {
        var reads: [Row] = [], allowed = rows[0].t + phase, i = 0
        while i < rows.count {
            let at = max(allowed, rows[i].t)
            guard at <= rows[rows.count - 1].t else { break }
            while i + 1 < rows.count, rows[i + 1].t <= at { i += 1 }
            reads.append((at, rows[i].lines))
            allowed = at + pace
            i += 1
        }
        return reads
    }

    private static func events(_ reads: [Row]) -> [RaidReader.Event] {
        var reader = RaidReader()
        return reads.flatMap { reader.read($0.lines, at: Date(timeIntervalSince1970: $0.t)) }
    }

    private static func starts(_ events: [RaidReader.Event]) -> [RaidReader.Start] {
        events.compactMap { if case .started(let start) = $0 { start } else { nil } }
    }

    /// Kind, screens and the starts in them.
    private func matrix() throws -> [(String, [Row], [Start])] {
        let t = Self.timeline, started = Self.started
        func cost(_ raid: String, _ orns: String = "650 orns") -> [String] { Self.cost(raid, orns) }
        func made(_ kind: String, _ screens: [(Double, [String])], _ starts: [Start]) -> (String, [Row], [Start]) {
            (kind, t(screens), starts)
        }
        return try [
            made("plain", [(4, cost("FOMOR", "650 orns")), (4, started("FOMOR"))], [(4, "FOMOR", 650, 4)]),
            made("berserk in the cost page's title only", [(4, cost("DRACON (BERSERK)")), (4, started("DRACON"))], [(4, "DRACON", 650, 4)]),
            made("berserk in the started page's title only", [(4, cost("DRACON")), (4, started("DRACON (BERSERK)"))], [(4, "DRACON", 650, 4)]),
            made("three of one name in a row",
                 [(4, cost("DRACON")), (4, started("DRACON")), (4, Self.complete), (4, cost("DRACON")), (4, started("DRACON")),
                  (4, cost("DRACON")), (4, started("DRACON"))],
                 [(4, "DRACON", 650, 4), (16, "DRACON", 650, 4), (24, "DRACON", 650, 4)]),
            made("aborted holds, then a start",
                 [(4, cost("SCRUUG")), (4, cost("SCRUUG")), (4, cost("SCRUUG")), (4, cost("SCRUUG")), (4, started("SCRUUG"))], [(16, "SCRUUG", 650, 4)]),
            made("aborted hold alone", [(4, cost("SCRUUG")), (4, Self.list)], []),
            made("cancelled lobby", [(4, cost("DRACON")), (4, started("DRACON")), (4, Self.lobby), (4, started("DRACON"))],
                 [(4, "DRACON", 650, 4)]),
            made("the started page back after the raid", [(4, cost("DRACON")), (4, started("DRACON")), (20, Self.complete), (4, started("DRACON"))],
                 [(4, "DRACON", 650, 4)]),
            made("a scrolled list, then another raid", [(4, cost("DRACON")), (4, Self.scrolled), (4, started("FOMOR"))], []),
            made("a scrolled list, the same raid later", [(4, cost("DRACON")), (12, Self.scrolled), (4, started("DRACON"))], []),
            made("another member's raid from the list", [(4, cost("DRACON")), (3, Self.list), (3, started("DRACON"))], []),
            made("another member's raid a minute later", [(4, cost("DRACON")), (60, []), (4, started("DRACON"))], []),
            made("the coin read as a digit",
                 [(2, cost("FOMOR", "9 650 orns")), (6, cost("FOMOR")), (4, started("FOMOR"))], [(8, "FOMOR", 650, 4)]),
            made("050 for 650", [(1, cost("FOMOR", "050 orns")), (6, cost("FOMOR")), (4, started("FOMOR"))], [(7, "FOMOR", 650, 4)]),
            // The recording raid-start.mp4: three raids are opened from the list and none is started.
            ("0050", Self.recording("0050"), []),
            ("1118", Self.recording("1118"), []),
        ] + Self.truth().map { name, starts in (name, try Self.recording(name), starts) }
    }

    /// The recordings' starts as annotated beside them, not as any rule finds them.
    private static func truth() throws -> [(String, [Start])] {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "raid-truth", withExtension: "tsv"))
        var starts: [String: [Start]] = [:]
        for line in try String(contentsOf: url, encoding: .utf8).split(separator: "\n") where !line.hasPrefix("#") {
            let field = line.split(separator: "\t").map(String.init)
            guard field[1] == "start" else { continue }
            let (page, gone, readable) = (try XCTUnwrap(Double(field[3])), try XCTUnwrap(Double(field[4])), try XCTUnwrap(Double(field[5])))
            starts[field[0], default: []].append((page, field[7], try XCTUnwrap(Int(field[6])), min(readable, gone - page)))
        }
        XCTAssertEqual(starts.values.joined().count, 16)
        return starts.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    func testCountsEachStartAndNothingElse() throws {
        var slow: [Double: (found: Int, of: Int)] = [:]
        for (kind, rows, expected) in try matrix() {
            // Every row, every 0.5 s, every 2 s and every 2.5 s, over twenty phases of the first read. The phone
            // can need longer: the recordings are read every 4 s and 8 s too, where starts are missed but none is made up.
            for pace in [0, 0.5, 2.0, 2.5] + (kind.allSatisfy(\.isNumber) ? [4, 8] : []) {
                var counts: [Int] = [], false_: [RaidReader.Start] = []
                for phase in 0..<(pace == 0 ? 1 : 20) {
                    let reads = pace == 0 ? rows : Self.paced(rows, pace, phase: pace * Double(phase) / 20)
                    var found: Set<Int> = []
                    for start in Self.starts(Self.events(reads)) {
                        let time = start.time.timeIntervalSince1970
                        // The latest start of that raid before the count, and each start once.
                        let at = expected.lastIndex { $0.raid == start.raid && $0.cost == start.cost && $0.t <= time + 0.05 }
                        if at.map({ !found.insert($0).inserted }) ?? true { false_.append(start) }
                    }
                    counts.append(found.count)
                }
                XCTAssertEqual(false_, [], "false counts: \(kind) at \(pace) s")
                guard pace < 4 else {
                    slow[pace, default: (0, 0)].found += counts.reduce(0, +)
                    slow[pace, default: (0, 0)].of += expected.count * counts.count
                    continue
                }
                // A start whose pages both stood as long as the pace must be counted; a shorter one may be missed.
                XCTAssertGreaterThanOrEqual(counts.min()!, expected.filter { $0.seen >= pace }.count, "\(kind) at \(pace) s")
                XCTAssertLessThanOrEqual(counts.max()!, expected.count, "\(kind) at \(pace) s")
            }
        }
        for (pace, starts) in slow.sorted(by: { $0.key < $1.key }) { print("read every \(pace) s: \(starts.found) of \(starts.of) starts counted") }
    }

    /// The player's own starts are counted as often as their pages are read, however seldom the phone looks for a hold. The
    /// start of another player's is not, as long as the looks are close enough to have seen a hold.
    func testOnlyAStartWithAHoldCounts() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "raid-holds", withExtension: "tsv"))
        let looks = Dictionary(uniqueKeysWithValues: try String(contentsOf: url, encoding: .utf8).split(separator: "\n").filter { !$0.hasPrefix("#") }
            .map { line in let parts = line.split(separator: "\t"); return (String(parts[0]), parts[1].map { Double($0.wholeNumberValue!) / 10 }) })
        let own = try Self.truth().map(\.0)
        XCTAssertEqual(Set(looks.keys), Set(own + ["1620"]))
        for (name, parts) in looks {
            let rows = try Self.recording(name)
            for (pace, every) in [0, 0.5, 2.0, 2.5, 4, 8].flatMap({ pace in [1, 3, 6, 12, 30].map { (pace, $0) } }) {
                for phase in 0..<(pace == 0 ? 1 : 20) {
                    let reads = pace == 0 ? rows : Self.paced(rows, pace, phase: pace * Double(phase) / 20)
                    var reader = RaidReader(), hold = RaidHold(), look = phase % every - 70
                    let events = reads.flatMap { read in
                        while Double(look) / 10 <= read.t, look < parts.count {
                            // Before the recording the app looked at something else.
                            hold.look(filled: look < 0 ? 0 : parts[look], at: Date(timeIntervalSince1970: Double(look) / 10))
                            look += every
                        }
                        return reader.read(read.lines, at: Date(timeIntervalSince1970: read.t), hold: hold)
                    }
                    let (pages, counted) = (Self.starts(Self.events(reads)), Self.starts(events)), at = "\(name), read every \(pace) s, looked at every \(every) tenths, phase \(phase)"
                    if own.contains(name) { XCTAssertEqual(counted, pages, at) } else if every < 7 { XCTAssertEqual(counted, [], at) }
                    if name == "1620", pace < 4 { XCTAssertEqual(pages.count, 1, at) }
                }
            }
        }
    }

    func testSaysWhatBecameOfEachPage() {
        let rows = Self.timeline([
            (1, Self.started("FOMOR")), (1, Self.cost("DRACON")), (1, Self.cost("DRACON")), (1, Self.started("FOMOR")),
            (1, Self.started("FOMOR")), (1, Self.started("DRACON (BERSERK)")), (20, Self.cost("SCRUUG", "1 300 orns")),
            (1, Self.started("SCRUUG")),
        ])
        var late = rows
        late[late.count - 2].t += 20
        late[late.count - 1].t += 20
        XCTAssertEqual(Self.events(late), [
            .startedPage(raid: "FOMOR"), .notCounted(raid: "FOMOR", .noCostPage),
            .costPage(raid: "DRACON", cost: 650),
            .startedPage(raid: "FOMOR"), .notCounted(raid: "FOMOR", .otherName("DRACON")),
            .startedPage(raid: "DRACON"),
            .started(.init(raid: "DRACON", cost: 650, time: Date(timeIntervalSince1970: 5), berserk: true)),
            .costPage(raid: "SCRUUG", cost: 1300),
            .startedPage(raid: "SCRUUG"), .notCounted(raid: "SCRUUG", .limitPassed),
        ])
    }

    func testAwaitsAStartWhileACostPageIsFresh() {
        var reader = RaidReader()
        let at = { Date(timeIntervalSince1970: $0) }
        XCTAssertFalse(reader.awaitsStart(at: at(0)))
        _ = reader.read(Self.cost("DRACON"), at: at(1))
        XCTAssertTrue(reader.awaitsStart(at: at(11)))
        XCTAssertFalse(reader.awaitsStart(at: at(11.5)))
        _ = reader.read(Self.started("DRACON"), at: at(3))
        XCTAssertFalse(reader.awaitsStart(at: at(3)))
    }

    /// A kept stop is read late, after newer frames: each page counts for when it was seen. By kind: the reads as they
    /// come, with the time each was seen, and the times of the starts counted.
    func testPagesReadLateCountForWhenTheyWereSeen() {
        let cost = Self.cost("DRACON"), started = Self.started("DRACON"), fight = Self.lobby
        for (kind, reads, starts) in [
            ("a started page from before the cost page", [(5, cost), (3, started), (7, Self.started("FOMOR")), (8, started)], [8]),
            ("a started page read after the fight", [(1, cost), (9, fight), (0.5, cost), (4, started)], [4]),
            ("both pages again after the count", [(1, cost), (4, started), (2, cost), (4.5, started)], [4]),
            ("the cost page from before the list", [(1, cost), (3, Self.list), (2, cost), (5, started)], []),
            ("the list from before the cost page", [(4, cost), (2, Self.list), (6, started)], [6]),
            ("another raid's cost page from before", [(4, cost), (2, Self.cost("FOMOR")), (6, started)], [6]),
            ("a new start after a count", [(1, cost), (4, started), (2, cost), (6, cost), (8, started)], [4, 8]),
            // The orders live frames and kept stops of one start can come in, and two real starts.
            ("live, then the kept stops", [(10, cost), (14, started), (8, cost), (15, started)], [14]),
            ("kept stops, then live", [(8, cost), (15, started), (10, cost), (14, started)], [15]),
            ("kept stops alone, both pages twice", [(8, cost), (9, cost), (15, started), (16, started)], [15]),
            ("two starts, the second's pages live before the first's kept stops", [(1, cost), (4, started), (6, cost), (2, cost), (5, started), (8, started)], [4, 8]),
        ] as [(String, [Row], [Double])] {
            XCTAssertEqual(Self.starts(Self.events(reads)).map(\.time.timeIntervalSince1970), starts, kind)
        }
    }

    /// A slow phone keeps the started page as a stop and reads it after the list (#106).
    func testAStartReadAfterTheListIsCounted() {
        let events = Self.events([(1, Self.cost("DRACON")), (6, Self.list), (4, Self.started("DRACON"))])
        XCTAssertEqual(Self.starts(events).map(\.time.timeIntervalSince1970), [4])
    }

    /// Every order the pages can be read in: each start counts at most once, and at least when its cost page is read
    /// before it. Two limits, since a count is not taken back. Another's started page counts when it is read before the
    /// list that shows it is not the player's. A start read before its own cost page can be counted with an earlier
    /// page of the same raid, and the earlier start, read after it, is then taken for the same one.
    func testEveryOrderOfReadingCountsEachStartOnceAndNothingElse() {
        func orders(_ rows: [Row]) -> [[Row]] {
            rows.isEmpty ? [[]] : rows.indices.flatMap { i -> [[Row]] in
                var rest = rows
                let first = rest.remove(at: i)
                return orders(rest).map { [first] + $0 }
            }
        }
        let cost = Self.cost("DRACON"), started = Self.started("DRACON"), list = Self.list
        // By kind: the pages as seen, and for each start the times of its cost page and its started page; for another's
        // started page, also the time of the list before it.
        for (kind, pages, starts) in [
            ("a start, then the list", [(1, cost), (4, started), (6, list)], [(1, 4, nil)]),
            ("only looked at, then another's raid", [(1, cost), (3, list), (6, started)], [(1, 6, 3)]),
            ("the list, then a start", [(1, list), (3, cost), (6, started)], [(3, 6, nil)]),
            ("looked at before the list, then a start", [(1, cost), (3, list), (5, cost), (7, started)], [(5, 7, nil)]),
            ("a start, the list, the next cost page", [(1, cost), (4, started), (6, list), (8, cost)], [(1, 4, nil)]),
            ("two starts with the list between", [(1, cost), (4, started), (5, list), (6, cost), (8, started)], [(1, 4, nil), (6, 8, nil)]),
            ("two starts in a row", [(1, cost), (4, started), (6, cost), (8, started)], [(1, 4, nil), (6, 8, nil)]),
        ] as [(String, [Row], [(Double, Double, Double?)])] {
            for reads in orders(pages) {
                let position = { (t: Double) in reads.firstIndex { $0.t == t }! }
                let own = starts.filter { $0.2 == nil }, order = "\(kind), read in the order \(reads.map(\.t))"
                let must = own.filter { cost, started, _ in
                    position(cost) < position(started)
                        && !own.contains { $0.1 > started && position($0.1) < position(started) && position($0.1) < position($0.0) }
                }.map(\.1)
                let may = own.map(\.1) + starts.filter { _, started, list in list.map { position($0) > position(started) } ?? false }.map(\.1)
                let counted = Self.starts(Self.events(reads)).map(\.time.timeIntervalSince1970)
                XCTAssertEqual(Set(counted).count, counted.count, "counted twice: \(order)")
                XCTAssertTrue(Set(must).isSubset(of: counted), "missed \(must), counted \(counted): \(order)")
                XCTAssertTrue(Set(counted).isSubset(of: may), "counted \(counted): \(order)")
            }
        }
    }

    /// The reads of the cost page before a counted start do not vote on the next one's cost (#108).
    func testACountedStartEndsTheVoteOnTheCost() {
        let misread = Self.cost("DRACON", "9 650 orns"), started = Self.started("DRACON")
        let events = Self.events([(1, misread), (2, misread), (4, started), (6, Self.cost("DRACON")), (8, started)])
        XCTAssertEqual(Self.starts(events).map(\.cost), [9650, 650])
    }

    /// The coin is read as a 9 in most looks at a page (#114). The lines are a phone's, of 1 January 2027: a read with a
    /// sign for the coin says what the number is.
    func testACoinMostlyReadAsADigit() {
        func page(_ raid: String, _ line: String) -> [String] { ["Kingdom Raid", raid, line, "START RAID"] }
        let visits = [
            ("DRACON (BERSERK)", ["9 650", "9 650", "9 650", "9 650", "9 650", "9 650", "9 650", "• 650", "9 650", "• 650", "9 650", "9 650"], 650),
            ("DRACON", ["9 650", "9 650", "9 650", "9 650", "9 650", "9 650", "9 650", "$ 650", "9 650", "9 650", "$ 650", "$ 650"], 650),
            ("DRACON", ["9 650", "9 650", "9 650", "9 650", "$ 650", "9 650", "9 650", "9 650", "$ 650"], 650),
            ("ARIES", ["% 2 300", "% 2 300", "% 2 300", "% 2 300", "% 2 300"], 2300),
            ("PERSEUS", ["% 2 300", "% 2 300", "% 2 300", "% 2 300", "• 2 300", "% 2 300", "% 2 300"], 2300),
            // Recording raid-start-2026-12-29-1043 reads no coin at all in some looks: the 1 of 1 300 is not a coin.
            ("SCRUUG", ["1 300", "1 300", "9 1 300"], 1300),
            ("SCRUUG", ["1 300", "1 300"], 1300),
            // A number that a sign was read before stands, whatever else was read.
            ("FOMOR", ["% 9 650", "9 650", "% 650"], 9650),
        ]
        var at = 0.0, rows: [Row] = []
        for (raid, costs, _) in visits {
            rows += costs.map { at += 1; return (at, page(raid, "Costs: \($0) orns")) }
            at += 1
            rows.append((at, Self.started(raid)))
            at += 20
        }
        let events = Self.events(rows)
        XCTAssertEqual(Self.starts(events).map(\.cost), visits.map(\.2))
        // The one page whose looks all lacked a coin is said to.
        XCTAssertEqual(events.filter { $0 == .noCoinRead(raid: "SCRUUG", cost: 1300) }.count, 1)
    }

    func testNoStartIsAwaitedAfterTheList() {
        var reader = RaidReader()
        let at = { Date(timeIntervalSince1970: $0) }
        _ = reader.read(Self.cost("DRACON"), at: at(1))
        _ = reader.read(Self.list, at: at(3))
        XCTAssertFalse(reader.awaitsStart(at: at(4)))
        XCTAssertNil(reader.startBy)
        // Nor for a cost page from before the list that is read after it.
        _ = reader.read(Self.cost("DRACON"), at: at(2))
        XCTAssertFalse(reader.awaitsStart(at: at(4)))
    }

    /// Names read wrong are taken for the listed ones. The first is what recording raid-start.mp4 reads at 25.4 s.
    func testReadNamesAreTakenForListedOnes() {
        let names = ["Mimic King of Kings", "Fenja", "Menja", "Arisen Fenja", "Arisen Menja", "Beguiled Apollyon", "Beguiled Apollyon X", "Dracon"]
        for (read, taken) in [
            ("MIMICKING OF KINGS", "Mimic King of Kings"),
            ("DRACQN (BERSERK)", "Dracon"),
            ("ARISEN FENJQ", "Arisen Fenja"),
            ("FENJA", "Fenja"),
            ("ARISEN DRACON", "ARISEN DRACON"),  // not listed
            ("ARISEN XENJA", "ARISEN XENJA"),  // as near to two
            ("BEGUILED APOLLYON Z", "BEGUILED APOLLYON Z"),  // as near to two
            ("HENJA", "HENJA"),  // too short to be corrected
        ] {
            var reader = RaidReader(names: names)
            let cost = reader.read(Self.cost(read), at: Date(timeIntervalSince1970: 1))
            XCTAssertEqual(cost.last, .costPage(raid: taken, cost: 650), read)
            let raw = read.replacingOccurrences(of: " (BERSERK)", with: "")
            XCTAssertEqual(cost.count, taken.uppercased() == raw ? 1 : 2, read)
        }
    }

    /// One misread letter in six is the same raid on both pages; two listed names are two raids.
    func testTheTwoPagesAreOfOneRaid() {
        let names = ["Arisen Fenja", "Arisen Menja", "Mimic King of Kings"]
        for (cost, started, counted) in [
            ("MIMIC KING OF KINGS", "MIMICKING OF KINGS", true),
            ("NIDHOGG THE ELDER", "NIDHOGG THE ELDEP", true),
            ("ARISEN FENJA", "ARISEN MENJA", false),
            ("NIDHOGG THE ELDER", "NIDHOGG THE YOUNG", false),
            ("HENJA", "XENJA", false),
        ] {
            var reader = RaidReader(names: names)
            _ = reader.read(Self.cost(cost), at: Date(timeIntervalSince1970: 1))
            XCTAssertEqual(Self.starts(reader.read(Self.started(started), at: Date(timeIntervalSince1970: 3))).count, counted ? 1 : 0, "\(cost), \(started)")
        }
        XCTAssertEqual(RaidLog.Entry(date: Date(), raid: "Mimic King of Kings", cost: 1).name, "Mimic King of Kings")
        XCTAssertEqual(RaidLog.Entry(date: Date(), raid: "DRACON", cost: 1).name, "Dracon")
    }

    /// The cost page's title can say berserk for a raid that starts without it (recording 1122).
    func testBerserkIsWhatTheStartedPageSays() {
        for (before, after, berserk) in [("DRACON (BERSERK)", "DRACON", false), ("DRACON", "DRACON (BERSERK)", true)] {
            XCTAssertEqual(Self.starts(Self.events([(1, Self.cost(before)), (2, Self.started(after))])).map(\.berserk), [berserk])
        }
    }
}
