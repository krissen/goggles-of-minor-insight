import XCTest
@testable import GogglesCore

final class KeyboardLogTests: XCTestCase {
    /// A Mac reads nothing at the shared folder's root (devicectl: "outside the directories the container access
    /// policy allows"), so a log written there cannot be fetched.
    func testTheSharedLogLiesUnderLibrary() {
        XCTAssertEqual(KeyboardLogFile.shared(URL(filePath: "/group")).path, "/group/Library/keyboard-log.txt")
    }

    func testTheLineGoesToTheFirstFileThatTakesItAndAFailureIsSaid() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let (closed, open) = (folder.appending(path: "none/log"), folder.appending(path: "log"))
        XCTAssertNil(KeyboardLogFile.append("a\n", to: [closed, open]))
        XCTAssertNil(KeyboardLogFile.append("b\n", to: [closed, open]))
        XCTAssertEqual(try String(contentsOf: open, encoding: .utf8), "a\nb\n")
        XCTAssertEqual(KeyboardLogFile.append("c\n", to: [closed]), "NSCocoaErrorDomain 4")
        XCTAssertEqual(KeyboardLogFile.append("c\n", to: []), "no folder")
    }

    /// A switch that cannot be read, or that the app has not written yet, leaves the log on.
    func testOnlyAnOffThatIsReadStopsTheLog() {
        XCTAssertEqual([nil, "on", "off"].map(KeyboardLogFile.wanted), [true, true, false])
    }
}
