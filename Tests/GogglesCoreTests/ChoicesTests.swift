import XCTest
@testable import GogglesCore

final class ChoicesTests: XCTestCase {
    private let suites = [UUID().uuidString, UUID().uuidString]
    private lazy var old = UserDefaults(suiteName: suites[0])!
    private lazy var new = UserDefaults(suiteName: suites[1])!

    override func tearDown() { for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) } }

    private func throughAFile(_ choices: Choices) throws -> Choices {
        try JSONDecoder().decode(Choices.self, from: JSONEncoder().encode(choices))
    }

    func testTheSectionsGoThroughAFile() throws {
        old.set(false, forKey: Part.record.key)
        old.set(true, forKey: Part.kingdom.key)
        let file = try throughAFile(Choices.current(in: old))
        XCTAssertTrue(file.changesSections(in: new))
        file.restore(to: new)
        XCTAssertEqual(Part.tabs(open: .start, in: new), [.start, .inventory, .kingdom])
        XCTAssertFalse(file.changesSections(in: new))
    }

    func testAKingdomNeverChosenIsNotWritten() throws {
        XCTAssertNil(try throughAFile(Choices.current(in: old)).kingdom)
        XCTAssertFalse(Choices.current(in: old).changesSections(in: new))
    }

    func testAFileFromBeforeChangesNothing() throws {
        new.set(false, forKey: Part.inventory.key)
        let file = try JSONDecoder().decode(Choices.self, from: Data("{}".utf8))
        XCTAssertFalse(file.changesSections(in: new))
        file.restore(to: new)
        XCTAssertEqual(Part.tabs(open: .start, in: new), [.start, .record])
    }
}
