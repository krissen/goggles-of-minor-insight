import XCTest
@testable import GogglesCore

final class ItemLogTests: XCTestCase {
    private func entry(_ base: String = "Arisen Sword", word: String? = nil, level: Int? = 10, attack: Int = 100,
                       quality: ClosedRange<Int>? = nil, day: String = "2027-01-01", read: TimeInterval = 0) -> ItemLog.Entry {
        ItemLog.Entry(item: nil, base: base, word: word, name: quality.map { "\(base) \($0.lowerBound)%" } ?? base,
                      read: Date(timeIntervalSince1970: read),
                      copy: ScannedCopy(day: day, level: level, stats: ["Attack": attack], quality: quality))
    }

    func testAnItemReadAgainMovesToTheTopAndIsNotCountedAgain() {
        var log = ItemLog()
        let first = log.read(entry(quality: 150...150))
        log.read(entry("Arisen Shield", word: "ornate"))
        // Looked at again from the top, before the adornments: what was found before stays.
        XCTAssertEqual(log.read(entry(read: 5)), first)
        XCTAssertEqual(log.entries.map(\.base), ["Arisen Sword", "Arisen Shield"])
        XCTAssertEqual(log.entries[0].name, "Arisen Sword 150%")
        XCTAssertEqual(log.entries[0].copy.quality, 150...150)
        XCTAssertEqual(log.total, 2)
        XCTAssertEqual(log.byWord, ["": 1, "ornate": 1])
        XCTAssertEqual(log.since, "2027-01-01")
    }

    func testAnotherLevelOrStatIsAnotherItem() {
        var log = ItemLog()
        log.read(entry())
        log.read(entry(level: 11))
        log.read(entry(attack: 101))
        log.read(entry(word: "ornate"))
        XCTAssertEqual(log.entries.count, 4)
        XCTAssertEqual(log.total, 4)
    }

    func testLaterFramesFillInTheRowOfTheItemOnScreen() {
        var log = ItemLog()
        let row = log.read(entry())
        XCTAssertEqual(log.read(entry(quality: 150...150, read: 1), current: row), row)
        XCTAssertEqual(log.entries.count, 1)
        XCTAssertEqual(log.entries[0].copy.quality, 150...150)
        // Nothing new: the row keeps its time, and nothing has to be saved.
        let before = log
        log.read(entry(quality: 150...150, read: 9), current: row)
        XCTAssertEqual(log, before)
    }

    func testAMisreadFirstFrameIsJoinedWithItsItem() {
        var log = ItemLog()
        log.read(entry())
        let misread = log.read(entry(attack: 1000))
        XCTAssertEqual(log.total, 2)
        log.read(entry(), current: misread)
        XCTAssertEqual(log.entries.count, 1)
        XCTAssertEqual(log.total, 1)
    }

    func testARemovedRowStaysRemovedWhileItsItemIsOnScreen() {
        var log = ItemLog()
        let row = log.read(entry())
        log.remove(row)
        log.read(entry(read: 1), current: row)
        XCTAssertTrue(log.entries.isEmpty)
        XCTAssertEqual(log.total, 1)
        log.removeAll()
        XCTAssertEqual(log.total, 1)
    }

    private func read(_ stats: [String: Int], at: TimeInterval, level: Int? = 10) -> ItemLog.Entry {
        ItemLog.Entry(item: nil, base: "Arisen Sword", word: nil, name: "Arisen Sword", read: Date(timeIntervalSince1970: at),
                      copy: ScannedCopy(day: "2027-01-01", level: level, stats: stats))
    }

    /// Part of the page scrolled out of sight: the row keeps what only an earlier reading had, and a later value wins.
    func testStatsOfAnEarlierReadingStay() {
        let both = ["attack": 100, "ward": 7], later = ["attack": 100, "dexterity": 3]
        let all = ["attack": 100, "ward": 7, "dexterity": 3]
        // Read again.
        var log = ItemLog()
        log.read(read(both, at: 1))
        log.read(read(later, at: 2))
        XCTAssertEqual(log.entries.map(\.copy.stats), [all])
        // The row on screen turns out to be one that was read before.
        log = ItemLog()
        log.read(read(both, at: 1))
        let current = log.read(read(["attack": 9], at: 2))
        log.read(read(later, at: 3), current: current)
        XCTAssertEqual(log.entries.map(\.copy.stats), [all])
        // From a file, whichever of the two is the later.
        for (ours, theirs) in [(1.0, 2.0), (2.0, 1.0)] {
            var mine = ItemLog(), file = ItemLog()
            mine.read(read(["attack": 100, "ward": ours == 2 ? 8 : 7], at: ours))
            file.read(read(["attack": 100, "dexterity": 3], at: theirs))
            mine.merge(file)
            XCTAssertEqual(mine.entries.map(\.copy.stats), [["attack": 100, "dexterity": 3, "ward": ours == 2 ? 8 : 7]])
        }
    }

    func testTheOldestFallsOffAndTheCountStays() {
        var log = ItemLog()
        for level in 0...ItemLog.cap { log.read(entry(level: level)) }
        XCTAssertEqual(log.entries.count, ItemLog.cap)
        XCTAssertEqual(log.entries.last?.copy.level, 1)
        XCTAssertEqual(log.total, ItemLog.cap + 1)
        // Fallen off, it is new when read again.
        log.read(entry(level: 0))
        XCTAssertEqual(log.total, ItemLog.cap + 2)
    }

    func testAFileTakenInTwiceCountsOnce() {
        var file = ItemLog()
        file.read(entry(read: 2))
        file.read(entry("Arisen Shield", day: "2026-12-31", read: 1))
        var log = ItemLog()
        XCTAssertEqual(log.merge(file), 2)
        XCTAssertEqual(log.merge(file), 0)
        XCTAssertEqual(log, file.sortedByTime)
        // The same item read on this phone is one row, with the later time.
        var other = ItemLog()
        other.read(entry(quality: 150...150, read: 9))
        XCTAssertEqual(other.merge(file), 1)
        XCTAssertEqual(other.entries.map(\.read.timeIntervalSince1970), [9, 1])
        XCTAssertEqual(other.total, 2)
    }

    func testTheFileIsWrittenAndReadBack() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let file = ItemFile(url: url, note: { _ in })
        for level in 0..<50 { file.update { $0.read(entry(level: level)) } }
        file.flush()
        XCTAssertEqual(ItemFile(url: url, note: { _ in }).load().entries.count, 50)
    }

    /// The whole rule is `KeptFile`'s, tested there; here that the list goes by it.
    func testAFileThatCannotBeReadIsNeverWrittenOver() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = folder.appendingPathComponent("read-items.json")
        defer { try? FileManager.default.removeItem(at: folder) }
        // A folder in the file's place cannot be read: nothing is written.
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let file = ItemFile(url: url, note: { _ in })
        file.update { $0.read(entry()) }
        file.flush()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: url.path), [])
        // Bytes that cannot be decoded are set aside, and the list begins again.
        try FileManager.default.removeItem(at: url)
        try Data("not a list".utf8).write(to: url)
        file.update { $0.read(entry()) }
        file.flush()
        let aside = try XCTUnwrap(try FileManager.default.contentsOfDirectory(atPath: folder.path).first { $0.hasPrefix("read-items-unreadable-") })
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(aside)), Data("not a list".utf8))
        XCTAssertEqual(file.load().entries.count, 1)
    }
}

private extension ItemLog {
    var sortedByTime: ItemLog {
        var copy = ItemLog()
        copy.merge(self)
        return copy
    }
}

final class ItemFilterTests: XCTestCase {
    private func entry(_ base: String, word: String? = nil, item: String? = nil, read: Date) -> ItemLog.Entry {
        ItemLog.Entry(item: item, base: base, word: word, name: "170% \(base)", read: read,
                      copy: ScannedCopy(day: "2027-01-01", level: base.count, stats: ["ward": 152, "attack": 5], quality: 92...94))
    }

    func testTheListIsNarrowedByNameWordWishlistAndDate() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_798_800_000), day: TimeInterval = 86400
        var log = ItemLog()
        log.read(entry("Arisen Sword", read: now.addingTimeInterval(-10 * day)))
        log.read(entry("Banshee Robe", word: "ornate", item: "robe", read: now))
        func found(_ change: (inout ItemLog.Filter) -> Void) -> [String] {
            var filter = ItemLog.Filter()
            change(&filter)
            return log.found(filter, wished: ["robe"], now: now, calendar: calendar).map(\.base)
        }
        XCTAssertEqual(found { _ in }, ["Banshee Robe", "Arisen Sword"])
        XCTAssertEqual(found { $0.words = " sword " }, ["Arisen Sword"])
        XCTAssertEqual(found { $0.word = "ornate" }, ["Banshee Robe"])
        XCTAssertEqual(found { $0.word = "" }, ["Arisen Sword"])
        XCTAssertEqual(found { $0.wished = true }, ["Banshee Robe"])
        XCTAssertEqual(found { $0.days = 7 }, ["Banshee Robe"])
        XCTAssertEqual(found { $0.days = 30 }.count, 2)
        XCTAssertEqual(ItemLog.days(log.entries, calendar: calendar).map(\.entries.count), [1, 1])
        XCTAssertEqual(log.entries[0].qualityText, "92–94%")
        XCTAssertEqual(log.entries[0].statLines.map { "\($0.label) \($0.value)" }, ["Att 5", "Ward 152%"])
    }
}
