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

    func testTheFolderAndTheKeyboardsLogAreLeftOutOfBackups() throws {
        let documents = try folder(holding: [DiagnosticsLog.file, "frame-1.jpg", "wars.json"])
        let diagnostics = DiagnosticsLog.folder(in: documents)
        XCTAssertEqual(DiagnosticsLog.saved(in: diagnostics).map(\.lastPathComponent), ["frame-1.jpg", DiagnosticsLog.file])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: documents.path).sorted(), ["diagnostics", "wars.json"])
        XCTAssertEqual(try diagnostics.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)

        // Twice, as the second write replaces the marked file with a new one.
        let keyboard = diagnostics.appendingPathComponent(KeyboardLogFile.name)
        for line in ["a\n", "b\n"] { XCTAssertNil(KeyboardLogFile.append(line, to: [keyboard])) }
        XCTAssertEqual(try URL(fileURLWithPath: keyboard.path).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }

    private func folder(holding names: [String]) throws -> URL {
        let folder = url.appendingPathExtension(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        for name in names { try Data(name.utf8).write(to: folder.appendingPathComponent(name)) }
        return folder
    }

    private let report = "report-20261229-101500-0A1B2C3D.json"

    /// The switches decide what is in the folder, and the zip takes what is there.
    func testAShareHoldsWhatDiagnosticsSavedAndNothingElse() throws {
        let others = ["banner.jpg", "wars.json", "wishlists.json", "calibration-touches.txt", "report.json"]
        for held in [[], ["log.txt"], ["log.txt", "screen.txt"], ["log.txt", "screen.txt", "frame-0.jpg", "frame-4.jpg"],
                     ["log.txt", report], ["screen.txt"], [report]] {
            let folder = try folder(holding: held + others)
            XCTAssertEqual(DiagnosticsLog.saved(in: folder).map(\.lastPathComponent), held.sorted())
            let scratch = try self.folder(holding: [])
            let staged = try DiagnosticsLog.stage(from: folder, into: scratch)
            XCTAssertEqual(staged.files, held.count)
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: staged.folder.path).sorted(), held.sorted())
        }
    }

    /// The keyboard writes its log in the shared folder, outside the app's own.
    func testALogFromElsewhereGoesAlongWhereThereIsOne() throws {
        let other = try folder(holding: ["keyboard-log.txt"])
        let files = [other.appendingPathComponent("keyboard-log.txt"), other.appendingPathComponent("none.txt")]
        let staged = try DiagnosticsLog.stage(from: folder(holding: ["log.txt"]), into: folder(holding: []), also: files)
        XCTAssertEqual(staged.files, 2)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: staged.folder.path).sorted(), ["keyboard-log.txt", "log.txt"])
    }

    func testTheZipIsNamedForWhatItIsAndWhen() throws {
        let date = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 10, minute: 15, second: 7)))
        XCTAssertEqual(DiagnosticsLog.archiveName(date), "goggles-debug-log_261229_101507")
        let staged = try DiagnosticsLog.stage(from: folder(holding: ["log.txt"]), into: folder(holding: []), date: date)
        let zip = try DiagnosticsLog.zip(staged.folder)
        XCTAssertEqual(zip.url.lastPathComponent, "goggles-debug-log_261229_101507.zip")
        XCTAssertGreaterThan(zip.bytes, 0)
        XCTAssertEqual(try Data(contentsOf: zip.url).prefix(2), Data("PK".utf8))
    }

    func testNoReportIsWrittenWhileDiagnosticsIsOff() throws {
        let folder = try folder(holding: [])
        XCTAssertNil(DiagnosticsLog.keep(report: Data("{}".utf8), in: folder, enabled: false))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
    }

    func testTheOldestReportsGoPastTheCapAndRemovingTakesTheRest() throws {
        let folder = try folder(holding: ["banner.jpg"])
        let removed = (0..<4).map { DiagnosticsLog.keep(report: Data("\($0)".utf8), in: folder, enabled: true, date: Date(timeIntervalSince1970: Double($0) * 60), cap: 3) }
        XCTAssertEqual(removed, [0, 0, 0, 1])
        XCTAssertEqual(try DiagnosticsLog.saved(in: folder).map { try String(contentsOf: $0, encoding: .utf8) }, ["1", "2", "3"])
        DiagnosticsLog.remove(in: folder)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["banner.jpg"])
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
