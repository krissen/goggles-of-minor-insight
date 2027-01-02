import XCTest
@testable import GogglesCore

final class IntroTests: XCTestCase {
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).json")

    override func tearDown() { try? FileManager.default.removeItem(at: url) }

    func testTheIntroductionIsDueWithoutAReadableVersion() throws {
        XCTAssertNil(IntroFile.lastOpened(at: url), "no file")
        for text in ["", "broken", "{}"] {
            try Data(text.utf8).write(to: url)
            XCTAssertNil(IntroFile.lastOpened(at: url), "'\(text)'")
        }
    }

    func testTheVersionWrittenIsReadAndReplaced() throws {
        try IntroFile.write("0.1.0", at: url)
        XCTAssertEqual(IntroFile.lastOpened(at: url), "0.1.0")
        try IntroFile.write("0.2.0", at: url)
        XCTAssertEqual(IntroFile.lastOpened(at: url), "0.2.0")
    }
}
