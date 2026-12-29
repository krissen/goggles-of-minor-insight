import XCTest
@testable import GogglesCore

final class RaidReaderTests: XCTestCase {
    private typealias Row = (t: Double, lines: [String])
    private typealias Start = (t: Double, raid: String, cost: Int)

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

    /// Kind, screens, the starts in them, and how many are counted at every row, every 0.5 s and every 2 s:
    /// the fewest and the most over twenty phases of the first read. Every 2 s misses starts, since a started
    /// page can be gone before the next read: hence the fast pace while `awaitsStart`.
    private func matrix() throws -> [(String, [Row], [Start], [ClosedRange<Int>])] {
        let one = [1...1, 1...1, 1...1], none = [0...0, 0...0, 0...0]
        let t = Self.timeline, started = Self.started
        func cost(_ raid: String, _ orns: String = "650 orns") -> [String] { Self.cost(raid, orns) }
        func made(_ kind: String, _ screens: [(Double, [String])], _ starts: [Start], _ cells: [ClosedRange<Int>]) -> (String, [Row], [Start], [ClosedRange<Int>]) {
            (kind, t(screens), starts, cells)
        }
        func seen(_ name: String, _ starts: [Start], _ cells: [ClosedRange<Int>]) throws -> (String, [Row], [Start], [ClosedRange<Int>]) {
            (name, try Self.recording(name), starts, cells)
        }
        return [
            made("plain", [(4, cost("FOMOR", "650 orns")), (4, started("FOMOR"))], [(4, "FOMOR", 650)], one),
            made("berserk in the cost page's title only", [(4, cost("DRACON (BERSERK)")), (4, started("DRACON"))], [(4, "DRACON", 650)], one),
            made("berserk in the started page's title only", [(4, cost("DRACON")), (4, started("DRACON (BERSERK)"))], [(4, "DRACON", 650)], one),
            made("three of one name in a row",
                 [(4, cost("DRACON")), (4, started("DRACON")), (4, Self.complete), (4, cost("DRACON")), (4, started("DRACON")),
                  (4, cost("DRACON")), (4, started("DRACON"))],
                 [(4, "DRACON", 650), (16, "DRACON", 650), (24, "DRACON", 650)], [3...3, 3...3, 3...3]),
            made("aborted holds, then a start",
                 [(4, cost("SCRUUG")), (4, cost("SCRUUG")), (4, cost("SCRUUG")), (4, cost("SCRUUG")), (4, started("SCRUUG"))], [(16, "SCRUUG", 650)], one),
            made("aborted hold alone", [(4, cost("SCRUUG")), (4, Self.list)], [], none),
            made("cancelled lobby", [(4, cost("DRACON")), (4, started("DRACON")), (4, Self.lobby), (4, started("DRACON"))],
                 [(4, "DRACON", 650)], one),
            made("the started page back after the raid", [(4, cost("DRACON")), (4, started("DRACON")), (20, Self.complete), (4, started("DRACON"))],
                 [(4, "DRACON", 650)], one),
            made("a scrolled list, then another raid", [(4, cost("DRACON")), (4, Self.scrolled), (4, started("FOMOR"))], [], none),
            made("a scrolled list, the same raid later", [(4, cost("DRACON")), (12, Self.scrolled), (4, started("DRACON"))], [], none),
            made("another member's raid from the list", [(4, cost("DRACON")), (3, Self.list), (3, started("DRACON"))], [], none),
            made("another member's raid a minute later", [(4, cost("DRACON")), (60, []), (4, started("DRACON"))], [], none),
            made("the coin read as a digit",
                 [(2, cost("FOMOR", "9 650 orns")), (6, cost("FOMOR")), (4, started("FOMOR"))], [(8, "FOMOR", 650)], one),
            made("050 for 650", [(1, cost("FOMOR", "050 orns")), (6, cost("FOMOR")), (4, started("FOMOR"))], [(7, "FOMOR", 650)], one),
            try seen("0634", [(5.77, "ARISEN MORRIGAN", 10300)], one),
            try seen("0640", [(10.93, "ARISEN MORRIGAN", 10300)], one),
            try seen("0646", [(9.48, "ARISEN EBON SCRUUG", 5300)], one),
            try seen("1028", [(3.9, "ARISEN MORRIGAN", 10300)], [1...1, 1...1, 0...1]),
            try seen("1043", [(15.3, "SCRUUG", 1300)], one),
            try seen("1044", [(4.83, "SCRUUG", 1300)], [1...1, 1...1, 0...1]),
            try seen("1045", [(7.38, "YOUNG APOLLYON", 2300)], one),
            try seen("1122", [(11.6, "DRACON", 650), (52.99, "DRACON", 650), (92.73, "DRACON", 650), (124.79, "FOMOR", 650)],
                     [4...4, 4...4, 2...4]),
        ]
    }

    func testCountsEachStartAndNothingElse() throws {
        for (kind, rows, expected, cells) in try matrix() {
            for (pace, cell) in zip([0, 0.5, 2.0], cells) {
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
                XCTAssertEqual(counts.min()!...counts.max()!, cell, "\(kind) at \(pace) s")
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

    /// A kept stop is read late: a started page seen before the cost page is another raid's.
    func testAStartedPageOlderThanTheCostPageIsNotCounted() {
        let events = Self.events([(5, Self.cost("DRACON")), (3, Self.started("DRACON")), (7, Self.started("FOMOR")), (8, Self.started("DRACON"))])
        XCTAssertEqual(Self.starts(events).map(\.time), [Date(timeIntervalSince1970: 8)])
    }
}
