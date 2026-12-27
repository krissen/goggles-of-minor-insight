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
        XCTAssertTrue(war.csv.contains("attack,\"Elm\",\"Fir\",won\n"))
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

    func testAScreenGoesToTheWarItBelongsTo() {
        var log = WarLog()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        // Without the names of the kingdoms the screen begins a war, and the top of the page then names it.
        XCTAssertEqual(log.read(further, at: start, day: "2026-12-27"), 2)
        XCTAssertEqual(log.read(top, at: start + 60, day: "2026-12-27"), 2)
        XCTAssertEqual(log.wars.count, 1)
        XCTAssertEqual(log.wars[0].war.theirs, "SOUTHMARCH")
        XCTAssertEqual(log.wars[0].war.battles.count, 3)
        // The same kingdom two days later is the same war, another kingdom is a new one, and so is a list read a day later.
        log.read(top, at: start + 2 * 86400, day: "2026-12-29")
        XCTAssertEqual(log.wars.count, 1)
        log.read(top.map { ($0.x, $0.y, $0.light, $0.text == "SOUTHMARCH" ? "EASTFOLD" : $0.text) }, at: start + 2 * 86400 + 60, day: "2026-12-29")
        XCTAssertEqual(log.wars.map(\.day), ["2026-12-27", "2026-12-29"])
        log.read(further, at: start + 4 * 86400, day: "2026-12-31")
        XCTAssertEqual(log.wars.count, 3)
        // A screen of something else is not a war.
        XCTAssertEqual(log.read([(0.5, 0.5, 0.9, "PLAYER")], at: start, day: "2026-12-27"), 0)
        XCTAssertEqual(log.wars.count, 3)
    }

    func testAMisreadLetterIsStillTheSameName() {
        XCTAssertTrue(War.same("Realmshifter", "Realmshitter"))
        XCTAssertTrue(War.same("Gurnnink [CZ]", "Gurnnink [CZ)"))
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
