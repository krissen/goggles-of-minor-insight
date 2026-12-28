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
