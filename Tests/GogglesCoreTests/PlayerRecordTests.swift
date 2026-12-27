import Vision
import XCTest
@testable import GogglesCore

final class PlayerRecordTests: XCTestCase {
    private typealias Row = (left: Double, right: Double, y: Double, text: String)
    /// The screen as the text reader gives it: tabs, labels and values, each with its place.
    private let screen: [Row] = [
        (0.04, 0.32, 0.05, "Achievements"), (0.30, 0.70, 0.05, "Player Record"), (0.68, 0.96, 0.05, "Leaderboards"),
        (0.30, 0.70, 0.113, "PLAYER"), (0.04, 0.10, 0.169, "Level"), (0.04, 0.20, 0.203, "Ascension Level"), (0.04, 0.14, 0.238, "Kingdom"),
        (0.04, 0.12, 0.305, "Class"), (0.04, 0.14, 0.374, "Playtime"), (0.30, 0.70, 0.428, "RANKINGS"),
        (0.04, 0.16, 0.483, "Global Rank"), (0.04, 0.18, 0.520, "Regional rank"), (0.04, 0.22, 0.556, "Competitive rank"), (0.30, 0.70, 0.600, "EQUIPMENT"),
        (0.04, 0.16, 0.650, "Wooden Staff"),
        (0.94, 0.96, 0.171, "120"), (0.96, 0.96, 0.205, "7"), (0.84, 0.96, 0.240, "Testhold"), (0.80, 0.96, 0.307, "Mage • Seer"),
        (0.88, 0.96, 0.376, "12d, 3h"), (0.84, 0.96, 0.486, "#4 321"), (0.90, 0.96, 0.521, "#87"), (0.84, 0.96, 0.559, "#1 005"),
    ]
    /// The end of the statistics list: no heading in view.
    private let tail: [Row] = [
        (0.04, 0.16, 0.10, "Monsters slain"), (0.88, 0.96, 0.10, "9 876"), (0.04, 0.16, 0.15, "Bosses slain"), (0.90, 0.96, 0.15, "432"),
        (0.04, 0.16, 0.20, "Endless record"), (0.88, 0.96, 0.20, "Floor 31"),
    ]

    func testLabelsAndValuesArePairedByHeight() {
        let read = PlayerScreen(rows: screen)
        XCTAssertTrue(read.headed)
        XCTAssertEqual(read.stats["Global Rank"], "#4 321")
        XCTAssertEqual(read.stats["Class"], "Mage • Seer")
        XCTAssertEqual(read.stats["Playtime"], "12d, 3h")
        // The tabs stand side by side too, and a line of equipment has no value.
        XCTAssertNil(read.stats["Achievements"])
        XCTAssertNil(read.stats["Wooden Staff"])
        XCTAssertEqual(read.stats.count, 8)
    }

    func testValuesAsNumbers() {
        var log = RankLog()
        log.take(PlayerScreen(rows: screen + [(0.04, 0.16, 0.9, "Riftfall"), (0.84, 0.96, 0.9, "Rank 65")]), day: "2026-01-02")
        let day = log.measurements[0]
        XCTAssertEqual(day.number(RankLog.global), 4321)
        XCTAssertEqual(day.number(RankLog.regional), 87)
        XCTAssertEqual(day.number("Riftfall"), 65)
        XCTAssertNil(day.number("Playtime"))
        XCTAssertNil(day.number("Kingdom"))
        let odd = RankLog.Measurement(day: "", stats: ["a": "84 3", "b": "2 464 687m", "c": "2464 687m", "d": "2023-05-07", "e": "Floor 470"])
        XCTAssertEqual(["a", "b", "c", "d", "e"].map(odd.number), [84, 2464687, 2464687, nil, 470])
    }

    func testTheDayGrowsAsThePlayerScrolls() {
        var log = RankLog()
        // Some other screen, before anything is known: nothing is taken.
        XCTAssertFalse(log.take(PlayerScreen(rows: tail), day: "2026-01-02"))
        XCTAssertTrue(log.take(PlayerScreen(rows: screen), day: "2026-01-02", latitude: 59.4, longitude: 13.5))
        XCTAssertFalse(log.take(PlayerScreen(rows: screen), day: "2026-01-02"))
        // The statistics heading with the first two lines, then the rest of the list without a heading.
        XCTAssertTrue(log.take(PlayerScreen(rows: [(0.30, 0.70, 0.05, "STATISTICS")] + Array(tail.prefix(4))), day: "2026-01-02"))
        XCTAssertTrue(log.take(PlayerScreen(rows: tail), day: "2026-01-02"))
        XCTAssertEqual(log.measurements.count, 1)
        XCTAssertEqual(log.measurements[0].number("Endless record"), 31)
        XCTAssertEqual(log.measurements[0].number(RankLog.competitive), 1005)
        XCTAssertEqual(log.measurements[0].latitude, 59.4)
    }

    func testImportOfTheOldFile() {
        var log = RankLog()
        log.take(PlayerScreen(rows: screen), day: "2025-03-02")
        let unread = log.importCSV("Date;Global;Regional;Competitive;\n2025-03-01;700;30;120;\n2025-03-02;699;30;121;\n2025-03-03;No match;No match;No match;\n\n")
        XCTAssertEqual(unread, ["2025-03-03;No match;No match;No match;"])
        XCTAssertEqual(log.measurements.map(\.day), ["2025-03-01", "2025-03-02"])
        XCTAssertEqual(log.measurements[0].number(RankLog.regional), 30)
        // The day the app had read itself is kept.
        XCTAssertEqual(log.measurements[1].number(RankLog.global), 4321)
    }

    func testTheLogSurvivesBeingSavedAndMerged() throws {
        var log = RankLog()
        log.take(PlayerScreen(rows: screen), day: "2026-01-02", latitude: 59.4, longitude: 13.5)
        let saved = try JSONDecoder().decode(RankLog.self, from: JSONEncoder().encode(log))
        XCTAssertEqual(saved, log)
        var other = RankLog()
        _ = other.importCSV("2026-01-01;5;5;5;\n2026-01-02;5;5;5;")
        other.merge(saved)
        XCTAssertEqual(other.measurements.map { $0.number(RankLog.global) }, [5, 5])
        log.merge(other)
        XCTAssertEqual(log.measurements.map { $0.number(RankLog.global) }, [5, 4321])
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

    /// A recording of the player scrolling through the whole record, as frames, when it is on this machine.
    func testARecordedScrollIsReadWhole() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("local/rank/frames")
        let frames = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "png" }.sorted { $0.path < $1.path }
        guard !frames.isEmpty else { throw XCTSkip("no local frames") }
        var log = RankLog()
        for frame in frames {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(url: frame).perform([request])
            log.take(PlayerScreen(rows: (request.results ?? []).compactMap { result in
                result.topCandidates(1).first.map { (left: result.boundingBox.minX, right: result.boundingBox.maxX, y: 1 - result.boundingBox.midY, text: $0.string) }
            }), day: "2026-12-27")
        }
        let day = try XCTUnwrap(log.measurements.first)
        print("READ", day.stats.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " | "))
        XCTAssertEqual(day.number(RankLog.global), 2516)
        XCTAssertEqual(day.number(RankLog.regional), 122)
        XCTAssertEqual(day.number(RankLog.competitive), 1196)
        XCTAssertEqual(day.number("Monsters slain"), 230288)
        XCTAssertEqual(day.number("Entries completed"), 525)
        XCTAssertEqual(day.number("Riftfall"), 65)
        XCTAssertEqual(day.number("Monuments cleared"), 84)
        XCTAssertEqual(day.stats["Kingdom"], "Sessrúmnir")
        // Nothing of the menu behind, of the headings the close button cuts in two, or of icons read as letters.
        XCTAssertEqual(day.stats.count, 54)
    }

    func testASpellingTheLogHasIsKept() {
        var log = RankLog()
        log.take(PlayerScreen(rows: [(0.4, 0.6, 0.1, "EVENTS"), (0.1, 0.3, 0.2, "Frostfallen"), (0.8, 0.96, 0.2, "Rank 44")]), day: "2026-01-01")
        log.take(PlayerScreen(rows: [(0.4, 0.6, 0.1, "EVENTS"), (0.1, 0.3, 0.2, "* Frosttallen"), (0.8, 0.96, 0.2, "Rank 43")]), day: "2026-01-02")
        XCTAssertEqual(log.measurements.map { $0.number("Frostfallen") }, [44, 43])
    }
}
