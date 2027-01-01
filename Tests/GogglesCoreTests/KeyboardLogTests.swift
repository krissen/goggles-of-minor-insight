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

    /// The switch is off until the player turns it on, also before the app has written it.
    func testOnlyAnOnThatIsReadKeepsTheLog() {
        XCTAssertEqual([nil, "", "on", "off"].map(KeyboardLogFile.wanted), [false, false, true, false])
    }

    func testAnOffThatIsReadRemovesTheLogAndASwitchThatIsNotReadLeavesIt() throws {
        let log = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: log) }
        for (stored, stays) in [(nil, true), ("on", true), ("off", false)] as [(String?, Bool)] {
            XCTAssertNil(KeyboardLogFile.append("a\n", to: [log]))
            KeyboardLogFile.removeUnwanted([log], stored: stored)
            XCTAssertEqual(FileManager.default.fileExists(atPath: log.path), stays, stored ?? "nil")
        }
        // Nothing there is no fault.
        KeyboardLogFile.removeUnwanted([log], stored: "off")
    }
}
