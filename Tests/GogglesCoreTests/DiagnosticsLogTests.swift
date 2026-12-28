import XCTest
@testable import GogglesCore

final class DiagnosticsLogTests: XCTestCase {
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    override func tearDown() { try? FileManager.default.removeItem(at: url) }

    private func text() throws -> String { try String(contentsOf: url, encoding: .utf8) }

    func testAFileThatCannotBeOpenedKeepsWhatItHolds() throws {
        DiagnosticsLog.append("one\n", to: url, cap: 100)
        try FileManager.default.setAttributes([.posixPermissions: 0o200], ofItemAtPath: url.path)
        DiagnosticsLog.append("two\n", to: url, cap: 100)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        XCTAssertEqual(try text(), "one\n")
    }

    func testRemovingTakesTheLogAndTheFramesAndNothingElse() throws {
        let folder = url.appendingPathExtension("d")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in ["log.txt", "screen.txt", "frame-0.jpg", "frame-4.jpg", "banner.jpg", "frames.json"] {
            try Data().write(to: folder.appendingPathComponent(name))
        }
        DiagnosticsLog.remove(in: folder)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), ["banner.jpg", "frames.json"])
    }

    func testRemovingTheScreenTextLeavesTheLogAndCountsWhatWent() throws {
        let folder = url.appendingPathExtension("d")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        DiagnosticsLog.append("capture started\n", to: folder.appendingPathComponent(DiagnosticsLog.file), cap: 100)
        for line in ["Alder | Birch\n", "Cedar\n"] { DiagnosticsLog.append(line, to: folder.appendingPathComponent(DiagnosticsLog.screenFile), cap: 100) }
        try Data().write(to: folder.appendingPathComponent("frame-2.jpg"))
        let removed = DiagnosticsLog.removeScreenText(in: folder)
        XCTAssertEqual([removed.lines, removed.frames], [2, 1])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [DiagnosticsLog.file])
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent(DiagnosticsLog.file), encoding: .utf8), "capture started\n")
    }

    func testTheCapUnlessAnotherIsGivenIsTenMegabytes() throws {
        XCTAssertEqual(DiagnosticsLog.cap, 10_000_000)
        try Data(String(repeating: "123456789\n", count: 1_000_000).utf8).write(to: url)
        DiagnosticsLog.append("one more\n", to: url)
        XCTAssertLessThanOrEqual(try Data(contentsOf: url).count, 7_500_000)
    }

    func testTheCutLogReplacesTheFileInOneStep() throws {
        func number() throws -> Int? { try FileManager.default.attributesOfItem(atPath: url.path)[.systemFileNumber] as? Int }
        DiagnosticsLog.append("aaaaaaaaa\n", to: url, cap: 15)
        let before = try number()
        DiagnosticsLog.append("bbbbbbbbb\n", to: url, cap: 15)
        XCTAssertEqual(try text(), "bbbbbbbbb\n")
        // Another file has taken its place; the one that was there was never cut short.
        XCTAssertNotEqual(try number(), before)
    }

    func testLinesAreAddedToWhatIsThere() throws {
        DiagnosticsLog.append("one\n", to: url, cap: 100)
        DiagnosticsLog.append("two\n", to: url, cap: 100)
        XCTAssertEqual(try text(), "one\ntwo\n")
    }

    func testTheOldestWholeLinesAreDroppedPastTheCap() throws {
        // Ten lines of ten bytes fill a cap of 100 exactly, and nothing is dropped.
        let lines = (0..<11).map { "line \($0 + 1000)\n" }
        for line in lines.prefix(10) { DiagnosticsLog.append(line, to: url, cap: 100) }
        XCTAssertEqual(try text(), lines.prefix(10).joined())
        // The next one passes it: 75 bytes hold seven whole lines.
        DiagnosticsLog.append(lines[10], to: url, cap: 100)
        XCTAssertEqual(try text(), lines.suffix(7).joined())
    }

    func testALineThatStartsWhereTheCutFallsIsKept() throws {
        for line in ["aaaaaaaaa\n", "bbbbbbbbb\n", "ccccccccc\n"] { DiagnosticsLog.append(line, to: url, cap: 27) }
        XCTAssertEqual(try text(), "bbbbbbbbb\nccccccccc\n")
    }
}
