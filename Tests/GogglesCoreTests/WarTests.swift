import XCTest
@testable import GogglesCore

final class WarTests: XCTestCase {
    /// The top of the page of a finished war, with the first pairs of the Attack list. The names are invented.
    private let top: [War.Row] = [
        (0.24, 0.128, 0.95, "KINGDOM WAR"), (0.52, 0.222, 1.00, "VS"),
        (0.27, 0.245, 0.99, "NORTHREACH"), (0.75, 0.246, 0.99, "SOUTHMARCH"), (0.78, 0.281, 0.98, "9"),
        (0.10, 0.337, 0.67, "Level 592"), (0.90, 0.337, 0.68, "Level 593"),
        (0.50, 0.424, 1.00, "DEFEAT"), (0.52, 0.529, 0.96, "120 orns"),
        (0.28, 0.584, 0.99, "Attack"), (0.72, 0.584, 0.99, "Defense"), (0.22, 0.641, 0.95, "NORTHREACH"),
        (0.40, 0.672, 0.99, "QUEEN"), (0.40, 0.690, 0.68, "VS"), (0.40, 0.709, 1.00, "KING"), (0.40, 0.737, 0.84, "REPLAY"),
        (0.20, 0.714, 0.24, "Alder"), (0.20, 0.731, 0.18, "Level 250 Deity Ursa"), (0.20, 0.743, 0.20, "Ascension Level 60"),
        (0.70, 0.714, 0.85, "Birch the Tall"), (0.70, 0.730, 0.74, "Level 250 Beowulf Hydrus"),
        (0.53, 0.810, 0.67, "VS"), (0.28, 0.823, 0.88, "Cedar"), (0.76, 0.817, 0.93, "Dogwood"),
    ]
    /// Further down the Attack list, without the heading: Cedar again and one pair more.
    private let further: [War.Row] = [
        (0.18, 0.039, 1.00, "16:24"),
        (0.53, 0.336, 0.66, "VS"), (0.28, 0.350, 0.85, "Cedar"), (0.27, 0.365, 0.76, "Level 250 Realmshifter Dorado"),
        (0.76, 0.344, 0.91, "Dogwood"),
        (0.56, 0.416, 0.64, "VS"), (0.56, 0.448, 0.85, "REPLAY"), (0.27, 0.440, 0.90, "Elm"), (0.79, 0.440, 0.23, "Fir"),
        (0.20, 0.939, 0.99, "Chat"),
    ]
    /// The Defense list, where the other kingdom attacks: the attacker is still on the left.
    private let defence: [War.Row] = [
        (0.28, 0.275, 0.99, "Attack"), (0.72, 0.275, 0.99, "Defense"), (0.18, 0.334, 0.94, "- SOUTHMARCH"),
        (0.65, 0.363, 0.99, "KING"), (0.66, 0.382, 0.65, "VS"), (0.65, 0.401, 0.99, "QUEEN"), (0.66, 0.429, 0.85, "REPLAY"),
        (0.32, 0.413, 0.89, "Birch the Tall"), (0.32, 0.429, 0.76, "Beowulf Hydrus"),
        (0.84, 0.413, 0.25, "Alder"), (0.84, 0.429, 0.19, "Deity Ursa"),
        (0.46, 0.478, 0.67, "VS"), (0.46, 0.509, 0.86, "REPLAY"), (0.21, 0.510, 0.23, "Dogwood"), (0.75, 0.510, 0.93, "Cedar"),
    ]

    func testTheHeadingTakesOnlyPunctuationAfterIt() {
        for read in ["KINGDOM WAR", "KINGDOM WAR-", "KINGDOM WAR -", "KINGDOM WAR. "] { XCTAssert(War.isHeading(read), read) }
        for other in ["Kingdom war read", "Kingdom War", "KINGDOM WARS", "KINGDOM WAR 2", "-KINGDOM WAR", "KINGDOM"] { XCTAssertFalse(War.isHeading(other), other) }
    }

    func testARowUnderTheAppsBannerIsLeftUnread() {
        // Scrolled so that a pair of the Defense list lies half under the banner: its names are hidden, and the class
        // line left in view would be taken for one.
        let banner: [War.Row] = [(0.25, 0.095, 1.00, "Picture taken"), (0.88, 0.095, 0.60, "now"), (0.22, 0.120, 0.90, "Scroll on.")]
        let half: [War.Row] = [(0.20, 0.160, 0.90, "Deity Ursa"), (0.70, 0.160, 0.90, "Beowulf Hydrus"),
                               (0.20, 0.175, 0.90, "Ascension Level 60"), (0.70, 0.175, 0.90, "Ascension Level 60")]
        let whole: [War.Row] = [(0.28, 0.350, 0.85, "Cedar"), (0.76, 0.344, 0.91, "Dogwood"),
                                (0.28, 0.365, 0.76, "Level 250 Realmshifter Dorado"), (0.76, 0.360, 0.76, "Level 250 Beowulf Hydrus")]
        var covered = War()
        covered.read(banner + half + whole)
        XCTAssertEqual(covered.battles.map(\.attacker), ["Deity Ursa", "Cedar"], "without the cut a class is taken for a name")
        var war = War()
        XCTAssertEqual(war.read(War.uncovered(banner + half + whole, below: 0.150)), 1)
        XCTAssertEqual(war.battles.map(\.attacker), ["Cedar"])
    }

    func testAStopReadLateLandsInTheSameWar() {
        let seen = Date(timeIntervalSince1970: 1_798_300_000), zone = TimeZone(identifier: "UTC")!
        // A screen without the heading, and the top of the page with its countdown, each read long after the stop.
        let running = top.filter { $0.text != "DEFEAT" } + [(0.70, 0.128, 0.90, "Ends: 20:48:07")]
        for (screen, late) in [(further, 3700.0), (running, 13 * 3600)] {
            var log = WarLog()
            log.read(running, seen: seen, in: zone)
            // The reading comes `late` seconds after the stop, and the war is found by the stop.
            log.read(screen, seen: seen + 1, in: zone)
            XCTAssertEqual(log.wars.count, 1, "\(late)")
            XCTAssertEqual(log.wars[0].read, seen + 1)
            XCTAssertEqual(log.wars[0].day, "2026-12-26")
            var byTheClock = log
            byTheClock.read(screen, seen: seen + late, in: zone)
            // By the clock of the reading its countdown is of another war; without one its duels tell.
            XCTAssertEqual(byTheClock.wars.count, late > 4000 ? 2 : 1, "\(late)")
        }
    }

    /// A screen down the list with these pairs and no heading.
    private func page(_ pairs: [(String, String)]) -> [War.Row] {
        pairs.enumerated().flatMap { at, pair -> [War.Row] in
            let y = 0.2 + 0.1 * Double(at)
            return [(0.53, y - 0.01, 0.66, "VS"), (0.28, y, 0.9, pair.0), (0.76, y, 0.9, pair.1)]
        }
    }

    func testAPageWithoutHeadingGoesToTheWarOfItsDuels() {
        let start = Date(timeIntervalSince1970: 1_800_000_000), day = "2027-01-15"
        var log = WarLog()
        log.read(top, at: start, day: day)
        // The same duels a day later, one of them as the Defense list has it: the war read before.
        log.read(page([("Elm", "Fir"), ("Dogwood", "Cedar")]), at: start + 86400, day: day)
        XCTAssertEqual(log.wars.count, 1)
        XCTAssertEqual(log.wars[0].war.battles.count, 4)
        // Half an hour later two of the own players meet others: the next war, whatever the hour says.
        log.read(page([("Cedar", "Hazel"), ("Elm", "Juniper")]), at: start + 86400 + 1800, day: day)
        XCTAssertEqual(log.wars.map(\.war.battles.count), [4, 2])
        // A page of the first war goes there though the second was read last, and one of the second to the second.
        log.read(page([("Cedar", "Dogwood"), ("Larch", "Maple")]), at: start + 86400 + 1900, day: day)
        XCTAssertEqual(log.wars.map(\.war.battles.count), [2, 5])
        log.read(page([("Cedar", "Hazel")]), at: start + 86400 + 2000, day: day)
        XCTAssertEqual(log.wars.map(\.war.battles.count), [5, 2])
    }

    func testAPairThatFitsNoWarBeginsNoneSoonAfterOne() {
        let start = Date(timeIntervalSince1970: 1_800_000_000), day = "2027-01-15"
        func wars(after: TimeInterval) -> [Int] {
            var log = WarLog()
            log.read(top, at: start, day: day)
            log.read(page([("Cedar", "Hazel")]), at: start + after, day: day)
            return log.wars.map(\.war.battles.count)
        }
        // Just after a look at the war no other can have begun, and the name is misread.
        XCTAssertEqual(wars(after: 60), [2])
        // Later it may be the next war's. It is put in neither.
        XCTAssertEqual(wars(after: 1200), [2])
        XCTAssertEqual(wars(after: 7200), [2, 1])
    }

    func testDoublesInASavedFileAreJoinedAndOtherWarsAreNot() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func entry(_ pairs: [(String, String)], after: TimeInterval) -> WarLog.Entry {
            var log = WarLog()
            log.read(page(pairs), at: start + after, day: "2027-01-15")
            return log.wars[0]
        }
        let first = entry([("Cedar", "Dogwood"), ("Elm", "Fir")], after: 0)
        let next = entry([("Cedar", "Hazel"), ("Elm", "Juniper")], after: 4000)
        var again = entry([("Elm", "Fir"), ("Cedar", "Dogwood"), ("Larch", "Maple")], after: 8000)
        again.war.outcome = "VICTORY"
        var log = WarLog()
        log.wars = [first, next, again]
        XCTAssertEqual(log.joinDoubles(), 1)
        XCTAssertEqual(log.wars.map(\.id), [next.id, again.id])
        XCTAssertEqual(log.wars[1].war.battles.count, 3)
        XCTAssertEqual(log.wars[1].war.outcome, "VICTORY")
        XCTAssertEqual(log.wars[1].began, first.began)
        XCTAssertEqual(log.joinDoubles(), 0)
        // Four days apart they are two, whoever met whom.
        log.wars = [first, entry([("Cedar", "Dogwood"), ("Elm", "Fir")], after: 4 * 86400)]
        XCTAssertEqual(log.joinDoubles(), 0)
    }

    /// The player may have removed one pair from both of two entries that hold the same war.
    func testAPairRemovedFromBothEntriesOfAWarIsRemovedOnce() throws {
        func entry(_ id: Int, read: Int) throws -> WarLog.Entry {
            let duels = [("Alder", "Birch"), ("Cedar", "Dogwood"), ("Elm", "Fir")]
            let battles = duels.flatMap { [#"{"attacker":"\#($0.0)","defender":"\#($0.1)","list":"attack","fought":false}"#, #"{"attacker":"\#($0.1)","defender":"\#($0.0)","list":"defence","fought":false}"#] }
            let json = #"{"wars":[{"id":"00000000-0000-0000-0000-00000000000\#(id)","day":"2026-01-01","read":\#(read),"done":true,"war":{"ours":"NORTHREACH","theirs":"SOUTHMARCH","battles":[\#(battles.joined(separator: ","))]}}],"corrections":{},"rosters":{}}"#
            var log = try JSONDecoder().decode(WarLog.self, from: Data(json.utf8))
            log.removePair(log.wars[0].war.lines[1], in: log.wars[0].id)
            XCTAssertTrue(log.wars[0].isRead)
            return log.wars[0]
        }
        var (joined, merged, other) = (WarLog(), WarLog(), WarLog())
        joined.wars = [try entry(1, read: 0), try entry(2, read: 60)]
        XCTAssertEqual(joined.joinDoubles(), 1)
        // And from an exported file.
        (merged.wars, other.wars) = ([try entry(1, read: 0)], [try entry(2, read: 60)])
        merged.merge(other)
        for log in [joined, merged] {
            XCTAssertEqual(log.wars.count, 1)
            XCTAssertEqual(log.wars[0].war.removedCount, 1)
            XCTAssertTrue(log.wars[0].isRead)
        }
    }

    /// Two misreadings of one pair, each removed, are one pair once the names are corrected.
    func testPairsRemovedAreOneWhenTheirNamesBecomeOne() {
        var war = War(of: [War.Battle(attacker: "Alder", defender: "Birch", list: .attack), War.Battle(attacker: "Aldcr", defender: "Bjrch", list: .attack),
                           War.Battle(attacker: "Birch", defender: "Alder", list: .defence)])
        war.remove(war.lines[0])
        war.remove(war.lines[0])
        XCTAssertEqual(war.removedCount, 2)
        war.rename { ["Aldcr": "Alder", "Bjrch": "Birch"][$0] ?? $0 }
        XCTAssertEqual(war.removedCount, 1)
        XCTAssertTrue(war.isEven)
    }

    /// The wars of the owner's own file, which is not in the repository: every one against every other, the later one begun
    /// down its page twenty minutes after the first was read.
    func testOwnWarsAreNeverTakenForEachOther() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("local/diag-2026-12-30zc-combined7/wars.json")
        let data = try? Data(contentsOf: file)
        try XCTSkipIf(data == nil, "no saved wars")
        let saved = try JSONDecoder().decode(WarLog.self, from: data!)
        let wars = saved.wars.filter { $0.war.battles.count > 6 }
        XCTAssertGreaterThan(wars.count, 2)
        var log = saved
        XCTAssertEqual(log.joinDoubles(), 0)
        for old in wars {
            for new in wars {
                for start in stride(from: 0, to: new.war.battles.count - 4, by: 4) {
                    log = WarLog()
                    log.wars = [old]
                    log.wars[0].ends = nil
                    let pairs = new.war.battles[start..<(start + 4)].map { ($0.attacker, $0.defender) }
                    log.read(page(pairs), at: old.read + 1200, day: old.day)
                    XCTAssertEqual(log.wars.count, old.id == new.id ? 1 : 2, "\(old.day), \(new.day), pair \(start)")
                    if old.id != new.id { XCTAssertEqual(log.wars.first?.war, old.war) }
                    // The same page a day later still finds its war.
                    log.read(page(pairs), at: old.read + 86400, day: old.day)
                    XCTAssertEqual(log.wars.count, old.id == new.id ? 1 : 2, "a day later: \(old.day), \(new.day), pair \(start)")
                }
            }
        }
    }

    func testTheBannerTakesWhatLiesUnderItAndNoMore() {
        // One pair has its name just under the edge, so it goes whole; the next, a gap below, stays, and so does the page's heading.
        let heading: War.Row = (0.24, 0.179, 0.95, "KINGDOM WAR"), line = War.frameLine(at: 0.15)
        let title: War.Row = (0.25, 0.095, 1.00, "Picture taken"), text: War.Row = (0.22, 0.120, 0.90, "Scroll on.")
        func pair(_ top: Double, _ left: String, _ right: String) -> [War.Row] {
            [(0, left, right), (0.015, "Level 250 Deity Ursa", "Level 250 Beowulf Hydrus"), (0.030, "Ascension Level 60", "Ascension Level 60")]
                .flatMap { [(0.20, top + $0.0, 0.90, $0.1), (0.70, top + $0.0, 0.90, $0.2)] }
        }
        let below = pair(0.235, "Cedar", "Dogwood")
        XCTAssertEqual(War.uncovered([title, text, line] + pair(0.155, "Alder", "Birch") + below, below: 0.151).map(\.text), below.map(\.text))
        XCTAssertEqual(War.uncovered([title, text, heading] + below, below: 0.177).map(\.text), [heading.text] + below.map(\.text))
    }

    func testReadsThePairsOfBothLists() {
        var war = War()
        XCTAssertEqual(war.read(top), 2)
        XCTAssertEqual(war.read(further), 2)
        XCTAssertEqual(war.read(defence), 2)
        XCTAssertEqual(war.ours, "NORTHREACH")
        XCTAssertEqual(war.theirs, "SOUTHMARCH")
        XCTAssertEqual(war.outcome, "DEFEAT")
        XCTAssertEqual(war.lines, [
            War.Line(list: .attack, own: "Alder", foe: "Birch the Tall", won: false, fought: true),
            War.Line(list: .attack, own: "Cedar", foe: "Dogwood", won: nil, fought: false),
            War.Line(list: .attack, own: "Elm", foe: "Fir", won: true, fought: true),
            War.Line(list: .defence, own: "Alder", foe: "Birch the Tall", won: false, fought: true),
            War.Line(list: .defence, own: "Cedar", foe: "Dogwood", won: true, fought: true),
        ])
    }

    private let attackEnd: [War.Row] = [(0.20, 0.730, 0.90, "Elm"), (0.80, 0.730, 0.90, "Fir"), War.frameLine(at: 0.794)]
    private let defenceEnd: [War.Row] = [(0.21, 0.730, 0.90, "Dogwood"), (0.75, 0.730, 0.90, "Cedar"), War.frameLine(at: 0.783), (0.48, 0.717, 0.60, "VS")]

    /// A screen as a capture takes it in: read into the log, then asked for its notice.
    private func look(_ rows: [War.Row], _ log: inout WarLog, _ teller: inout WarTeller) -> WarNotice? {
        let before = log.wars
        log.read(rows, at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
        return teller.notice(for: log.wars.last!, end: log.end(of: rows), before: before, seen: log.places(on: rows), now: log.wars.last!.read, quiet: 0)
    }

    /// Attack has three pairs and Defense three, both seen to their ends.
    private func whole(_ log: inout WarLog, _ teller: inout WarTeller) -> WarNotice? {
        let third: [War.Row] = [(0.50, 0.587, 0.66, "VS"), (0.20, 0.600, 0.90, "Hazel"), (0.80, 0.600, 0.90, "Ivy")]
        for rows in [top, further + attackEnd, defence] { _ = look(rows, &log, &teller) }
        return look(defence + third + defenceEnd, &log, &teller)
    }

    /// A look at a war: its screens, then the end of the look, so many seconds after the war was read.
    private func glance(_ screens: [[War.Row]], _ log: inout WarLog, at seconds: TimeInterval, file: StaticString = #filePath, line: UInt = #line) -> WarNotice? {
        var teller = WarTeller()
        let readBefore = log.wars.last!.read, now = Date(timeIntervalSince1970: seconds)
        let quiet = log.wars.last!.whole.map { now.timeIntervalSince($0) < 3600 } ?? false
        for (at, rows) in screens.enumerated() {
            let before = log.wars
            log.read(rows, at: Date(timeIntervalSince1970: seconds), day: "2026-01-01")
            let said = teller.notice(for: log.wars.last!, end: log.end(of: rows), before: before, seen: log.places(on: rows), now: now, quiet: 3600)
            XCTAssertEqual(teller.isQuiet(log.wars.last!.id), quiet, file: file, line: line)
            // That the war is read already is told by the first screen and by no other, with the time of the look before.
            XCTAssertEqual(said, at == 0 && !quiet ? .already(read: readBefore, closed: before.last!.isClosed) : nil, file: file, line: line)
        }
        return teller.finish(&log)
    }

    /// The screens without the page's word for how the war ended.
    private func goingOn(_ screens: [[War.Row]]) -> [[War.Row]] { screens.map { $0.filter { $0.text != "DEFEAT" } } }

    private func open(_ log: WarLog) -> Int { log.wars[0].war.battles.filter { $0.winner == nil }.count }

    private var wholeScreens: [[War.Row]] {
        [top, further + attackEnd, defence + [(0.50, 0.587, 0.66, "VS"), (0.20, 0.600, 0.90, "Hazel"), (0.80, 0.600, 0.90, "Ivy")] + defenceEnd]
    }

    /// Cedar against Dogwood, and Elm against Fir, turned the other way.
    private var turned: [War.Row] {
        further.map { row in
            let light = ["Cedar": 0.20, "Dogwood": 0.90, "Elm": 0.20, "Fir": 0.90][row.text]
            return (row.x, row.y, light ?? row.light, row.text)
        } + [(0.53, 0.366, 0.85, "REPLAY")]
    }

    func testAWarReadWholeIsNotWalkedThroughAgain() {
        var (log, teller) = (WarLog(), WarTeller())
        XCTAssertEqual(whole(&log, &teller), .read(pairs: 3))
        // The look that read the war has said so, and ends without a word.
        XCTAssertNil(look(further + attackEnd, &log, &teller))
        XCTAssertNil(teller.finish(&log))
        let held = log.wars[0].war
        // Its result is given, so that it is read already is all there is to say.
        XCTAssertNil(glance(wholeScreens, &log, at: 100))
        XCTAssertEqual(log.wars.count, 1)
        XCTAssertEqual(log.wars[0].war.battles.map(\.winner), held.battles.map(\.winner))
        XCTAssertEqual(log.wars[0].war.battles.count, held.battles.count)
    }

    /// Seen on the phone: a duel nobody had fought got a winner from one reading, and a winner is never unsaid.
    func testADarkenedNameIsNoWinnerWithoutAReplayButton() {
        var war = War()
        // Both pairs darkened, and only Elm's has the button.
        war.read(Array(turned.dropLast()))
        XCTAssertEqual(war.battles.map { "\($0.attacker) \($0.winner != nil) \($0.fought)" }, ["Cedar false false", "Elm true true"])
    }

    /// Seen on the phone: with the heading covered, the header card was saved as a seventeenth duel.
    func testTheHeaderWithoutItsHeadingIsNoDuel() {
        var war = War()
        war.read(top)
        war.read(further)
        let duels = war.battles.count
        war.read([(0.5, 0.29, 0.7, "VS"), (0.25, 0.32, 0.9, "NORTHREACH"), (0.75, 0.32, 0.9, "SOUTHMARCH"),
                  (0.25, 0.335, 0.7, "Level 592"), (0.75, 0.335, 0.7, "Level 593")])
        XCTAssertEqual(war.ours, "NORTHREACH")
        XCTAssertEqual(war.battles.count, duels)
    }

    /// Frames that waited are read after the war is told as read: what they add is part of that look, not news.
    func testAnOutcomeFilledInByTheLookThatReadTheWarIsNoUpdate() {
        var (log, teller) = (WarLog(), WarTeller())
        XCTAssertEqual(whole(&log, &teller), .read(pairs: 3))
        _ = look(turned, &log, &teller)
        XCTAssertNil(teller.finish(&log))
    }

    /// Nothing can change in a war whose result the page gives, so a look that saw part of it asks for no more.
    func testAFinishedWarIsNotAskedToBeScrolledFurther() {
        var (log, teller) = (WarLog(), WarTeller())
        _ = whole(&log, &teller)
        _ = teller.finish(&log)
        XCTAssertEqual(log.wars[0].war.outcome, "DEFEAT")
        XCTAssertNil(glance([top, further + attackEnd], &log, at: 100))
        // A new outcome is still told.
        XCTAssertEqual(glance([top, turned], &log, at: 200)?.lookDetail?.contains("Scroll"), false)
        // Nor is a pair without a list asked for again.
        let bare: [War.Row] = [(0.5, 0.45, 0.9, "VS"), (0.25, 0.45, 0.9, "Iris"), (0.75, 0.45, 0.9, "Juniper"),
                               (0.25, 0.465, 0.7, "Level 250 Deity Ara"), (0.75, 0.465, 0.7, "Level 250 Deity Ara")]
        var notes: [String] = []
        _ = look(bare, &log, &teller)
        XCTAssertEqual(log.wars[0].war.unplaced, 1)
        let told = teller.finish(&log) { notes.append($0) }
        if case .unplaced = told { XCTFail("asked to scroll again") }
        XCTAssertEqual(notes.first, "no notice of pairs without a list: the war is read and the page gives its result")
    }

    func testACutKingdomNameNeverTakesThePlaceOfTheWholeOne() {
        func header(_ theirs: String) -> [War.Row] {
            [(0.24, 0.128, 0.95, "KINGDOM WAR"), (0.52, 0.222, 1.00, "VS"), (0.27, 0.245, 0.99, "NORTHREACH"), (0.75, 0.246, 0.99, theirs)]
        }
        var war = War()
        for theirs in ["SOUTHM", "SOUTHMARCH", "SOUTHM"] { war.read(header(theirs)) }
        XCTAssertEqual(war.theirs, "SOUTHMARCH")
    }

    func testAScreenWithOnePairAndNoCountdownBeginsNoWar() {
        let header: [War.Row] = [(0.24, 0.128, 0.95, "KINGDOM WAR"), (0.52, 0.222, 1.00, "VS"), (0.27, 0.245, 0.99, "NORTHREACH"), (0.75, 0.246, 0.99, "SOUTHMARCH")]
        let pair: [War.Row] = [(0.50, 0.587, 0.66, "VS"), (0.20, 0.600, 0.90, "Hazel"), (0.80, 0.600, 0.90, "Ivy"), (0.20, 0.615, 0.70, "Level 250 Deity Ursa"), (0.80, 0.615, 0.70, "Level 250 Deity Ursa")]
        var log = WarLog()
        log.read(header + pair, at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
        XCTAssertEqual(log.wars.count, 0)
        for more in [[(0.70, 0.128, 0.90, "Ends: 5:37:46")], [(0.50, 0.500, 0.90, "YOUR MATCH")]] as [[War.Row]] {
            var log = WarLog()
            log.read(header + pair + more, at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
            XCTAssertEqual(log.wars.count, 1)
        }
    }

    func testAnotherAppsBannerIsNoPair() {
        var war = War()
        war.read([(0.25, 0.325, 1.00, "Morning run"), (0.86, 0.325, 0.60, "now"), (0.42, 0.348, 0.90, "5 km in 25 minutes"),
                  (0.56, 0.587, 0.64, "VS"), (0.27, 0.600, 0.90, "Hazel"), (0.79, 0.600, 0.90, "Ivy")])
        XCTAssertEqual(war.battles.map(\.attacker), ["Hazel"])
    }

    /// Passing the page of a read war shows no pair: nothing is told, and the next look is told as ever (#117).
    func testALookThatSawNoPairIsNotTold() {
        let entry = WarLog.Entry(war: War(), day: "2027-01-01", read: Date(timeIntervalSince1970: 0), done: true)
        var log = WarLog(), teller = WarTeller(), notes: [String] = []
        log.wars = [entry]
        XCTAssertNotNil(teller.already(entry, now: entry.read, quiet: 0))
        for goesOn in [true, false] {
            XCTAssertNil(teller.finish(&log, goesOn: goesOn) { notes.append($0) })
        }
        XCTAssertEqual(notes, Array(repeating: "no notice at the end of a look: none of the war's pairs was seen", count: 2))
        XCTAssertNil(log.wars[0].whole)
    }

    /// Seen on the phone: the notice came 20 s after the last pair was seen.
    func testALookIsToldAsSoonAsItHasSeenEveryPairAndNotTwice() {
        var (log, teller) = (WarLog(), WarTeller())
        for rows in goingOn(wholeScreens) { _ = look(rows, &log, &teller) }
        let count = open(log)
        teller = WarTeller()
        func see(_ rows: [War.Row]) {
            let before = log.wars
            log.read(rows, at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
            _ = teller.notice(for: log.wars.last!, end: log.end(of: rows), before: before, seen: log.places(on: rows), now: log.wars.last!.read, quiet: 0)
        }
        func tell(goesOn: Bool = true) -> WarNotice? { teller.finish(&log, goesOn: goesOn) }
        let screens = goingOn(wholeScreens)
        see(screens[0])
        XCTAssertNil(teller.seenWhole(log))
        // The page is left for a moment: the part is told, and what it saw still counts when the player is back.
        XCTAssertEqual(tell(), .known(seen: 2, of: 6, open: count))
        XCTAssertNil(tell())
        see(screens[1])
        see(screens[2])
        XCTAssertEqual(teller.seenWhole(log), log.wars[0].id)
        XCTAssertEqual(tell(), .known(seen: 6, of: 6, open: count))
        XCTAssertNil(teller.seenWhole(log))
        // An outcome that comes later in the same look is told too.
        see(turned)
        XCTAssertEqual(teller.seenWhole(log), log.wars[0].id)
        XCTAssertEqual(tell(), .changed(2, seen: 6, of: 6, open: open(log)))
        XCTAssertNil(tell(goesOn: false))
    }

    /// Seen on the phone (#168): the player was asked to scroll a war that had ended since it was read, and was told nothing then.
    func testALookAtAWarThatHasEndedSinceTellsHowItWent() throws {
        var (log, teller) = (WarLog(), WarTeller())
        for rows in goingOn(wholeScreens) { _ = look(rows, &log, &teller) }
        func walk(_ screens: [[War.Row]], at time: TimeInterval) -> WarNotice? {
            teller = WarTeller()
            let closed = log.wars[0].isClosed
            for (at, rows) in screens.enumerated() {
                let before = log.wars
                log.read(rows, at: Date(timeIntervalSince1970: time), day: "2026-01-01")
                _ = teller.notice(for: log.wars.last!, end: log.end(of: rows), before: before, seen: log.places(on: rows), now: log.wars.last!.read, quiet: 0)
                XCTAssertEqual(teller.walkOver(log.wars[0]), closed || at == 2)
            }
            return teller.finish(&log)
        }
        // Told of a minute ago, and a part of it once it has ended: the other list is still asked for.
        XCTAssertNotNil(walk(goingOn(wholeScreens), at: 0))
        let still = log
        guard case .known(seen: 2, of: 6, open: _, left: _, result: "Defeat") = walk([wholeScreens[0]], at: 60) else { return XCTFail("a part") }
        log = still
        let said = try XCTUnwrap(walk(wholeScreens, at: 60))
        guard case let .known(seen: 6, of: 6, open: open, left: nil, result: result?) = said else { return XCTFail("\(said)") }
        XCTAssertEqual(result, log.wars[0].standing())
        XCTAssertTrue(result.hasPrefix("Defeat "), result)
        XCTAssertEqual(open, log.wars[0].war.battles.count { $0.fought && $0.winner == nil })
        XCTAssertEqual(said.lookDetail?.hasPrefix(result + ". 6 pairs seen."), true)
        // It was known to be over when the next look began.
        XCTAssertNil(walk(wholeScreens, at: 9000))
        XCTAssertEqual(WarNotice.changed(1, seen: 26, of: 26, open: 0, result: "Victory 8 – 7").lookDetail, "Victory 8 – 7. 1 duel has a new outcome. 26 pairs seen.")
    }

    /// A lead at the last look was taken for the result of a war that had ended since (#171).
    func testAnEndedWarWhoseResultWasNotReadSaysSo() throws {
        func entry(_ outcome: String?, ends: Date?, winners: Bool = false) -> WarLog.Entry {
            var war = War(of: [War.Battle(attacker: "Alder", defender: "Birch", list: .attack, fought: true, winner: .attacker),
                               War.Battle(attacker: "Birch", defender: "Alder", list: .defence, fought: winners, winner: winners ? .attacker : nil)])
            war.outcome = outcome
            return WarLog.Entry(war: war, day: "2026-01-01", read: Date(timeIntervalSince1970: 0), ends: ends, done: true)
        }
        let end = Date(timeIntervalSince1970: 1000), before = end - 1, after = end + 1
        XCTAssertEqual(entry(nil, ends: end).standing(at: before), "Leading 1 – 0 when read")
        XCTAssertEqual(entry(nil, ends: end).standing(at: after), "1 – 0 when last read. Final result not read.")
        XCTAssertEqual(entry(nil, ends: nil).standing(at: after), "Leading 1 – 0 when read")
        XCTAssertEqual(entry("VICTORY", ends: end).standing(at: after), "Victory 1 – 0")
        // With every duel decided the count is the last one.
        XCTAssertEqual(entry(nil, ends: end, winners: true).standing(at: after), "Level 1 – 1 when read")
        XCTAssertTrue(entry(nil, ends: end).csv.contains(",Not read,Attack,1,"))
        XCTAssertTrue(entry(nil, ends: end).markdown.contains("| Not read | Attack | 1 |"))
        XCTAssertTrue(entry(nil, ends: .distantFuture).csv.contains(",,Attack,1,"))
    }

    /// Seen on the phone (#169): both names of a pair half under the status bar were misread, and it was counted twice.
    func testTheTopmostPairMisreadIsNoNewPair() {
        let pairs = [("Alder", "Birch"), ("Cedar", "Dogwood"), ("Elm", "Fir"), ("Gorse", "Hazel"), ("Ivy", "Juniper"), ("Larch", "Maple")]
        func screen(_ shown: [(String, String)?], tab: Bool = false) -> [War.Row] {
            (tab ? [(0.28, 0.05, 0.99, "Attack"), (0.72, 0.05, 0.99, "Defense")] : []) + shown.enumerated().flatMap { at, pair -> [War.Row] in
                guard let pair else { return [] }
                let y = 0.12 + 0.1 * Double(at)
                return [(0.5, y - 0.01, 0.6, "VS"), (0.2, y, 0.9, pair.0), (0.8, y, 0.9, pair.1), (0.2, y + 0.016, 0.9, "Level 250 Deity Ursa"), (0.8, y + 0.016, 0.9, "Level 250 Deity Ursa")]
            }
        }
        func names(_ screens: [[War.Row]]) -> [String] {
            var war = War()
            for rows in screens { war.read(rows) }
            return war.battles.map(\.attacker)
        }
        let junk = ("Ced4n", "D0gwoocl"), all = pairs.map(\.0)
        // Down the list, and back to where the second pair stands half hidden.
        XCTAssertEqual(names([screen(Array(pairs[0..<4]), tab: true), screen([junk] + pairs[2..<6])]), all)
        // Up the list a pair that stands over the known ones is new, and the one above it too.
        XCTAssertEqual(Set(names([screen(Array(pairs[3..<6])), screen(Array(pairs[2..<5])), screen(Array(pairs[1..<4])), screen(Array(pairs[0..<3]))])), Set(all))
        // A card that was not read leaves room for its pair.
        XCTAssertEqual(Set(names([screen([pairs[0], nil, pairs[2], pairs[3]]), screen(Array(pairs[1..<6]))])), Set(all))
    }

    /// Stops are signalled until this, and its end is felt once: nothing for a walk left part way or a war closed before it.
    func testAWalkThroughAReadWarEndsWhenEveryPairIsSeen() {
        var (log, teller) = (WarLog(), WarTeller())
        for rows in goingOn(wholeScreens) { _ = look(rows, &log, &teller) }
        XCTAssertTrue(teller.walkOver(log.wars[0]), "the look that read it")
        XCTAssertFalse(teller.walkEnds(log.wars[0]), "told as read, not as walked through")
        teller = WarTeller()
        XCTAssertFalse(teller.walkOver(log.wars[0]), "no look yet")
        var over: [Bool] = [], ends: [Bool] = []
        for rows in goingOn(wholeScreens) + goingOn(wholeScreens) {
            let before = log.wars
            log.read(rows, at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
            _ = teller.notice(for: log.wars.last!, end: log.end(of: rows), before: before, seen: log.places(on: rows), now: log.wars.last!.read, quiet: 0)
            over.append(teller.walkOver(log.wars[0]))
            ends.append(teller.walkEnds(log.wars[0]))
        }
        XCTAssertEqual(over, [false, false, true, true, true, true])
        XCTAssertEqual(ends, [false, false, true, false, false, false])
        // A war whose result the page gives is closed: nothing to walk through, and nothing to feel.
        (log, teller) = (WarLog(), WarTeller())
        for rows in wholeScreens { _ = look(rows, &log, &teller) }
        teller = WarTeller()
        _ = look(wholeScreens[0], &log, &teller)
        XCTAssertTrue(log.wars[0].isClosed)
        XCTAssertTrue(teller.walkOver(log.wars[0]))
        XCTAssertFalse(teller.walkEnds(log.wars[0]))
    }

    /// Seen on the phone: a war saved as read, with 8 pairs in Attack and 7 in Defense, was told as read.
    func testListsOfDifferentLengthsAreNoWarReadWhole() throws {
        var (log, teller) = (WarLog(), WarTeller())
        _ = whole(&log, &teller)
        XCTAssertTrue(log.wars[0].isRead)
        func saved(_ change: (inout [[String: Any]]) -> Void) throws -> WarLog {
            var file = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(log)) as? [String: Any])
            var wars = try XCTUnwrap(file["wars"] as? [[String: Any]]), war = try XCTUnwrap(wars[0]["war"] as? [String: Any])
            var battles = try XCTUnwrap(war["battles"] as? [[String: Any]])
            change(&battles)
            war["battles"] = battles
            wars[0]["war"] = war
            file["wars"] = wars
            return try JSONDecoder().decode(WarLog.self, from: JSONSerialization.data(withJSONObject: file))
        }
        var short = try saved { $0.removeAll { $0["list"] as? String == "defence" && $0["attacker"] as? String == "Hazel" } }
        XCTAssertEqual(short.wars[0].war.battles.count, 5)
        XCTAssertEqual(short.wars[0].done, true)
        XCTAssertFalse(short.wars[0].isRead)
        // The pair is read again, and the war is whole.
        teller = WarTeller()
        var said: [WarNotice?] = []
        for rows in wholeScreens { said.append(look(rows, &short, &teller)) }
        XCTAssertTrue(short.wars[0].isRead)
        XCTAssertEqual(said.last, .read(pairs: 3))
    }

    /// A pair the player removed was read, so the war is not asked for again; its duel stands in the other list.
    func testARemovedPairLeavesTheWarRead() throws {
        var (log, teller) = (WarLog(), WarTeller())
        // The two lists of these screens name other players: their duels are made each other's here.
        let mirrored = #"{"wars":[{"id":"00000000-0000-0000-0000-000000000001","day":"2026-01-01","read":0,"done":true,"war":{"ours":"NORTHREACH","theirs":"SOUTHMARCH","battles":[{"attacker":"Alder","defender":"Birch","list":"attack","fought":false},{"attacker":"Cedar","defender":"Dogwood","list":"attack","fought":false},{"attacker":"Birch","defender":"Alder","list":"defence","fought":false},{"attacker":"Dogwood","defender":"Cedar","list":"defence","fought":false}]}}],"corrections":{},"rosters":{}}"#
        log = try JSONDecoder().decode(WarLog.self, from: Data(mirrored.utf8))
        let id = log.wars[0].id
        log.removePair(log.wars[0].war.lines[2], in: id)
        XCTAssertEqual(log.wars[0].war.lines.count, 3)
        XCTAssertTrue(log.wars[0].isRead)
        XCTAssertEqual(teller.already(log.wars[0], now: log.wars[0].read, quiet: 0), .already(read: log.wars[0].read, closed: false, removed: 1))
        // Both halves of a duel removed are as many in each list too.
        log.removePair(log.wars[0].war.lines[0], in: id)
        XCTAssertTrue(log.wars[0].isRead)
        // A removed pair that is no duel of the other list never made the lists as long.
        var odd = try JSONDecoder().decode(WarLog.self, from: Data(mirrored.replacing(#""defender":"Alder""#, with: #""defender":"Elm""#).replacing(#""attacker":"Birch""#, with: #""attacker":"Fir""#).utf8))
        odd.removePair(odd.wars[0].war.lines[2], in: id)
        XCTAssertFalse(odd.wars[0].isRead)
    }

    func testTheEndOfALookSaysHowManyDuelsHaveNoOutcome() {
        XCTAssertEqual(WarNotice.changed(2, seen: 26, of: 26, open: 5).lookDetail,
                       "2 duels have a new outcome. 5 duels still have no outcome. 26 pairs seen.")
        XCTAssertEqual(WarNotice.known(seen: 26, of: 26, open: 5).lookDetail,
                       "The war is already read. 26 pairs seen, nothing new. 5 duels still have no outcome.")
        XCTAssertEqual(WarNotice.changed(1, seen: 2, of: 26, open: 1).lookDetail, "1 duel has a new outcome. 1 duel still has no outcome. 2 of 26 pairs seen so far.")
        XCTAssertEqual(WarNotice.known(seen: 26, of: 26, open: 0).lookDetail, "The war is already read. 26 pairs seen, nothing new.")
    }

    /// Seen on the phone (#178): a war read to its ends was asked to be scrolled again 37 seconds later.
    func testAWarJustReadWholeIsQuietAndAChangeIsAlwaysTold() throws {
        var (log, teller) = (WarLog(), WarTeller())
        // A war that is going on: one whose result the page gives is asked for no more.
        for rows in goingOn(wholeScreens) { _ = look(rows, &log, &teller) }
        XCTAssertEqual(log.wars[0].whole, Date(timeIntervalSince1970: 0))
        // The time is saved, and a look at a part neither ends nor renews it.
        log = try JSONDecoder().decode(WarLog.self, from: JSONEncoder().encode(log))
        XCTAssertNil(glance(goingOn([top]), &log, at: 37))
        XCTAssertNil(glance(goingOn([top]), &log, at: 3599))
        XCTAssertEqual(glance(goingOn([top]), &log, at: 3600), .known(seen: 2, of: 6, open: open(log)))
        XCTAssertEqual(glance(goingOn(wholeScreens), &log, at: 3601), .known(seen: 6, of: 6, open: open(log)))
        // That look read both lists to their ends, and so does a quiet one.
        XCTAssertNil(glance(goingOn(wholeScreens), &log, at: 7000))
        XCTAssertNil(glance(goingOn([top]), &log, at: 10000))
        XCTAssertEqual(glance([turned], &log, at: 10001), .changed(2, seen: 2, of: 6, open: open(log)))
        // It has ended since: told with its score when every pair was seen, else with the word alone.
        let still = log
        let result = glance(wholeScreens, &log, at: 10002)
        XCTAssertEqual(result?.lookDetail?.hasPrefix(log.wars[0].standing() + ". "), true)
        log = still
        XCTAssertEqual(glance([top], &log, at: 10002)?.lookDetail?.hasPrefix("Defeat. 2 of 6 pairs seen so far."), true)
        // What a look reads after the last pair is no new reading of the whole war.
        log = still
        teller = WarTeller()
        for (at, rows) in goingOn(wholeScreens + [top]).enumerated() {
            let before = log.wars, now = Date(timeIntervalSince1970: 20000 + Double(at))
            log.read(rows, at: now, day: "2026-01-01")
            _ = teller.notice(for: log.wars[0], end: log.end(of: rows), before: before, seen: log.places(on: rows), now: now, quiet: 3600)
            if at >= 2 { _ = teller.finish(&log, goesOn: at == 2) }
        }
        XCTAssertEqual(log.wars[0].whole, Date(timeIntervalSince1970: 20002))
        // Saved before the time was kept.
        log = still
        log.wars[0].whole = nil
        XCTAssertNotNil(glance(goingOn([top]), &log, at: 10003))
    }

    func testTheQuietTimeIsTheOneChosen() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "quiet-\(UUID())"))
        var (log, teller) = (WarLog(), WarTeller())
        for rows in goingOn(wholeScreens) { _ = look(rows, &log, &teller) }
        func isQuiet(after seconds: TimeInterval) -> Bool {
            var teller = WarTeller()
            let said = teller.already(log.wars[0], now: Date(timeIntervalSince1970: seconds), quiet: QuietTime.current(in: defaults))
            XCTAssertEqual(said == nil, teller.isQuiet(log.wars[0].id))
            return said == nil
        }
        XCTAssertEqual([isQuiet(after: 0), isQuiet(after: 599), isQuiet(after: 600)], [true, true, false])
        defaults.set(0.0, forKey: QuietTime.key)
        XCTAssertFalse(isQuiet(after: 0))
        for chosen in QuietTime.choices.dropFirst() {
            defaults.set(chosen, forKey: QuietTime.key)
            XCTAssertEqual([isQuiet(after: chosen - 1), isQuiet(after: chosen)], [true, false])
        }
        XCTAssertTrue(QuietTime.choices.contains(QuietTime.standard))
    }

    /// Nor is the end of the walk felt, or a pair without a list asked for.
    func testAQuietLookIsNotFeltAndAsksForNothing() {
        let bare: [War.Row] = [(0.5, 0.45, 0.9, "VS"), (0.25, 0.45, 0.9, "Iris"), (0.75, 0.45, 0.9, "Juniper"),
                               (0.25, 0.465, 0.7, "Level 250 Deity Ara"), (0.75, 0.465, 0.7, "Level 250 Deity Ara")]
        for quiet in [0.0, 600] {
            var (log, teller) = (WarLog(), WarTeller())
            for rows in goingOn(wholeScreens) { _ = look(rows, &log, &teller) }
            teller = WarTeller()
            func see(_ rows: [War.Row]) -> Bool {
                let before = log.wars, now = Date(timeIntervalSince1970: 37)
                log.read(rows, at: now, day: "2026-01-01")
                _ = teller.notice(for: log.wars[0], end: log.end(of: rows), before: before, seen: log.places(on: rows), now: now, quiet: quiet)
                return teller.walkEnds(log.wars[0])
            }
            XCTAssertEqual(goingOn(wholeScreens).map(see), [false, false, quiet == 0])
            _ = see(bare)
            XCTAssertEqual(log.wars[0].war.unplaced, 1)
            var notes: [String] = []
            let told = teller.finish(&log) { notes.append($0) }
            if case .unplaced = told { XCTAssertEqual(quiet, 0) } else { XCTAssertEqual(quiet, 600) }
            XCTAssertEqual(notes.first, quiet == 0 ? nil : "no notice of pairs without a list: the war had just been read whole when the look began")
        }
    }

    func testAWarReadInPartHasNoQuietTime() {
        var (log, teller) = (WarLog(), WarTeller())
        for rows in goingOn([top, further + attackEnd]) { _ = look(rows, &log, &teller) }
        XCTAssertNil(log.wars[0].whole)
        let before = log.wars
        teller = WarTeller()
        log.read(goingOn([top])[0], at: Date(timeIntervalSince1970: 37), day: "2026-01-01")
        XCTAssertEqual(teller.notice(for: log.wars[0], end: nil, before: before, now: Date(timeIntervalSince1970: 37), quiet: 3600), .begun)
        XCTAssertFalse(teller.isQuiet(log.wars[0].id))
    }

    func testALookThatSawAllOfOneListNamesTheOther() {
        var (log, teller) = (WarLog(), WarTeller())
        // A war that is going on: one whose result the page gives is asked for no more.
        for rows in goingOn(wholeScreens) { _ = look(rows, &log, &teller) }
        XCTAssertEqual(glance(goingOn([top, further + attackEnd]), &log, at: 3600), .known(seen: 3, of: 6, open: open(log), left: .defence))
        XCTAssertEqual(WarNotice.known(seen: 13, of: 26, open: 0, left: .defence).lookDetail, "13 of 26 pairs seen so far. Scroll Defense as well.")
        XCTAssertEqual(WarNotice.changed(1, seen: 13, of: 26, open: 0, left: .attack).lookDetail,
                       "1 duel has a new outcome. 13 of 26 pairs seen so far. Scroll Attack as well.")
    }

    func testAWinnerIsNotUnsaidAndTheOppositeOneIsTaken() {
        var log = WarLog()
        log.read(further, at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
        let won = log.wars[0].war.battles.map(\.winner)
        // Both names of a pair as light as each other: no winner to be seen.
        log.read(further.map { ($0.x, $0.y, 0.9, $0.text) }, at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
        XCTAssertEqual(log.wars[0].war.battles.map(\.winner), won)
        var lines: [String] = []
        log.read(turned, at: Date(timeIntervalSince1970: 0), day: "2026-01-01", note: { lines.append($0) })
        XCTAssertNotEqual(log.wars[0].war.battles.map(\.winner), won)
        XCTAssertTrue(lines.contains { $0.hasSuffix("outcomes read the opposite way, the new one taken") })
    }

    func testAHalfReadWarIsContinuedInANewCapture() {
        var (log, teller) = (WarLog(), WarTeller())
        for rows in [top, further + attackEnd] { _ = look(rows, &log, &teller) }
        teller = WarTeller()
        let third: [War.Row] = [(0.50, 0.587, 0.66, "VS"), (0.20, 0.600, 0.90, "Hazel"), (0.80, 0.600, 0.90, "Ivy")]
        XCTAssertEqual(look(defence, &log, &teller), .begun)
        XCTAssertEqual(look(defence + third + defenceEnd, &log, &teller), .read(pairs: 3))
        XCTAssertEqual(log.wars.count, 1)
    }

    func testAScreenTakenForAnotherWarDoesNotStartTheRealOneOver() {
        var (log, teller) = (WarLog(), WarTeller())
        _ = whole(&log, &teller)
        let real = log.wars[0].id
        let other = top.map { (row: War.Row) -> War.Row in (row.x, row.y, row.light, row.text == "SOUTHMARCH" ? "EASTFOLD" : row.text) }
        _ = look(other, &log, &teller)
        XCTAssertEqual(log.wars.count, 2)
        _ = look(top, &log, &teller)
        XCTAssertEqual(log.wars.count, 2)
        XCTAssertEqual(log.wars.last?.id, real)
    }

    func testTellsThatTheReadingHasBegunThenEachEnd() {
        var (log, teller) = (WarLog(), WarTeller())
        XCTAssertEqual(look(top, &log, &teller), .begun)
        XCTAssertNil(look(further, &log, &teller))
        XCTAssertEqual(look(further + attackEnd, &log, &teller), .ended(.attack))
        XCTAssertNil(look(further + attackEnd, &log, &teller))
        XCTAssertNil(look(defence, &log, &teller))
        // Attack has three pairs here and Defense two.
        XCTAssertEqual(look(defence + defenceEnd, &log, &teller), .short(.defence, attack: 3, defence: 2))
        let third: [War.Row] = [(0.50, 0.587, 0.66, "VS"), (0.20, 0.600, 0.90, "Hazel"), (0.80, 0.600, 0.90, "Ivy")]
        XCTAssertEqual(look(defence + third + defenceEnd, &log, &teller), .read(pairs: 3))
    }

    func testTheGauntletIsNotTheWarPage() {
        XCTAssertTrue(War.isGauntlet(["GAUNTLET", "VS", "FLOOR: 8", "Level 250"]))
        XCTAssertFalse(War.isGauntlet(["KINGDOM WAR", "Gauntlet", "VS", "Level 250"]))
    }

    func testACaptureStartedAgainKeepsTheListAlreadyReadToItsEnd() {
        var (log, teller) = (WarLog(), WarTeller())
        _ = look(top, &log, &teller)
        _ = look(further + attackEnd, &log, &teller)
        teller = WarTeller()
        XCTAssertEqual(look(defence, &log, &teller), .begun)
        XCTAssertEqual(look(defence + defenceEnd, &log, &teller), .short(.defence, attack: 3, defence: 2))
    }

    func testAnEndSeenBeforeItsListIsKnownCounts() {
        var (log, teller) = (WarLog(), WarTeller())
        // Started down the Attack list, with no heading read yet.
        XCTAssertEqual(look(further, &log, &teller), .begun)
        XCTAssertNil(look(further + [War.frameLine(at: 0.41)], &log, &teller))
        XCTAssertEqual(log.wars.last?.war.ended, [])
        // The heading tells which list the end was of.
        XCTAssertEqual(look(top, &log, &teller), .ended(.attack))
        XCTAssertNil(look(top, &log, &teller))
    }

    func testAnEndStandsAfterTheNameUnderItIsCorrected() {
        var log = WarLog()
        log.read(top, at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
        log.read(further + attackEnd, at: Date(timeIntervalSince1970: 1), day: "2026-01-01")
        log.correct("Elm", to: "Rowan")
        XCTAssertEqual(log.wars.last?.war.ended, [.attack])
    }

    /// The Attack list read to its end, under the pair of Elm and Fir.
    private func readToTheEndOfAttack() -> WarLog {
        var log = WarLog()
        log.read(top, at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
        log.read(further + attackEnd, at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
        return log
    }

    func testAnEndStandsWhenTheNamesOfItsPairChange() {
        // Read longer later, with no line in view: the attacker, then the defender.
        for (left, right) in [("Elmm", "Fir"), ("Elm", "Firr")] {
            var log = readToTheEndOfAttack()
            log.read(further + [(0.20, 0.600, 0.9, left), (0.80, 0.600, 0.9, right)], at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
            XCTAssertEqual(log.wars[0].war.ended, [.attack], left + right)
            // The end in view again, with the shorter reading of the name.
            XCTAssertEqual(log.end(of: further + attackEnd), .attack, left + right)
        }
        var log = readToTheEndOfAttack()
        log.correct("Fir", to: "Rowan")
        XCTAssertEqual(log.wars[0].war.ended, [.attack])
        log = readToTheEndOfAttack()
        log.learn(["NORTHREACH": ["E1m"], "SOUTHMARCH": ["F1r"]])
        XCTAssertEqual(log.wars[0].war.ended, [.attack])
    }

    func testAnEndStandsWhenAPairAboveItIsAddedOrTheScreenJoinsByTheCountdown() {
        var log = readToTheEndOfAttack()
        log.read(further + [(0.50, 0.587, 0.66, "VS"), (0.20, 0.600, 0.9, "Hazel"), (0.80, 0.600, 0.9, "Ivy")] + attackEnd, at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
        XCTAssertEqual(log.wars[0].war.ended, [.attack])
        var (joined, teller) = (WarLog(), WarTeller())
        func look(_ rows: [War.Row]) -> WarNotice? {
            let before = joined.wars
            joined.read(rows, at: Date(timeIntervalSince1970: 0), day: "2026-01-01", taken: Date(timeIntervalSince1970: 0))
            return teller.notice(for: joined.wars.last!, end: joined.end(of: rows), before: before, now: Date(), quiet: 0)
        }
        XCTAssertEqual(look(going("Ends: 20:00:00")), .begun)
        XCTAssertEqual(look(further + attackEnd), .ended(.attack))
        // The other kingdom's name is misread, and the countdown tells that it is the same war.
        XCTAssertNil(look(going("Ends: 20:00:00", "SQUTHNLARCII")))
        XCTAssertEqual(joined.wars.count, 1)
        XCTAssertEqual(joined.wars[0].war.ended, [.attack])
    }

    func testAPairAddedAboveTheLastOnesCompletesAShortList() {
        var (log, teller) = (WarLog(), WarTeller())
        _ = look(top, &log, &teller)
        _ = look(further + attackEnd, &log, &teller)
        XCTAssertEqual(look(defence + defenceEnd, &log, &teller), .short(.defence, attack: 3, defence: 2))
        // Scrolled back up, with no end in view.
        let third: [War.Row] = [(0.50, 0.587, 0.66, "VS"), (0.20, 0.600, 0.90, "Hazel"), (0.80, 0.600, 0.90, "Ivy")]
        XCTAssertEqual(look(defence + third, &log, &teller), .read(pairs: 3))
        XCTAssertNil(look(defence + third, &log, &teller))
    }

    func testAWarReadBeforeTheCaptureIsNotToldAgainWithoutAnEndInView() {
        var (log, teller) = (WarLog(), WarTeller())
        for rows in [top, further + attackEnd, defence + defenceEnd] { _ = look(rows, &log, &teller) }
        teller = WarTeller()
        XCTAssertEqual(look(top, &log, &teller), .begun)
        XCTAssertNil(look(further, &log, &teller))
    }

    func testALineElsewhereIsNoEndOfAList() {
        var war = War()
        war.read(top)
        // Far under the last pair, as when its own pair is hidden behind the buttons.
        war.read(further + [War.frameLine(at: 0.60)])
        // Under the frame of the player's own match, with the tabs below the edge of the screen.
        war.read([(0.22, 0.800, 0.9, "Alder"), (0.73, 0.800, 0.9, "Birch the Tall"), (0.22, 0.60, 0.9, "YOUR MATCH"), War.frameLine(at: 0.855)])
        XCTAssertEqual(war.ended, [])
        war.read(further + attackEnd)
        XCTAssertEqual(war.ended, [.attack])
    }

    func testAWarWithNoPairFoughtCanBeReadToItsEnd() {
        var war = War()
        war.read(top.filter { $0.text != "REPLAY" }.map { ($0.x, $0.y, 0.9, $0.text) })
        war.read(further.filter { $0.text != "REPLAY" }.map { ($0.x, $0.y, 0.9, $0.text) } + attackEnd)
        XCTAssertEqual(war.ended, [.attack])
        XCTAssertFalse(war.lines.contains { $0.fought })
    }

    func testFindsAThinLightLineWithBlackAroundIt() {
        let (width, height) = (100, 1000)
        var grey = [UInt8](repeating: 0, count: width * height)
        func fill(_ rows: Range<Int>, columns: Range<Int> = 0..<100) {
            for y in rows { for x in columns { grey[y * width + x] = 90 } }
        }
        fill(500..<502)
        // A button is thick, and a line of text does not reach across.
        fill(600..<640)
        fill(700..<702, columns: 20..<60)
        // The round buttons in front of a frame's line change nothing.
        fill(800..<802)
        fill(790..<812, columns: 13..<27)
        XCTAssertEqual(War.lines(in: grey, width: width, height: height), [0.501, 0.801])
    }

    func testAWarSavedWithoutTheEndsIsStillRead() throws {
        let war = try JSONDecoder().decode(War.self, from: Data(#"{"battles":[]}"#.utf8))
        XCTAssertEqual(war.ended, [])
    }

    func testTheOpponentOfOnesOwnMatchIsNoKingdom() {
        var log = WarLog()
        log.read(top, at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
        // Scrolled so that the header's "VS" was not read.
        log.read([(0.24, 0.099, 0.5, "KINGDOM WAR"), (0.46, 0.488, 0.4, "VS"), (0.23, 0.510, 0.5, "Alder"), (0.72, 0.510, 0.5, "Birch the Tall")],
                 at: Date(timeIntervalSince1970: 1), day: "2026-01-01")
        XCTAssertEqual(log.wars.count, 1)
        XCTAssertEqual(log.wars.last?.war.theirs, "SOUTHMARCH")
    }

    /// From one grey picture of the page: rows from the top, boxes from the foot, the lightest tenth of each box.
    func testTheLightnessOfATextIsTheMeanOfItsLightestTenth() {
        var grey = [UInt8](repeating: 10, count: 100 * 40)
        // Ten light pixels of the hundred in a box in the upper left, two of them lighter still.
        for x in 0..<10 { grey[5 * 100 + x] = x < 2 ? 255 : 204 }
        let box = CGRect(x: 0, y: 0.75, width: 0.1, height: 0.25)
        XCTAssertEqual(War.lightness(of: box, in: grey, width: 100, height: 40), (2 * 255 + 8 * 204) / 10 / 255.0, accuracy: 0.001)
        // The same box at the foot holds none of them.
        XCTAssertEqual(War.lightness(of: CGRect(x: 0, y: 0, width: 0.1, height: 0.25), in: grey, width: 100, height: 40), 10 / 255.0, accuracy: 0.001)
        XCTAssertEqual(War.lightness(of: CGRect(x: 2, y: 0, width: 0.1, height: 0.25), in: grey, width: 100, height: 40), 0)
    }

    func testAWarThatIsGoingOnHasNoOutcome() {
        var war = War()
        war.read([
            (0.24, 0.177, 0.50, "KINGDOM WAR"), (0.80, 0.176, 0.48, "Ends: 23:55:43"), (0.42, 0.270, 0.51, "VS"),
            (0.22, 0.294, 0.51, "NORTHREACH"), (0.69, 0.294, 0.51, "SOUTHMARCH"),
            (0.22, 0.471, 0.50, "YOUR MATCH"), (0.50, 0.509, 0.50, "VICTORY"),
            (0.22, 0.625, 0.51, "Alder"), (0.45, 0.619, 0.49, "REPLAY"), (0.73, 0.626, 0.25, "Birch the Tall"),
        ])
        XCTAssertNil(war.outcome)
        XCTAssertEqual(war.ours, "NORTHREACH")
        XCTAssertTrue(war.battles.isEmpty)
    }

    func testTheGamesWordForAWonWarIsReadWithItsMark() {
        var war = War()
        war.read([
            (0.24, 0.177, 0.50, "KINGDOM WAR"), (0.42, 0.270, 0.51, "VS"), (0.22, 0.294, 0.51, "NORTHREACH"), (0.69, 0.294, 0.51, "SOUTHMARCH"),
            (0.50, 0.450, 0.50, "VICTORY!"),
        ])
        XCTAssertEqual(war.outcome, "VICTORY")
        XCTAssertEqual(war.standing, .victory)
    }

    func testAWarsDayIsWrittenWithTheTimeItWasFirstRead() throws {
        var log = WarLog()
        let zone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        log.read(top, at: Date(timeIntervalSince1970: 1_800_000_000), day: "2027-01-15")
        log.read(top, at: Date(timeIntervalSince1970: 1_800_003_600), day: "2027-01-15")
        XCTAssertEqual(log.wars[0].when(in: zone), "2027-01-15 08:00")
        // A war saved before the moment was kept has its day alone.
        var old = log.wars[0]
        old.began = nil
        XCTAssertEqual(old.when(in: zone), "2027-01-15")
    }

    func testAScreenGoesToTheWarItBelongsTo() {
        var log = WarLog()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        // Without the names of the kingdoms the screen begins a war, and the top of the page then names it.
        XCTAssertEqual(log.read(further, at: start, day: "2026-12-27"), 2)
        XCTAssertEqual(log.read(top, at: start + 60, day: "2026-12-27"), 2)
        XCTAssertEqual(log.wars.count, 1)
        XCTAssertEqual(log.wars[0].war.theirs, "SOUTHMARCH")
        XCTAssertEqual(log.wars[0].war.battles.count, 3)
        // The same kingdom two days later is the same war, another kingdom is a new one, and so is a list of other players.
        log.read(top, at: start + 2 * 86400, day: "2026-12-29")
        XCTAssertEqual(log.wars.count, 1)
        log.read(top.map { ($0.x, $0.y, $0.light, $0.text == "SOUTHMARCH" ? "EASTFOLD" : $0.text) }, at: start + 2 * 86400 + 60, day: "2026-12-29")
        XCTAssertEqual(log.wars.map(\.day), ["2026-12-27", "2026-12-29"])
        log.read(page([("Hazel", "Juniper"), ("Larch", "Maple")]), at: start + 4 * 86400, day: "2026-12-31")
        XCTAssertEqual(log.wars.count, 3)
        // A screen of something else is not a war.
        XCTAssertEqual(log.read([(0.5, 0.5, 0.9, "PLAYER")], at: start, day: "2026-12-27"), 0)
        XCTAssertEqual(log.wars.count, 3)
    }

    func testACorrectedNameIsKeptForLaterReadings() {
        var log = WarLog()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        log.read(top, at: start, day: "2026-12-27")
        log.correct("Birch the Tall", to: "B!rch the Tall")
        log.correct("SOUTHMARCH", to: "Southmarch [SM]")
        XCTAssertEqual(log.wars[0].war.lines[0].foe, "B!rch the Tall")
        XCTAssertEqual(log.wars[0].war.theirs, "Southmarch [SM]")
        // The same screens again, and the other list: the names come out as corrected, and nothing is added twice.
        log.read(top, at: start + 60, day: "2026-12-27")
        log.read(defence, at: start + 120, day: "2026-12-27")
        XCTAssertEqual(log.wars.count, 1)
        XCTAssertEqual(log.wars[0].war.theirs, "Southmarch [SM]")
        XCTAssertEqual(log.wars[0].war.lines.map(\.foe), ["B!rch the Tall", "Dogwood", "B!rch the Tall", "Dogwood"])
        XCTAssertEqual(log.wars[0].war.lines.map(\.list), [.attack, .attack, .defence, .defence])
        // A new war against the same kingdom is known by its corrected name.
        log.read(top, at: start + 30 * 86400, day: "2027-01-26")
        XCTAssertEqual(log.wars.map(\.war.theirs), ["Southmarch [SM]", "Southmarch [SM]"])
    }

    private let wisp = "Ash o' the Vale", garbled = "Ash oöóöithe Vale"

    /// An attack and a defence screen of one pair, the player's name as given.
    private func list(_ kingdom: String, _ left: String, _ right: String) -> [War.Row] {
        [(0.50, 0.12, 0.9, "KINGDOM WAR"), (0.50, 0.50, 0.9, "YOUR MATCH"), (0.50, 0.21, 0.9, "VS"), (0.25, 0.23, 0.9, "NORTHREACH"), (0.75, 0.23, 0.9, "SOUTHMARCH"),
         (0.25, 0.50, 0.9, "Attack"), (0.75, 0.50, 0.9, "Defense"), (0.50, 0.55, 0.9, kingdom),
         (0.20, 0.60, 0.9, left), (0.80, 0.60, 0.9, right), (0.20, 0.62, 0.9, "Level 250 Deity Ursa"), (0.80, 0.62, 0.9, "Level 250 Deity Ursa")]
    }

    /// A swipe left takes a pair out of the war, and no later reading brings it back until the war is reset.
    func testARemovedPairStaysRemovedUntilTheWarIsReset() throws {
        var log = WarLog()
        func read(_ rows: [War.Row]) { log.read(rows, at: Date(timeIntervalSince1970: 0), day: "2026-01-01") }
        read(list("NORTHREACH", "Ash", "Birch"))
        read(list("NORTHREACH", "Cedar", "Dogwood"))
        let id = log.wars[0].id
        log.removePair(log.wars[0].war.lines[0], in: id)
        read(list("NORTHREACH", "Ash", "Birch"))
        XCTAssertEqual(log.wars[0].war.lines.map(\.own), ["Cedar"])
        XCTAssertEqual(try JSONDecoder().decode(WarLog.self, from: JSONEncoder().encode(log)), log)
        log.remove(id)
        read(list("NORTHREACH", "Ash", "Birch"))
        XCTAssertEqual(log.wars[0].war.lines.map(\.own), ["Ash"])
    }

    /// A reset leaves the war where it was, empty, so that no older one takes its place, and the next screens fill it.
    func testAResetWarIsKeptEmptyAndReadAgain() {
        var log = WarLog()
        func read(_ rows: [War.Row], at time: TimeInterval) { log.read(rows, at: Date(timeIntervalSince1970: time), day: "2026-01-01") }
        read(list("NORTHREACH", "Ash", "Birch"), at: 0)
        read(list("NORTHREACH", "Cedar", "Dogwood"), at: 1)
        let id = log.wars[0].id
        log.removePair(log.wars[0].war.lines[0], in: id)
        XCTAssertEqual(log.reset(id), 1)
        XCTAssertEqual(log.wars.map(\.id), [id])
        XCTAssertEqual(log.wars[0].war.lines, [])
        XCTAssertEqual(log.wars[0].war.theirs, "SOUTHMARCH")
        XCTAssertFalse(log.wars[0].isRead)
        read(list("NORTHREACH", "Ash", "Birch"), at: 2)
        XCTAssertEqual(log.wars.map(\.id), [id])
        XCTAssertEqual(log.wars[0].war.lines.map(\.own), ["Ash"])
    }

    /// A swipe right puts a pair without a list in one, and then none is asked about.
    func testAPairWithoutAListIsMovedAndNoLongerAskedAbout() {
        var (log, teller) = (WarLog(), WarTeller())
        // Without the list's heading under the tabs.
        let rows = list("NORTHREACH", "Ash", "Birch").filter { $0.y != 0.55 }
        log.read(rows, at: Date(timeIntervalSince1970: 0), day: "2026-01-01")
        XCTAssertEqual(log.wars[0].war.unplaced, 1)
        _ = teller.notice(for: log.wars[0], end: nil, before: [], now: Date(), quiet: 0)
        log.movePair(log.wars[0].war.lines[0], to: .defence, in: log.wars[0].id)
        XCTAssertEqual(log.wars[0].war.lines, [War.Line(list: .defence, own: "Birch", foe: "Ash", won: nil, fought: false)])
        XCTAssertNil(teller.finish(&log))
    }

    func testTheNameSeenMostOftenInBothListsIsKept() {
        var (log, notes) = (WarLog(), [String]())
        func read(_ rows: [War.Row]) { log.read(rows, at: Date(timeIntervalSince1970: 0), day: "2026-01-01") { if !placing($0) { notes.append($0) } } }
        // The one bad reading is the longer one, and comes first.
        read(list("NORTHREACH", garbled, "Birch"))
        for _ in 0..<3 { read(list("NORTHREACH", wisp, "Birch")) }
        XCTAssertEqual(log.wars[0].war.lines.map(\.own), [wisp])
        XCTAssertEqual(notes, ["war names: 1 changed, 0 brought into agreement"])
        // The other list misreads it once: the readings of the first list outnumber that.
        read(list("SOUTHMARCH", "Birch", garbled))
        XCTAssertEqual(log.wars[0].war.lines.map(\.own), [wisp, wisp])
        XCTAssertEqual(notes.last, "war names: 0 changed, 1 brought into agreement")
    }

    func testACorrectedNameWinsOverEveryCount() {
        var log = WarLog()
        func read(_ rows: [War.Row]) { log.read(rows, at: Date(timeIntervalSince1970: 0), day: "2026-01-01") }
        log.learn(["NORTHREACH": [wisp]])
        read(list("NORTHREACH", wisp, "Birch"))
        log.correct(wisp, to: "Ash")
        // Another reading, seen more often than any, in both lists.
        for _ in 0..<3 { read(list("NORTHREACH", garbled, "Birch")) }
        read(list("SOUTHMARCH", "Birch", garbled))
        XCTAssertEqual(log.wars[0].war.lines.map(\.own), ["Ash", "Ash"])
    }

    func testAWarSavedWithoutCountsKeepsItsNamesAndAgreesWhenReadOn() throws {
        let saved = #"{"wars":[{"id":"00000000-0000-0000-0000-000000000001","day":"2026-12-27","read":0,"war":{"ours":"NORTHREACH","theirs":"SOUTHMARCH","battles":[{"attacker":"Ash o' the Vale","defender":"Birch","list":"attack","fought":false},{"attacker":"Cedar","defender":"Dogwood","list":"attack","fought":false}]}}],"corrections":{},"rosters":{}}"#
        var log = try JSONDecoder().decode(WarLog.self, from: Data(saved.utf8))
        log.read(list("SOUTHMARCH", "Birch", wisp), at: Date(timeIntervalSinceReferenceDate: 60), day: "2026-12-27")
        XCTAssertEqual(log.wars[0].war.lines.map(\.own), [wisp, "Cedar", wisp])
        XCTAssertEqual(try JSONDecoder().decode(WarLog.self, from: JSONEncoder().encode(log)), log)
    }

    /// The correction is of the roster's spelling, which is not what the page is read as.
    func testACorrectedRosterNameIsKeptForLaterReadings() {
        var log = WarLog()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        log.learn(["Southmarsh": ["Birch the Ta11"]])
        log.read(top, at: start, day: "2026-12-27")
        XCTAssertEqual([log.wars[0].war.theirs, log.wars[0].war.lines[0].foe], ["Southmarsh", "Birch the Ta11"])
        log.correct("Southmarsh", to: "Southern March of the Kings")
        log.correct("Birch the Ta11", to: "Birch")
        log.read(top, at: start + 60, day: "2026-12-27")
        XCTAssertEqual(log.wars.count, 1)
        XCTAssertEqual([log.wars[0].war.theirs, log.wars[0].war.lines[0].foe], ["Southern March of the Kings", "Birch"])
    }

    /// The top of the page of a war that is going on, with the countdown and the other kingdom's name as they are read.
    private func going(_ left: String, _ name: String = "SOUTHMARCH") -> [War.Row] {
        top.filter { $0.text != "DEFEAT" }.map { ($0.x, $0.y, $0.light, $0.text == "SOUTHMARCH" ? name : $0.text) } + [(0.80, 0.128, 0.95, left)]
    }

    func testAKingdomReadTwoWaysIsOne() {
        XCTAssertTrue(War.sameKingdom("WE BURN WIN 1 PVP", "We Burn When I PVP"))
        XCTAssertTrue(War.sameKingdom("NORTH HILL I", "North Hill [NH/SM]"))
        XCTAssertFalse(War.sameKingdom("NORTHREACH", "SOUTHMARCH"))
        XCTAssertFalse(War.sameKingdom("We Burn At PVP", "We Bake At PVE"))
    }

    func testTheTimeLeftIsReadBesideTheTitle() {
        XCTAssertEqual(War.timeLeft(going("Ends: 20:48:07")), 74887)
        XCTAssertEqual(War.timeLeft(going("Lnas: 1:02:03")), 3723)
        for text in ["Ends: 23:55:4", "thas: 20:4/:44", "tnas. 20.47h", "Ends: 28:00:00", "Ends: 20:61:00", "21:12 1"] { XCTAssertNil(War.timeLeft(going(text)), text) }
        XCTAssertNil(War.timeLeft(top))
        XCTAssertNil(War.timeLeft(further + [(0.80, 0.128, 0.95, "Ends: 20:48:07")]))
    }

    func testAScreenGoesToTheWarWithTheSameEnd() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        /// How many wars there are after the top of the page and then another screen some time later.
        func wars(_ rows: [War.Row], after: TimeInterval, taken: Bool = true) -> WarLog {
            var log = WarLog()
            log.read(going("Ends: 20:00:00"), at: start, day: "2026-12-27", taken: start)
            log.read(rows, at: start + after, day: "2026-12-27", taken: taken ? start + after : nil)
            return log
        }
        // An hour later the end is the same, to a few minutes: the name does not matter, and the one read first stands.
        for left in ["Ends: 19:00:00", "Ends: 18:57:00", "Ends: 19:04:00"] {
            let log = wars(going(left, "SQUTHNLARCII"), after: 3600)
            XCTAssertEqual(log.wars.map(\.war.theirs), ["SOUTHMARCH"], left)
            XCTAssertEqual(log.wars[0].war.battles.count, 2, left)
        }
        // The game was in the background, so the countdown is behind: the name tells that it is the same war.
        XCTAssertEqual(wars(going("Ends: 19:45:30"), after: 3600).wars.count, 1)
        // Another name and another end is another war, also when it began soon after.
        XCTAssertEqual(wars(going("Ends: 23:59:00", "EASTFOLD"), after: 3600).wars.map(\.war.theirs), ["SOUTHMARCH", "EASTFOLD"])
        // The same kingdom again the next day.
        XCTAssertEqual(wars(going("Ends: 23:59:00"), after: 86400).wars.count, 2)
        // Without a countdown, or without the moment of the screen, the name decides.
        XCTAssertEqual(wars(top, after: 86400).wars.count, 1)
        XCTAssertEqual(wars(going("Ends: 23:59:00"), after: 86400, taken: false).wars.count, 1)
        XCTAssertEqual(wars(going("Ends: 19:00:00", "SQUTHNLARCII"), after: 3600, taken: false).wars.count, 2)
        // The end is kept when a later screen has none, and in the saved file.
        var log = wars(further, after: 60)
        log = try JSONDecoder().decode(WarLog.self, from: JSONEncoder().encode(log))
        XCTAssertEqual(log.wars.map(\.ends), [start + 72000])
    }

    func testANameInTheRostersReplacesAMisreadOneOfTheSameWar() {
        var log = WarLog()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        log.learn(["Southmarch": []])
        for name in ["SQUTHNLARCII", "SOUTHMARCH", "SQUTHNLARCII"] { log.read(going("Ends: 20:00:00", name), at: start, day: "2026-12-27", taken: start) }
        XCTAssertEqual(log.wars.map(\.war.theirs), ["Southmarch"])
    }

    func testTheMomentOfAScreenshot() {
        XCTAssertEqual(WarLog.moment(exif: "2027:01:15 09:00:00", in: TimeZone(secondsFromGMT: 3600)!), Date(timeIntervalSince1970: 1_800_000_000))
        for none in [nil, "", "2027:01:15", "nonsense"] { XCTAssertNil(WarLog.moment(exif: none), none ?? "nil") }
    }

    func testNamesAreSpeltAsAWarTrackerHasThem() throws {
        // The page of a tracker, cut down to what is read from it; a brace inside a name must not end the data.
        let page = """
        <script>const DATA = {"kingdoms": [{"id": 1, "name": "Northreach"}], "members": {"1": [{"id": 1, "name": "A1der"}, {"id": 2, "name": "Cedar"}]},
        "battles": {"1": [{"opponent": "Southmarch", "opponent_name": "Birch the Ta11 }"}, {"opponent": "Eastfold", "opponent_name": "Dogwood!"}]}};
        const st = {};</script>
        """
        let rosters = try XCTUnwrap(WarLog.rosters(inTracker: page))
        XCTAssertEqual(rosters, ["Northreach": ["A1der", "Cedar"], "Southmarch": ["Birch the Ta11 }"], "Eastfold": ["Dogwood!"]])
        XCTAssertNil(WarLog.rosters(inTracker: "<html>nothing</html>"))

        var log = WarLog()
        log.read(top, at: Date(timeIntervalSince1970: 1_800_000_000), day: "2026-12-27")
        log.learn(rosters)
        let war = log.wars[0].war
        XCTAssertEqual([war.ours, war.theirs], ["Northreach", "Southmarch"])
        // Dogwood is not taken from the roster of a kingdom that the war is not against.
        XCTAssertEqual(war.lines.map(\.own), ["Alder", "Cedar"])
        XCTAssertEqual(war.lines.map(\.foe), ["Birch the Ta11 }", "Dogwood"])
        XCTAssertEqual(war.lines.map(\.list), [.attack, .attack])
        // A name the player has corrected is not spelt by the roster again.
        log.correct("Birch the Ta11 }", to: "Birch the Tal1")
        log.learn(rosters)
        XCTAssertEqual(log.wars[0].war.lines.map(\.foe), ["Birch the Tal1", "Dogwood"])
        log.correct("Birch the Tal1", to: "Birch the Ta11 }")
        let when = log.wars[0].when()
        XCTAssertEqual(log.wars[0].csv, """
        war_date,opponent,war_result,side,row_index,member_name,opponent_name,status,our_score,opponent_score
        \(when),"Southmarch",Defeat,Attack,1,"Alder","Birch the Ta11 }",Loss,0,0
        \(when),"Southmarch",Defeat,Attack,2,"Cedar","Dogwood",No Action,0,0

        """)
        log.correct("Dogwood", to: "Dog | wood")
        XCTAssertEqual(log.wars[0].markdown, """
        | war_date | opponent | war_result | side | row_index | member_name | opponent_name | status | our_score | opponent_score |
        | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
        | \(when) | Southmarch | Defeat | Attack | 1 | Alder | Birch the Ta11 } | Loss | 0 | 0 |
        | \(when) | Southmarch | Defeat | Attack | 2 | Cedar | Dog \\| wood | No Action | 0 | 0 |

        """)
    }

    /// A war with one pair in each list, whose own player was read as told.
    private func saved(_ attack: [String: Int], _ defence: [String: Int], rosters: [String: [String]] = [:], corrections: [String: String] = [:]) throws -> WarLog {
        func json(_ value: some Encodable) throws -> String { String(decoding: try JSONEncoder().encode(value), as: UTF8.self) }
        let name = attack.max { $0.value < $1.value }!.key
        let text = """
        {"wars":[{"id":"00000000-0000-0000-0000-000000000001","day":"2026-01-01","read":0,"war":{"ours":"NORTHREACH","theirs":"SOUTHMARCH","battles":[
        {"attacker":\(try json(name)),"defender":"Birch","list":"attack","fought":false,"seen":{"attacker":\(try json(attack)),"defender":{"Birch":3}}},
        {"attacker":"Birch","defender":\(try json(name)),"list":"defence","fought":false,"seen":{"attacker":{"Birch":3},"defender":\(try json(defence))}}]}}],
        "corrections":\(try json(corrections)),"rosters":\(try json(rosters))}
        """
        return try JSONDecoder().decode(WarLog.self, from: Data(text.utf8))
    }

    func testAnUnderscoreInsideANameIsKeptWhenMostReadingsDropIt() throws {
        func name(_ attack: [String: Int], _ defence: [String: Int] = ["elmtree": 1]) throws -> String {
            var log = try saved(attack, defence)
            log.respell()
            XCTAssertEqual(log.respell(), 0)
            let names = Set(log.wars[0].war.lines.map(\.own))
            XCTAssertEqual(names.count, 1)
            return try XCTUnwrap(names.first)
        }
        XCTAssertEqual(try name(["elm_tree": 2, "elmtree": 1], ["elmtree": 2]), "elm_tree")
        XCTAssertEqual(try name(["elmtree": 9], ["elm_tree": 1]), "elm_tree")
        XCTAssertEqual(try name(["elm tree": 5, "elm.tree": 4, "Elmtree": 3, "elm_tree": 1]), "elm_tree")
        // One line under the letters is sometimes read as two, so one is taken when they are seen as often.
        XCTAssertEqual(try name(["elmtree": 4, "elm__tree": 2, "elm_tree": 2]), "elm_tree")
        XCTAssertEqual(try name(["elmtree": 4, "elm__tree": 3, "elm_tree": 2]), "elm__tree")
        // What the reader makes up does not win: signs at the ends, and a "_" among other signs.
        XCTAssertEqual(try name(["Elm-Tree": 3, "Elm-Tree|": 2, "Elm-Tree.": 1], ["Elm-Tree": 1]), "Elm-Tree")
        XCTAssertEqual(try name(["Elm [QX]": 3, "Elm [QX_": 2], ["Elm [QX]": 1]), "Elm [QX]")
        XCTAssertEqual(try name(["elm_tree": 3, "elm.tree": 2, "elm__ tree": 2, "elm_. tree": 2]), "elm_tree")
        // Another player's name is not taken for its "_".
        XCTAssertEqual(try name(["elmtrees": 3, "elm_tree": 1], ["elmtrees": 1]), "elmtrees")
    }

    func testTheRosterAndTheCorrectionGoBeforeAReadUnderscore() throws {
        // The kingdom's name as the player corrected it has other capitals than the roster's.
        let rosters = ["Northreach": ["Elm Tree"]]
        var log = try saved(["elm_tree": 3], ["elmtree": 1], rosters: rosters, corrections: ["northreech": "NORTHREACH"])
        log.respell()
        XCTAssertEqual(Set(log.wars[0].war.lines.map(\.own)), ["Elm Tree"])
        log = try saved(["elm_tree": 3], ["elmtree": 1], rosters: rosters, corrections: ["elmtree": "elmtree"])
        log.respell()
        XCTAssertEqual(Set(log.wars[0].war.lines.map(\.own)), ["elmtree"])
    }

    func testTheRosterIsFoundByTheLettersOfACorrectedKingdomAndByNoOtherName() throws {
        func name(_ kingdom: String) throws -> String {
            // SOUTHMARCH is the spelling the player gave, so it stays as it is.
            var log = try saved(["Elmtree": 3], ["Elmtree": 3], rosters: [kingdom: ["Birch!", "Elm Tree"]], corrections: ["southmerch": "SOUTHMARCH", "southmarch": "SOUTHMARCH"])
            log.respell()
            XCTAssertEqual(log.wars[0].war.theirs, "SOUTHMARCH")
            return log.wars[0].war.lines[0].foe
        }
        for kingdom in ["SOUTHMARCH", "Southmarch", "South March", "~South-March~"] { XCTAssertEqual(try name(kingdom), "Birch!", kingdom) }
        for kingdom in ["Southmarch Guard", "Southmarsh", "Northmarch", "###"] { XCTAssertEqual(try name(kingdom), "Birch", kingdom) }
        XCTAssertNil(War.roster("###", in: ["!!!": ["Birch"]]))
        XCTAssertNil(War.roster(nil, in: ["Southmarch": ["Birch"]]))
    }

    func testRostersOfAnImportedFileSpellTheWarsHere() throws {
        var log = try saved(["Elmtree": 3], ["Elmtree": 3]), other = WarLog()
        other.learn(["Southmarch": ["Birch!"], "Northreach": ["Elm Tree"]])
        log.merge(other)
        XCTAssertEqual(log.wars[0].war.lines.map(\.foe), ["Birch!", "Birch!"])
        XCTAssertEqual(log.wars[0].war.lines.map(\.own), ["Elm Tree", "Elm Tree"])
    }

    func testSignsInNamesComeThroughTheTablesAndTheFile() throws {
        for name in ["elm_tree", "__elm__", "*elm* **tree**", "~~elm~~ ~tree", "`elm` #1 > [a](b) <c>", "Élm-Ørn 'x' (Дуб)."] {
            var log = try saved(["Elmtree": 1], ["Elmtree": 1])
            log.correct("Elmtree", to: name)
            log.correct("Birch", to: "Birch|" + name)
            let entry = log.wars[0]
            XCTAssertTrue(entry.csv.contains("Attack,1,\"\(name)\",\"Birch|\(name)\","), entry.csv)
            XCTAssertTrue(entry.markdown.contains("| Attack | 1 | \(name) | Birch\\|\(name) |"), entry.markdown)
            XCTAssertEqual(try JSONDecoder().decode(WarLog.self, from: JSONEncoder().encode(log)), log)
        }
    }

    func testAMisreadLetterIsStillTheSameName() {
        XCTAssertTrue(War.same("Realmshifter", "Realmshitter"))
        XCTAssertTrue(War.same("Thornnik [QX]", "Thornnik [QX)"))
        XCTAssertFalse(War.same("Alder", "Elder"))
    }

    /// The owner's own screens of two wars (local/war/*.txt, from tools/ocr.swift --light), which are not in
    /// the repository. The attacks won on each side are the two counts at the top of the page.
    func testOwnScreenshots() throws {
        let finished = try own("light.txt")
        XCTAssertEqual(finished.outcome, "DEFEAT")
        XCTAssertEqual(finished.lines.filter { $0.list == .attack && $0.won == true }.count, 1)
        XCTAssertEqual(finished.lines.filter { $0.list == .defence && $0.won == false }.count, 9)
    }

    func testOwnRecording() throws {
        let going = try own("fought.txt")
        XCTAssertNil(going.outcome)
        XCTAssertEqual(going.lines.filter { $0.list == .attack && $0.won == true }.count, 6)
        XCTAssertEqual(going.lines.filter { $0.list == .defence && $0.won == false }.count, 2)
    }

    /// A second recording of the same war, scrolled fast: 13 pairs in each list, 6 attacks won and 3 defences lost.
    /// In one frame the "VS" is misread and stands above a name; that name was then taken for a line under a name,
    /// and its pair was left out of the Attack list.
    func testOwnSecondRecording() throws {
        let war = try own("missed.txt")
        XCTAssertEqual([War.List.attack, .defence].map { list in war.lines.filter { $0.list == list }.count }, [13, 13])
        XCTAssertEqual(war.lines.count, 26)
        XCTAssertFalse(war.lines.contains { $0.own.hasPrefix("Level") || $0.foe.hasPrefix("Level") })
        XCTAssertEqual(war.lines.filter { $0.list == .attack && $0.won == true }.count, 6)
        XCTAssertEqual(war.lines.filter { $0.list == .defence && $0.won == false }.count, 3)
    }

    func testCorrectingAKingdomKeepsItsPairsInTheirList() {
        var log = WarLog()
        log.read(top, at: Date(timeIntervalSince1970: 1_800_000_000), day: "2026-12-27")
        log.correct("NORTHREACH", to: "Winterhold")
        XCTAssertEqual(log.wars[0].war.ours, "Winterhold")
        XCTAssertEqual(log.wars[0].war.lines.map(\.list), [.attack, .attack])
        // Corrected once more, the first reading leads to the latest spelling.
        log.correct("Winterhold", to: "Winterhall")
        XCTAssertEqual(log.spelt("NORTHREACH"), "Winterhall")
        XCTAssertEqual(log.wars[0].war.lines.map(\.list), [.attack, .attack])
    }

    /// Every place that writes a kingdom's name or a heading, after both lists have been read.
    func testThePairsKeepTheirListWhenNamesChange() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func renamed(_ rows: [War.Row], _ old: String, _ new: String) -> [War.Row] {
            rows.map { ($0.x, $0.y, $0.light, $0.text == old ? new : $0.text) }
        }
        /// The top of the page with a misread first letter in a kingdom's name above the list, the heading read right.
        func misread(_ name: String) -> [War.Row] {
            top.map { ($0.x, $0.y, $0.light, $0.y < 0.3 && $0.text == name ? "M" + name.dropFirst() : $0.text) }
        }
        // Other players than in the Attack list, or the one list would lend its pairs to the other.
        let players = ["Alder": "Hazel", "Birch the Tall": "Ivy", "Cedar": "Juniper", "Dogwood": "Larch"]
        let others = defence.map { ($0.x, $0.y, $0.light, players[$0.text] ?? $0.text) } as [War.Row]
        let both: [War.List?] = [.attack, .attack, .defence, .defence]
        var read = WarLog()
        read.log(top, others, at: start)
        XCTAssertEqual(read.wars[0].war.lines.map(\.list), both)
        let changes: [(String, (inout WarLog) -> Void)] = [
            ("own header misread", { $0.read(misread("NORTHREACH"), at: start + 60, day: "2026-12-27") }),
            ("other header misread", { $0.read(misread("SOUTHMARCH"), at: start + 60, day: "2026-12-27") }),
            ("own kingdom corrected", { $0.correct("NORTHREACH", to: "Winterhold") }),
            ("other kingdom corrected", { $0.correct("SOUTHMARCH", to: "Winterhold") }),
            ("spelt by rosters", { $0.learn(["Morthreach": [], "Southmarch": []]) }),
            ("readings merged", { $0.log(renamed(self.top, "NORTHREACH", "MORTHREACH"), renamed(others, "- SOUTHMARCH", "- MOUTHMARCH"), at: start + 60) }),
            ("logs merged", { log in var other = WarLog(); other.merge(log); log = other }),
        ]
        for (name, change) in changes {
            var log = read
            change(&log)
            XCTAssertEqual(log.wars.count, 1, name)
            XCTAssertEqual(log.wars[0].war.lines.map(\.list), both, name)
            // Saved and opened again, and then with another misread header.
            log = try JSONDecoder().decode(WarLog.self, from: JSONEncoder().encode(log))
            log.read(misread("NORTHREACH"), at: start + 120, day: "2026-12-27")
            XCTAssertEqual(log.wars[0].war.lines.map(\.list), both, name)
        }
        // A heading that no name matches yet gets its list when the name is read right, and then keeps it.
        var late = WarLog()
        late.log(misread("NORTHREACH"), top, misread("NORTHREACH"), at: start)
        XCTAssertEqual(late.wars[0].war.lines.map(\.list), [.attack, .attack])
    }

    /// The form of wars.json before the list of a pair was stored.
    func testASavedWarWithOnlyHeadingsKeepsItsLists() throws {
        let saved = #"{"wars":[{"id":"00000000-0000-0000-0000-000000000001","day":"2026-12-27","read":0,"war":{"ours":"NORTHREACH","theirs":"SOUTHMARCH","details":[],"battles":[{"attacker":"Alder","defender":"Birch","title":"NORTHREACH","fought":true},{"attacker":"Elm","defender":"Fir","title":"SOUTHMARCH","fought":false}]}}],"corrections":{},"rosters":{}}"#
        var log = try JSONDecoder().decode(WarLog.self, from: Data(saved.utf8))
        XCTAssertEqual(log.wars[0].war.lines.map(\.list), [.attack, .defence])
        log.correct("NORTHREACH", to: "Winterhold")
        log.correct("SOUTHMARCH", to: "Summerhold")
        XCTAssertEqual(log.wars[0].war.lines.map(\.list), [.attack, .defence])
    }

    func testAScreenWithoutNamesIsFiledWithTheNamedScreenItFollows() {
        let other = top.map { ($0.x, $0.y, $0.light, $0.text == "SOUTHMARCH" ? "EASTFOLD" : $0.text) } as [War.Row]
        // Another list than war A's, so that the pairs tell which war they ended up in.
        for screens in [[top, further, other], [further, top, other]] {
            var log = WarLog()
            for screen in War.filingOrder(screens.map { ($0, nil) }) { log.read(screen.rows, at: Date(timeIntervalSince1970: 1_800_000_000), day: "2026-12-27") }
            XCTAssertEqual(log.wars.map(\.war.theirs), ["SOUTHMARCH", "EASTFOLD"])
            XCTAssertEqual(log.wars.map(\.war.battles.count), [3, 2])
        }
        XCTAssertEqual(War.filingOrder([(further, nil), (defence, nil)]).map(\.rows.count), [further.count, defence.count])
    }

    func testALineUnderANameIsNotTakenForAName() {
        var war = War()
        war.read(top)
        let pairs = war.battles.count
        // The names of a pair were too dim to read, so their class lines stand first.
        war.read([(0.25, 0.30, 0.9, "Level 250 Deity Ursa."), (0.75, 0.30, 0.9, "Level 250 Beowulf Hydrus"), (0.25, 0.32, 0.9, "Ascension Level 5"), (0.75, 0.32, 0.9, "Ascension Level 6")])
        XCTAssertEqual(war.battles.count, pairs)
        XCTAssertTrue(War.same("DOLM VARNÍK IQX/ZWI", "Dolm Varnik [QX/ZW]", cut: false))
    }

    /// The first pair of each list is the two monarchs, with their titles around the "VS". The picture above a
    /// name is read as text in some looks, on either side and before the heading in the order of reading.
    func testTheTextOfAPictureIsNotTakenForAName() throws {
        let expected = [
            War.Line(list: .attack, own: "Alder", foe: "Birch the Tall", won: false, fought: true),
            War.Line(list: .attack, own: "Cedar", foe: "Dogwood", won: nil, fought: false),
            War.Line(list: .defence, own: "Alder", foe: "Birch the Tall", won: false, fought: true),
            War.Line(list: .defence, own: "Cedar", foe: "Dogwood", won: true, fought: true),
        ]
        for x in [0.20, 0.84] {
            // Heights within the picture: right above the name, and higher up.
            for above in [0.012, 0.018, 0.028, 0.045] {
                for text in ["• -2E00", "packete"] {
                    let attack = [(x, 0.714 - above, 0.6, text)] + top, other = [(x, 0.413 - above, 0.6, text)] + defence
                    var war = War()
                    for rows in [top, defence, other, attack, defence, top] {
                        XCTAssertEqual(war.read(rows), 2, "\(text) \(above) over \(x)")
                    }
                    XCTAssertEqual(war.lines, expected, "\(text) \(above) over \(x)")
                    var first = War()
                    first.read(attack)
                    first.read(other)
                    XCTAssertEqual(first.lines, expected, "\(text) \(above) over \(x), read first")
                }
            }
        }
    }

    func testAMisreadVersusIsNotTakenForAName() {
        // The "VS" of the second pair, read as another text a little above the names; and the price of a new war under the list.
        let misread = further.map { ($0.x, $0.y, $0.light, $0.text == "VS" ? "VSI" : $0.text) } as [War.Row]
        var war = War()
        war.read(misread + [(0.36, 0.755, 0.80, "Costs:"), (0.58, 0.755, 0.94, "36 000 gold")])
        XCTAssertEqual(war.battles.map(\.attacker), ["Cedar", "Elm"])
        XCTAssertEqual(war.battles.map(\.defender), ["Dogwood", "Fir"])
    }

    /// The two players of a pair stand a little apart in height, in either direction, and their lines are close.
    func testEachLineIsMatchedOnceAndInOrder() {
        for (left, right) in [(0.300, 0.307), (0.307, 0.300)] {
            var war = War()
            let level: [War.Row] = [(0.25, 0.30, 0.9, "Alder"), (0.75, 0.30, 0.9, "Birch"), (0.25, 0.31, 0.7, "Deity Ursa"), (0.75, 0.31, 0.7, "Beowulf Hydrus")]
            let apart: [War.Row] = [(0.25, left, 0.9, "Alder"), (0.25, left + 0.010, 0.7, "Deity Ursa"), (0.75, right, 0.9, "Birch"), (0.75, right + 0.010, 0.7, "Beowulf Hydrus")]
            for rows in [apart, level] {
                war.read(rows)
                XCTAssertEqual(war.battles.map { [$0.attacker, $0.defender] }, [["Alder", "Birch"]], "\(left) \(right)")
            }
        }
        // The text of a picture close above a name, within reach of the other player's name: the nearer one is the name.
        var war = War()
        war.read([(0.25, 0.300, 0.9, "Alder"), (0.25, 0.316, 0.7, "Deity Ursa"), (0.75, 0.293, 0.6, "packete"), (0.75, 0.302, 0.9, "Birch"), (0.75, 0.318, 0.7, "Beowulf Hydrus")])
        XCTAssertEqual(war.battles.map { [$0.attacker, $0.defender] }, [["Alder", "Birch"]])
    }

    /// Every kind of frame that has misled the reading, in every order with a good one, in both lists. A frame may
    /// lack a pair; no frame may add a pair that is not there, or take one away. A name may look like a class line, a
    /// level or an ascension level, on one side or both, and a class may be one the reading has no other way to know.
    func testNoFrameChangesTheWarForGood() {
        let looks = [["Cedar", "Dogwood"], ["Hercules", "Dogwood"], ["Cedar", "Ara"], ["Ara", "Hercules"], ["Storm Corvus", "Dogwood"], ["Cedar", "Ursa of Ursa"],
                     ["Level Headed", "Dogwood"], ["Level Headed", "Level Best"], ["Level 99", "Dogwood"], ["Ascension Day", "Dogwood"], ["Cedar", "Ascension"], ["Ascension Day", "Level 99"], ["Level 99 Mage", "Dogwood"]]
        let classes = [["Deity Ursa", "Beowulf Hydrus"], ["Hera Ara", "Deity Ursa"], ["Warden", "Grand Summoner Auriga"]]
        var screens: [([[String]], [[String]])] = []
        // The second pair's classes: known by their constellations, or one or both unknown until the Attack list is read.
        for second in [classes[1], ["Beastmaster", "Grand Paladin"]] {
            for look in looks { screens.append(([["Alder", "Birch"], look, ["Elm", "Fir"]], [classes[0], second, classes[2]])) }
        }
        // One class known is enough to tell the row, so two looks stand for those.
        for second in [["Beastmaster", "Deity Ursa"], ["Hera Ara", "Grand Paladin"]] {
            for look in [["Level 99", "Dogwood"], ["Cedar", "Ara"]] { screens.append(([["Alder", "Birch"], look, ["Elm", "Fir"]], [classes[0], second, classes[2]])) }
        }
        // No class of the screen is known.
        for look in looks { screens.append(([["Alder", "Birch"], look, ["Elm", "Fir"]], [["Paladin", "Druid"], ["Beastmaster", "Grand Paladin"], ["Warden", "Bard"]])) }
        // Each screen's cells are its own, so they run side by side.
        let all = screens
        DispatchQueue.concurrentPerform(iterations: all.count) { matrix(all[$0].0, all[$0].1) }
    }

    /// The line that says how a screen's pairs got their list.
    private func placing(_ note: String) -> Bool { note.contains("pairs placed") || note.contains("without a list") }

    /// The chosen tab places the pairs; screens that follow without the tabs keep it, a later one does not.
    func testTheChosenTabPlacesThePairsOfItsScreensAndTheOnesThatFollow() {
        let (width, height) = (400, 800)
        func tabbed(_ chosen: War.List, _ pair: (String, String)) -> [War.Row] {
            let rows: [War.Row] = [(0.28, 0.30, 0.9, "Attack"), (0.72, 0.30, 0.9, "Defense")] + card(pair, 0.45)
            var grey = [UInt8](repeating: 0, count: width * height)
            for y in 230..<250 {
                for x in 0..<width { grey[y * width + x] = (x < width / 2) == (chosen == .attack) ? 79 : 35 }
            }
            return rows + War.marks(rows, in: grey, width: width, height: height)
        }
        func card(_ pair: (String, String), _ y: Double) -> [War.Row] {
            [(0.25, y, 0.9, pair.0), (0.75, y, 0.9, pair.1), (0.25, y + 0.015, 0.7, "Level 250 Deity Ara"), (0.75, y + 0.015, 0.7, "Level 250 Deity Ara")]
        }
        func bare(_ pair: (String, String)) -> [War.Row] { [(0.5, 0.45, 0.9, "VS")] + card(pair, 0.45) }
        var (log, teller, notes) = (WarLog(), WarTeller(), [String]())
        func read(_ rows: [War.Row], _ seconds: TimeInterval) {
            let before = log.wars
            log.read(rows, seen: Date(timeIntervalSince1970: seconds)) { notes.append($0) }
            _ = teller.notice(for: log.wars.last!, end: nil, before: before, now: Date(), quiet: 0)
        }
        read([(0.5, 0.10, 0.9, "KINGDOM WAR"), (0.9, 0.10, 0.9, "Ends: 20:00:00")] + tabbed(.attack, ("Alder", "Birch")), 0)
        read(bare(("Cedar", "Dahlia")), 5)
        read(tabbed(.defence, ("Elm", "Fir")), 10)
        read(bare(("Gorse", "Hazel")), 29)
        XCTAssertEqual(log.wars[0].war.lines.map(\.list), [.attack, .attack, .defence, .defence])
        XCTAssertEqual(notes.filter(placing), ["war: 1 pairs placed by the tab", "war: 1 pairs placed by the tab seen on the screen before",
                                              "war: 1 pairs placed by the tab", "war: 1 pairs placed by the tab seen on the screen before"])
        XCTAssertNil(teller.finish(&log))
        read(bare(("Iris", "Juniper")), 100)
        XCTAssertEqual(log.wars[0].war.unplaced, 1)
        XCTAssertEqual(teller.finish(&log), .unplaced(1, nil))
        XCTAssertNil(teller.finish(&log))
    }

    /// The tab carried from the screen before is no line of the page: what stands above a list is left out with it as without.
    func testTheCarriedTabLetsInNothingFromAboveTheList() {
        func row(_ y: Double, _ names: [String]) -> [War.Row] {
            [(0.27, y, 0.9, names[0]), (0.79, y, 0.9, names[1])]
                + [(0.013, "Level 250 Deity Ara"), (0.026, "Ascension Level 77")].flatMap { down, text in [0.27, 0.79].map { (x: $0, y: y + down, light: 0.7, text: text) } }
        }
        // Half of the names is under the status bar.
        let cut = row(0.073, ["lderwoou", "(ITI IJILIILI"]), whole = row(0.169, ["Elm", "Fir"]) + row(0.269, ["Gorse", "Hazel"])
        for tab in [nil, War.List.attack, .defence] {
            let pairs = War().pairs(on: cut + whole + (tab.map { [War.carried($0)] } ?? []))
            XCTAssertEqual(pairs.map(\.attacker), ["Elm", "Gorse"], "\(String(describing: tab))")
            XCTAssertEqual(pairs.map(\.list), [tab, tab])
        }
        XCTAssertFalse(War.showsTabs(whole + [War.carried(.attack)]))
    }

    /// A line alone in the Defense list, by where it stands: the frames that saved a pair of two classes.
    func testAClassLeftAloneOnACardIsNoName() {
        let head: [War.Row] = [(0.28, 0.150, 0.9, "Attack"), (0.72, 0.150, 0.9, "Defense")]
        func card(_ anchor: String, _ down: Double, _ left: String, _ right: String) -> [War.Row] {
            head + [(0.25, 0.300, 0.9, "Elm"), (0.75, 0.300, 0.9, "Fir"), (0.25, 0.315, 0.7, "Bard"), (0.75, 0.315, 0.7, "Warden"),
                    (0.46, 0.500, 0.7, anchor), (0.25, 0.500 + down, 0.9, left), (0.75, 0.500 + down, 0.9, right)]
        }
        // The class stands 0.029 under an unfought card's "VS" and 0.015 under a "REPLAY", the name 0.013 and level with it.
        for (anchor, down, named) in [("VS", 0.013, true), ("VS", 0.029, false), ("REPLAY", 0, true), ("REPLAY", 0.015, false), ("VSI", 0.013, false)] {
            var (war, log, notes) = (War(), WarLog(), [String]())
            war.read(card(anchor, down, "Paladin", "Druid"))
            XCTAssertEqual(war.battles.map(\.attacker), named ? ["Elm", "Paladin"] : ["Elm"], "\(anchor) \(down)")
            log.read(card(anchor, down, "Paladin", "Druid"), at: Date(timeIntervalSince1970: 0), day: "2026-01-01") { if !placing($0) { notes.append($0) } }
            XCTAssertEqual(notes, named ? [] : ["war: 1 pairs not taken, no line of theirs could be told as the names"], "\(anchor) \(down)")
        }
    }

    /// The titles between the monarchs push their card's "REPLAY" down to the class: it tells nothing there.
    func testAClassLevelWithTheMonarchsReplayIsNoName() {
        var war = War()
        war.read([(0.28, 0.275, 0.9, "Attack"), (0.72, 0.275, 0.9, "Defense"),
                  (0.65, 0.363, 0.9, "KING"), (0.66, 0.382, 0.7, "VS"), (0.65, 0.401, 0.9, "QUEEN"), (0.66, 0.429, 0.9, "REPLAY"),
                  (0.32, 0.429, 0.7, "Paladin"), (0.84, 0.429, 0.7, "Druid"),
                  (0.21, 0.510, 0.9, "Elm"), (0.75, 0.510, 0.9, "Fir"), (0.21, 0.525, 0.7, "Bard"), (0.75, 0.525, 0.7, "Warden")])
        XCTAssertEqual(war.battles.map(\.attacker), ["Elm"])
    }

    /// A screen with the page drawn `k` times as large, around its middle, as another shape of screen draws it:
    /// every distance changes by that, and so does the height of the text of "VS" and "REPLAY".
    private func drawn(_ rows: [War.Row], _ k: Double) -> [War.Row] {
        let moved: [War.Row] = rows.map { ($0.x, 0.5 + ($0.y - 0.5) * k, $0.light, $0.text) }
        return moved + moved.filter { War.isAnchor($0.text) }.map { War.textHeight(($0.text == "VS" ? 0.013 : 0.0095) * k, of: $0) }
    }

    func testReadsThePageDrawnSmallerAndLarger() {
        var usual = War()
        for screen in [top, further, defence] { usual.read(screen) }
        // A name under a class that is not known, and a class left alone where the names were not read.
        let cards: [War.Row] = [(0.28, 0.150, 0.9, "Attack"), (0.72, 0.150, 0.9, "Defense"),
                                (0.25, 0.300, 0.9, "Elm"), (0.75, 0.300, 0.9, "Fir"), (0.25, 0.317, 0.7, "Bard"), (0.75, 0.317, 0.7, "Warden"),
                                (0.46, 0.500, 0.7, "VS"), (0.25, 0.529, 0.9, "Paladin"), (0.75, 0.529, 0.9, "Druid"),
                                (0.46, 0.600, 0.7, "VS"), (0.25, 0.613, 0.9, "Gorse"), (0.75, 0.613, 0.9, "Holly"),
                                (0.25, 0.630, 0.7, "Ranger"), (0.75, 0.630, 0.7, "Cleric")]
        for k in [0.6, 0.75, 1, 1.15] {
            var war = War()
            for screen in [top, further, defence] { war.read(drawn(screen, k)) }
            XCTAssertEqual(war.lines, usual.lines, "\(k)")
            var other = War()
            other.read(drawn(cards, k))
            XCTAssertEqual(other.battles.map(\.attacker), ["Elm", "Gorse"], "\(k)")
        }
    }

    private func matrix(_ names: [[String]], _ classes: [[String]]) {
        /// Changes the lines of one pair: 0 the names, 1 the classes and 2 the ascension levels, left and right.
        typealias Lines = [[War.Row?]]
        func scrap(_ x: Double, _ lines: Lines, _ text: String) -> War.Row { (x, (lines[0][0]?.y ?? 0) - 0.015, 0.6, text) }
        func shifted(_ by: Double, step: Double? = nil) -> (Lines) -> [War.Row?] {
            { lines in lines.enumerated().flatMap { at, line -> [War.Row?] in
                let top = lines[0][0]!.y, y = step.map { top + $0 * Double(at) } ?? line[0]?.y ?? top
                return line.enumerated().map { side, row in row.map { ($0.x, y + (side == 1 ? by : 0), $0.light, $0.text) } }
            } }
        }
        // What the frame does, and whether the names of the pair are still in it.
        let kinds: [(String, Bool, (Lines) -> [War.Row?])] = [
            ("whole", true, { $0.flatMap { $0 } }),
            ("left name missing", false, { [$0[0][1]] + $0[1] + $0[2] }),
            ("right name missing", false, { [$0[0][0]] + $0[1] + $0[2] }),
            ("both names missing", false, { $0[1] + $0[2] }),
            ("class line missing", true, { $0[0] + $0[2] }),
            ("ascension line missing", true, { $0[0] + $0[1] }),
            ("scrap on the left", true, { $0.flatMap { $0 } + [scrap(0.25, $0, "packete")] }),
            ("scrap on the right", true, { $0.flatMap { $0 } + [scrap(0.75, $0, "• -2E00")] }),
            ("scraps on both sides", true, { $0.flatMap { $0 } + [scrap(0.25, $0, "packete"), scrap(0.75, $0, "• -2E00")] }),
            ("right side lower", true, shifted(0.006)), ("right side higher", true, shifted(-0.006)),
            ("right side lower, lines close", true, shifted(0.007, step: 0.010)), ("right side higher, lines close", true, shifted(-0.007, step: 0.010)),
            ("versus misread", true, { $0.flatMap { $0 } + [(0.46, $0[0][0]!.y - 0.012, 0.6, "VSI")] }),
        ]
        func frame(_ list: War.List, hit: Set<Int>, _ change: (Lines) -> [War.Row?]) -> [War.Row] {
            [(0.28, 0.150, 0.9, "Attack"), (0.72, 0.150, 0.9, "Defense"), (0.22, 0.205, 0.9, "NORTHREACH")] + names.indices.flatMap { at -> [War.Row] in
                let y = 0.30 + 0.10 * Double(at)
                func line(_ down: Double, _ texts: [String]) -> [War.Row?] { [(0.25, y + down, 0.9, texts[0]), (0.75, y + down, 0.9, texts[1])] }
                let attack = list == .attack
                let lines: Lines = [line(0, names[at]), line(0.015, classes[at].map { attack ? "Level 250 " + $0 : $0 }),
                                    attack ? line(0.028, ["Ascension Level 5\(at)", "Ascension Level 6\(at)"]) : [nil, nil]]
                // The "VS" of the card, which tells where its lines stand.
                return [(0.5, y - 0.013, 0.6, "VS")] + (hit.contains(at) ? change(lines) : lines.flatMap { $0 }).compactMap { $0 }
            }
        }
        var cells = 0
        for list in [War.List.attack, .defence] {
            for (kind, named, change) in kinds where list == .attack || !kind.hasPrefix("ascension") {
                for hit in [[1], [0, 1, 2]] as [Set<Int>] {
                    // Scraps on both sides make a row above the names. Where a name looks like a class or a level, the line above it is taken.
                    let looksLikeAClass = names[1].contains { $0.hasPrefix("Ascension") || $0.hasPrefix("Level 99") || ["Hercules", "Ara", "Storm Corvus", "Ursa of Ursa"].contains($0) }
                    if list == .defence, classes[1] == ["Beastmaster", "Grand Paladin"], kind == "scraps on both sides", looksLikeAClass { continue }
                    let bad = frame(list, hit: hit, change), good = frame(list, hit: []) { $0.flatMap { $0 } }
                    for (order, frames) in [("bad, good", [bad, good]), ("good, bad", [good, bad]), ("bad, bad", [bad, bad]), ("bad, bad, good", [bad, bad, good])] {
                        var war = War()
                        for rows in frames { war.read(rows) }
                        // What one frame cannot tell: with the class line gone, a name that looks like a line under a name is
                        // alone in the Defense list, and in the Attack list a name with a level's number is where that line would be.
                        let untold = names[1].contains { name in
                            list == .attack ? name.hasPrefix("Level 99") : name.hasPrefix("Ascension") || ["Hercules", "Ara", "Storm Corvus", "Ursa of Ursa", "Level 99", "Level 99 Mage"].contains(name)
                        }
                        let expected = names.enumerated().filter { at, _ in
                            order != "bad, bad" || !hit.contains(at) || named && !(at == 1 && untold && kind == "class line missing")
                        }.map(\.element).sorted { $0[0] < $1[0] }
                        XCTAssertEqual(war.battles.map { [$0.attacker, $0.defender] }.sorted { $0[0] < $1[0] }, expected, "\(names[1]), \(classes[1]), \(list), \(kind), pairs \(hit.sorted()), \(order)")
                        cells += 1
                    }
                }
            }
        }
        XCTAssertGreaterThan(cells, 0)
    }

    func testNoiseFromAFigureAboveANameDropsNoPlayer() {
        var war = War()
        war.read(further)
        // A misread "VS" above the left name, and a scrap of the figure above the right one.
        war.read(further + [(0.45, 0.335, 0.6, "VSI"), (0.75, 0.425, 0.5, "L")])
        XCTAssertEqual(war.battles.map(\.attacker), ["Cedar", "Elm"])
        XCTAssertEqual(war.battles.map(\.defender), ["Dogwood", "Fir"])
    }

    func testMisreadButtonsOfTheListsAreNoPair() {
        let misread = defence.map { ($0.x, $0.y, $0.light, ["Attack": "AttacK", "Defense": "Detense"][$0.text] ?? $0.text) } as [War.Row]
        for frames in [[misread, defence], [defence, misread], [misread, misread]] {
            var war = War()
            for rows in frames { war.read(rows) }
            XCTAssertEqual(war.battles.map { [$0.attacker, $0.defender] }, [["Birch the Tall", "Alder"], ["Dogwood", "Cedar"]])
        }
    }

    func testANameReadInTwoPiecesIsOneName() {
        var war = War()
        let pieces = top.flatMap { row in row.text == "Birch the Tall" ? [(0.76, 0.714, 0.85, "the Tall"), (0.66, 0.715, 0.85, "Birch")] : [row] } as [War.Row]
        war.read(pieces)
        XCTAssertEqual(war.battles.map(\.defender), ["Birchthe Tall", "Dogwood"])
        war.read(top)
        XCTAssertEqual(war.battles.map(\.defender), ["Birch the Tall", "Dogwood"])
    }

    /// The form of wars.json with a player's name among the lines read under names, which kept the pair out.
    func testAPairLostInASavedWarIsReadAgain() throws {
        let saved = #"{"wars":[{"id":"00000000-0000-0000-0000-000000000001","day":"2026-12-27","read":0,"war":{"ours":"NORTHREACH","theirs":"SOUTHMARCH","details":["birchthetall","deityursa"],"battles":[{"attacker":"Alder","defender":"• -2E00","title":"NORTHREACH","list":"attack","fought":false}]}}],"corrections":{},"rosters":{}}"#
        var log = try JSONDecoder().decode(WarLog.self, from: Data(saved.utf8))
        log.log(top, defence, at: Date(timeIntervalSinceReferenceDate: 60))
        XCTAssertEqual(log.wars.count, 1)
        XCTAssertEqual(log.wars[0].war.lines.map(\.foe), ["Birch the Tall", "Dogwood", "Birch the Tall", "Dogwood"])
    }

    /// The owner's screenshots spelt by the page of the kingdom's own tracker (local/war/tracker.html):
    /// every player of the kingdom, and those of the other kingdom that the tracker knows, come out as it has them.
    func testOwnScreenshotsByTheTracker() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let page = try? String(contentsOf: root.appendingPathComponent("local/war/tracker.html"), encoding: .utf8)
        try XCTSkipIf(page == nil, "no tracker page")
        let rosters = try XCTUnwrap(WarLog.rosters(inTracker: page ?? ""))
        var war = try own("light.txt")
        war.spell(by: rosters)
        let own = Set(rosters[war.ours ?? ""] ?? []), foe = Set(rosters[war.theirs ?? ""] ?? [])
        let lines = war.lines
        print("tracker:", war.ours ?? "-", war.theirs ?? "-", "own", lines.filter { own.contains($0.own) }.count, "foe", lines.filter { foe.contains($0.foe) }.count, "of", lines.count)
        XCTAssertEqual(lines.filter { own.contains($0.own) }.count, lines.count)
        // Six of the other kingdom's players in these screenshots are not in the tracker's wars against it.
        XCTAssertGreaterThanOrEqual(lines.filter { foe.contains($0.foe) }.count, lines.count - 6)
    }

    private func own(_ name: String) throws -> War {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("local/war/" + name)
        let text = try? String(contentsOf: file, encoding: .utf8)
        try XCTSkipIf(text == nil, "no screenshots: run tools/ocr.swift --light")
        var war = War(), rows: [War.Row] = []
        for line in ((text ?? "") + "\n== end").split(separator: "\n") {
            if line.hasPrefix("== ") {
                war.read(rows)
                rows = []
                continue
            }
            let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard parts.count == 4, let y = Double(parts[0]), let x = Double(parts[1]), let light = Double(parts[2]) else { continue }
            rows.append((x, y, light, parts[3].trimmingCharacters(in: .whitespaces)))
        }
        let lines = war.lines
        print("war:", war.ours ?? "-", war.theirs ?? "-", war.outcome ?? "-", "pairs", lines.count)
        for list in [War.List.attack, .defence] {
            let mine = lines.filter { $0.list == list }
            print(list.rawValue, "pairs", mine.count, "won", mine.filter { $0.won == true }.count, "lost", mine.filter { $0.won == false }.count,
                  "no action", mine.filter { $0.won == nil }.count)
        }
        if ProcessInfo.processInfo.environment["WAR_LINES"] != nil { for (line, battle) in zip(lines, war.battles) { print(" ", line.list?.rawValue ?? "?", line.own, "|", line.foe, "|", line.won.map { $0 ? "won" : "lost" } ?? "-", "| title:", battle.title ?? "-") } }
        XCTAssertTrue(lines.allSatisfy { $0.list != nil })
        return war
    }
}

/// A war of invented players: each letter is a pair of the list, won, lost, idle or fought with no winner read.
private func scored(attack: String, defence: String, outcome: String? = nil) throws -> War {
    func battles(_ list: String, _ pairs: String) -> [String] {
        pairs.enumerated().map { at, pair in
            // The winner is told by the side on the page: in the Defense list the own player is the defender.
            let ours = list == "attack" ? "attacker" : "defender", theirs = list == "attack" ? "defender" : "attacker"
            let winner = pair == "w" ? ",\"winner\":\"\(ours)\"" : pair == "l" ? ",\"winner\":\"\(theirs)\"" : ""
            return "{\"attacker\":\"\(list)A\(at)\",\"defender\":\"\(list)D\(at)\",\"list\":\"\(list)\",\"fought\":\(pair != "i")\(winner)}"
        }
    }
    let word = outcome.map { "\"outcome\":\"\($0)\"," } ?? ""
    let all = (battles("attack", attack) + battles("defence", defence)).joined(separator: ",")
    return try JSONDecoder().decode(War.self, from: Data("{\(word)\"battles\":[\(all)]}".utf8))
}

final class WarScoreTests: XCTestCase {
    func testEachTableIsHandedOverByItsOwnSwitch() throws {
        var entry = WarLog.Entry(day: "2026-12-27", read: Date(timeIntervalSince1970: 1_800_000_000))
        entry.war = try scored(attack: "w", defence: "l")
        XCTAssertEqual(entry.handed(.csv, asFile: true), .file(ending: ".csv", content: entry.csv))
        XCTAssertEqual(entry.handed(.csv, asFile: false), .text(entry.csv))
        XCTAssertEqual(entry.handed(.markdown, asFile: true), .file(ending: ".md", content: entry.markdown))
        XCTAssertEqual(entry.handed(.markdown, asFile: false), .text(entry.markdown))
        XCTAssertFalse(WarLog.Entry.Table.csv.asFileByDefault)
        XCTAssertFalse(WarLog.Entry.Table.markdown.asFileByDefault)
        // Two places in the settings, so that one switch cannot turn the other.
        XCTAssertNotEqual(WarLog.Entry.Table.csv.key, WarLog.Entry.Table.markdown.key)
    }

    func testAMisreadBracketOfATagIsMended() {
        func mended(_ name: String, beside other: String, keeping kept: Set<String> = []) -> String {
            var war = War(of: [War.Battle(attacker: name, defender: other)])
            war.mendTags(keeping: kept)
            XCTAssertEqual(war.battles[0].defender, other)
            return war.battles[0].attacker
        }
        for read in ["INR] Cedar", "NR] Cedar", "(NR] Cedar", "[NR) Cedar", "[NR Cedar", "[NR] Cedar"] {
            XCTAssertEqual(mended(read, beside: "[NR] Dogwood"), "[NR] Cedar", read)
        }
        for read in ["Cedar ICZ]", "Cedar [CZ", "Cedar [CZ.", "Cedar (CZ]", "Cedar [CZ]|", "Cedar [CZ]"] {
            XCTAssertEqual(mended(read, beside: "Dogwood [CZ]"), "Cedar [CZ]", read)
        }
        // No bracket is read, no other player has the tag, the letters go on, or the player has written the name so.
        XCTAssertEqual(mended("NR Cedar", beside: "[NR] Dogwood"), "NR Cedar")
        XCTAssertEqual(mended("INR] Cedar", beside: "Dogwood"), "INR] Cedar")
        XCTAssertEqual(mended("[NRA Cedar", beside: "[NR] Dogwood"), "[NRA Cedar")
        XCTAssertEqual(mended("INR] Cedar", beside: "[NR] Dogwood", keeping: ["INR] Cedar"]), "INR] Cedar")
    }

    /// Players who share a tag share its letters, and a pair that only one list has yet is no less a duel for it.
    func testASharedTagMakesNoPairAMisreadOne() {
        func war(_ duels: [(String, String)], lone: (String, String)) -> War {
            var battles = duels.flatMap { [War.Battle(attacker: $0.0, defender: $0.1, list: .attack), War.Battle(attacker: $0.1, defender: $0.0, list: .defence)] }
            battles.append(War.Battle(attacker: lone.0, defender: lone.1, list: .attack))
            return War(of: battles)
        }
        let real: [(duels: [(String, String)], lone: (String, String))] = [
            ([("[NORTHREACH] Cedar", "[SOUTHMARCH] Dogwood")], ("[NORTHREACH] Alder", "[SOUTHMARCH] Birch")),
            // After the name, and with a first letter in common too.
            ([("Cedar [NORTHREACH]", "Dogwood [SOUTHMARCH]")], ("Clover [NORTHREACH]", "Daphne [SOUTHMARCH]")),
            ([("[NORTH]Cedar", "[SOUTH]Dogwood")], ("[NORTH]Clover", "[SOUTH]Daphne")),
            // On one side only, and different tags.
            ([("[NORTHREACH] Cedar", "Dogwood")], ("[NORTHREACH] Alder", "Birch")),
            ([("[NORTHREACH] Cedar", "[SOUTHMARCH] Dogwood")], ("[EASTFOLD] Alder", "[WESTFOLD] Birch")),
        ]
        for (duels, lone) in real { XCTAssertEqual(war(duels, lone: lone).misread(), [], "\(lone)") }
        // A name half hidden, or run together with another row's, is still the one it has its letters from.
        let duels = [("[NORTHREACH] Cedar", "[SOUTHMARCH] Dogwood"), ("[NORTHREACH] Larch", "[SOUTHMARCH] Hawthorn")]
        for lone in [("[NORTHREACH] CedLevel 250", "[SOUTHMARCH] DogwBeowulf"), ("NORTHREACH CedLevel 250", "OUTHMARCH] DogwBeowulf"),
                     ("NORTHREACH] LarchFir", "[SOUTHMARCH] El HawthornElm")] {
            XCTAssertEqual(war(duels, lone: lone).misread(), [4], "\(lone)")
        }
    }

    /// The two false duels of the owner's saved wars, with names made up: two pages half over each other in the app switcher,
    /// and the kingdoms' names over the lists.
    func testAPairReadFromTwoPagesAtOnceIsNoDuel() {
        let duels = [("Cedar the Bold", "Dogwoodinha Lord"), ("Alder", "Birch")]
        func war(_ more: [(String, String)], mirrored: Bool = true) -> War {
            var war = War(of: (duels + (mirrored ? duels.map { ($1, $0) } : []) + more).map { War.Battle(attacker: $0, defender: $1) })
            (war.ours, war.theirs) = ("NORTHREACH", "SOUTHMARCH")
            return war
        }
        for pair in [("LiberaCedar the Bold", "DogwoodLevel 250 Beowulf Au"), ("NORTHREACH", "SOUTHMARCH")] {
            var one = war([pair])
            XCTAssertEqual(one.dropMisread(), 1)
            XCTAssertEqual(one.battles, war([]).battles)
            XCTAssertEqual(one.removedCount, 0)
        }
        // A duel whose other half is not read yet, players of two different duels, and duels that nothing vouches for.
        for (pair, mirrored) in [(("Elm", "Hazel"), true), (("Cedar the Bold", "Birch"), true), (("LiberaCedar the Bold", "DogwoodLevel 250"), false)] {
            var one = war([pair], mirrored: mirrored)
            XCTAssertEqual(one.dropMisread(), 0, pair.0)
        }
    }

    func testAKingdomScoresItsAttacks() throws {
        let score = try scored(attack: "wwlif", defence: "wlli").score
        XCTAssertEqual(score.attack, War.Tally(won: 2, lost: 1, idle: 1))
        XCTAssertEqual(score.defence, War.Tally(won: 1, lost: 2, idle: 1))
        XCTAssertEqual([score.ours, score.theirs], [2, 2])
    }

    /// The five wars measured against the game's counters, by their shapes.
    func testTheMeasuredWarsCountAsTheGameDoes() throws {
        for (attack, defence, counter) in [("iiiiiiiiiiiii", "iiiiiiiiiiiii", [0, 0]), ("wwwwwwiiiiiii", "wlliiiiiiiiii", [6, 2]),
                                           ("wwwwwwiiiiiii", "wllliiiiiiiii", [6, 3]), ("wwwwwwiiiiiii", "wllliiiiiiiii", [6, 3]),
                                           ("wllllliiiiii", "llllllllliii", [1, 9])] {
            let score = try scored(attack: attack, defence: defence).score
            XCTAssertEqual([score.ours, score.theirs], counter, "\(attack) \(defence)")
        }
    }

    func testStandingWhileTheWarRuns() throws {
        XCTAssertEqual(try scored(attack: "ww", defence: "li").standing, .leading)
        XCTAssertEqual(try scored(attack: "wi", defence: "ll").standing, .trailing)
        // A defense won adds nothing.
        XCTAssertEqual(try scored(attack: "wi", defence: "lwww").standing, .level)
        // All attacks won and all defenses lost is level.
        XCTAssertEqual(try scored(attack: "www", defence: "lll").standing, .level)
        let idle = try scored(attack: "iii", defence: "iii")
        XCTAssertEqual([idle.score.ours, idle.score.theirs], [0, 0])
        XCTAssertEqual(idle.standing, .level)
    }

    func testTheGamesWordStandsOnceTheWarIsDecided() throws {
        XCTAssertEqual(try scored(attack: "ww", defence: "ll", outcome: "VICTORY").standing, .victory)
        XCTAssertEqual(try scored(attack: "ww", defence: "ww", outcome: "DEFEAT").standing, .defeat)
        XCTAssertEqual(try scored(attack: "ww", defence: "li", outcome: "DRAW").standing, .draw)
    }

    func testACountAgainstTheGamesWordIsTold() throws {
        XCTAssertEqual(try scored(attack: "wl", defence: "ll", outcome: "VICTORY").contradiction,
                       "war count against the game's VICTORY: ours 1, theirs 2, pairs 2 and 2")
        XCTAssertNotNil(try scored(attack: "ww", defence: "ll", outcome: "VICTORY").contradiction)
        XCTAssertNotNil(try scored(attack: "ww", defence: "ll", outcome: "DEFEAT").contradiction)
        XCTAssertNotNil(try scored(attack: "ww", defence: "li", outcome: "DRAW").contradiction)
        XCTAssertNil(try scored(attack: "ww", defence: "ll", outcome: "DRAW").contradiction)
        XCTAssertNil(try scored(attack: "ww", defence: "wl", outcome: "VICTORY").contradiction)
        // A running war has no word to hold the count against, and a half read one no count yet.
        XCTAssertNil(try scored(attack: "ll", defence: "ll").contradiction)
        XCTAssertNil(try scored(attack: "ll", defence: "", outcome: "VICTORY").contradiction)
    }
}

private extension WarLog {
    mutating func log(_ screens: [War.Row]..., at now: Date) {
        for rows in screens { read(rows, at: now, day: "2026-12-27") }
    }
}
