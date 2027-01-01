import XCTest
@testable import GogglesCore

final class KeptFileTests: XCTestCase {
    private final class Notes: @unchecked Sendable { var lines: [String] = [] }

    func testOnlyAMissingFileIsReadAsEmpty() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        let notes = Notes()
        let file = KeptFile<[String]>(url, empty: [], note: { notes.lines.append($0) })
        XCTAssertEqual(file.read(), [], "no file")
        for broken in ["", "[\"a\"", "{\"a\": 1}"] {
            try Data(broken.utf8).write(to: url)
            XCTAssertNil(file.read(), broken)
            XCTAssertEqual(file.load(), [])
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), broken)
        }
        XCTAssertEqual(notes.lines, ["\(url.lastPathComponent): the file cannot be read and is left as it is"])
        try Data("[\"a\"]".utf8).write(to: url)
        XCTAssertEqual(file.read(), ["a"])
    }
}
