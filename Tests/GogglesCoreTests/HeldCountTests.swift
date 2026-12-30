import XCTest
@testable import GogglesCore

final class HeldCountTests: XCTestCase {
    func testTheCountAfterTheNameUnderThePictureIsNoPartOfIt() {
        let lines = ["Bag of Tricks", "Inventory", "Bag of Tricks (2)", "Level 1", "STATS", "Att: 0 (-109)"]
        XCTAssertEqual(ItemScreen(lines: lines)?.name, "Bag of Tricks")
    }
}

final class OwnNoticeTests: XCTestCase {
    private let sent = [(title: "190% Asgard Helmet", body: "Ornate Shocking Asgard Helmet, level 1.")]

    func testTheNameUnderThePictureIsReadUnderTheAppsOwnNotice() {
        let lines = ["190% Asgard Helmet", "Ornate Shocking Asgard Helmet, level 1.", "nu", "Ornate Asgard Helmet", "STATS", "HP: 59 (+59)"]
        XCTAssertNil(ItemScreen(lines: lines))
        XCTAssertEqual(ItemScreen(lines: lines, notices: sent)?.displayName, "Ornate Asgard Helmet")
    }

    func testANameHalfHiddenIsNotTaken() {
        let lines = ["190% Asgard Helmet", "Ornate Shocking Asgard Helmet, level 1.", "mate Asgard Helmet", "STATS", "HP: 59 (+59)"]
        XCTAssertNil(ItemScreen(lines: lines, notices: sent))
    }
}
