import XCTest
@testable import GogglesCore

final class KeptFileTests: XCTestCase {
    private final class Notes: @unchecked Sendable { var lines: [String] = [] }
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func aside() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("raids-unreadable-") }
            .map { try String(contentsOf: folder.appendingPathComponent($0), encoding: .utf8) }.sorted()
    }

    func testABrokenFileIsMovedAsideAndNeverWrittenOver() throws {
        let url = folder.appendingPathComponent("raids.json")
        let notes = Notes()
        let file = KeptFile<[String]>(url, empty: [], note: { notes.lines.append($0) })
        XCTAssertEqual(file.read(), [], "no file")
        try Data("[\"a\"".utf8).write(to: url)
        XCTAssertEqual(file.read(), [])
        try file.write(["b"])
        XCTAssertEqual(file.read(), ["b"])
        XCTAssertEqual(try aside(), ["[\"a\""])
        // A second one, in the same second or not, takes a name of its own.
        try Data("{}".utf8).write(to: url)
        XCTAssertEqual(file.load(), [])
        XCTAssertEqual(try aside(), ["[\"a\"", "{}"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(notes.lines.count, 2)
    }

    func testAFileSetAsideIsRemovedAfterNinetyDays() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func name(daysAgo: Int, _ end: String = "") -> String { "raids-unreadable-\(1_800_000_000 - daysAgo * 86400)\(end).json" }
        let removed = [name(daysAgo: 90), name(daysAgo: 91), name(daysAgo: 91, "-2")]
        let kept = [name(daysAgo: 89), name(daysAgo: -400), name(daysAgo: 91, "-copy"), name(daysAgo: 91, "-2-3"), name(daysAgo: 91, "-"),
                    "raids-unreadable-.json", "raids-unreadable--5.json", "raids-unreadable-1e3.json", "wars-unreadable-1000.json",
                    "my-raids-unreadable-1000.json", "raids-unreadable-1000.txt", "raids.json"]
        for file in removed + kept { try Data().write(to: folder.appendingPathComponent(file)) }
        let notes = Notes()
        KeptFile<[String]>(folder.appendingPathComponent("raids.json"), empty: [], note: { notes.lines.append($0) }).removeOld(now: now)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), kept.sorted())
        XCTAssertEqual(notes.lines.count, removed.count)
    }

    /// A folder where the file should be stands for bytes that cannot be read.
    func testAFileThatCannotBeReadIsLeft() throws {
        let url = folder.appendingPathComponent("raids.json")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        let notes = Notes()
        let file = KeptFile<[String]>(url, empty: [], note: { notes.lines.append($0) })
        XCTAssertNil(file.read())
        XCTAssertNil(file.read())
        XCTAssertEqual(file.load(), [])
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(try aside(), [])
        XCTAssertEqual(notes.lines, ["raids.json: the file cannot be read and is left as it is"])
    }
}
