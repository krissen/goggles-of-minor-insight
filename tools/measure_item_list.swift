// Measures for the list of read items (issue #132): how many different items a player's logs hold a day, and what a
// list of a given length costs in a file of the kind the raids have (JSON, written whole).
//
//   swiftc -O -parse-as-library -o local/measure_item_list Sources/GogglesCore/*.swift tools/measure_item_list.swift
//   local/measure_item_list                       size, and the time to save one item more: 1000, 5000, 10000, 50000 items
//   local/measure_item_list local/diag-*/log.txt  different items a day: name, quality and level, from the item notices
//   local/measure_item_list local/diag-*/screen.txt
//                        the list the app would hold after those readings, and the rows that may be one item twice:
//                        the same name and level on the same day, with statistics that differ
//
// The logs only name an item that a notice was sent about, so the count is of those. A line that several files hold is
// counted once. screen.txt has no positions and says nothing of a notice over the game, so it is read without both.
// The catalog is looked for beside the built tool: cp -r Sources/GogglesCore/Resources/items.json local/
// The times are a Mac's; a phone is slower.

import Foundation

// The package's catalog looks for its bundle, which this build has none of: it is looked for beside the tool.
extension Bundle { static var module: Bundle { .main } }

@main struct MeasureItemList {
    static func main() {
        let files = Array(CommandLine.arguments.dropFirst())
        let usage = "usage: measure_item_list [LOG...]"
        if files.contains("-h") || files.contains("--help") { return print(usage) }
        guard !files.contains(where: { $0.hasPrefix("-") }) else {
            print(usage)
            exit(2)
        }
        if files.isEmpty { return [1000, 5000, 10_000, 50_000].forEach(cost) }
        let screens = files.filter { $0.hasSuffix("screen.txt") }
        screens.isEmpty ? count(files) : list(screens)
    }

    /// The readings through the tracker and into the list, as the app takes them.
    static func list(_ files: [String]) {
        guard !Catalog.bundled.items.isEmpty else { return print("no catalog beside the tool: cp Sources/GogglesCore/Resources/items.json local/") }
        var tracker = Tracker(), announcer = Announcer(), log = ItemLog()
        var seen: Set<Substring> = [], listed: (held: Int, id: UUID)?
        var texts: [String] = [], readings = 0
        texts = files.sorted().map { (try? String(contentsOfFile: $0, encoding: .utf8)) ?? "" }
        for (number, text) in texts.enumerated() {
            for line in text.split(separator: "\n") where seen.insert(line).inserted {
                guard let end = line.range(of: "]: ") else { continue }
                let found = line[end.upperBound...].components(separatedBy: " | ")
                let lines = found.map { $0.hasPrefix("~") ? String($0.dropFirst()) : $0 }
                let reading = tracker.read(lines: lines, whole: found.filter { !$0.hasPrefix("~") })
                _ = announcer.take(reading, items: tracker.items, template: NameTemplate.standard)
                guard let outcome = announcer.outcome, outcome != .unread,
                      let entry = ItemLog.Entry(reading: reading, name: announcer.insert, read: Date(timeIntervalSince1970: Double(number * 100_000 + readings))) else { continue }
                readings += 1
                let current = listed?.held == tracker.items ? listed?.id : nil
                listed = (tracker.items, log.read(entry, current: current))
            }
        }
        print("\(readings) readings of items, \(log.entries.count) rows, \(log.total) counted, by word: \(log.byWord.sorted { $0.key < $1.key })")
        let doubles = Dictionary(grouping: log.entries) { "\($0.base), \($0.word ?? "no word"), level \($0.copy.level.map(String.init) ?? "?")" }.filter { $0.value.count > 1 }
        print("\(doubles.count) names and levels with more than one row:")
        for (what, rows) in doubles.sorted(by: { $0.key < $1.key }) {
            print("  \(what)")
            for row in rows { print("    \(row.name): \((row.copy.stats ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))") }
        }
        // A name read differently would give two rows with the same statistics under two names.
        let renamed = Dictionary(grouping: log.entries.filter { !($0.copy.stats ?? [:]).isEmpty }) {
            "level \($0.copy.level ?? 0): \(($0.copy.stats ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))"
        }.filter { Set($0.value.map(\.base)).count > 1 }
        print("\(renamed.count) sets of statistics under more than one name:")
        for (what, rows) in renamed.sorted(by: { $0.key < $1.key }) { print("  \(rows.map(\.base).joined(separator: " / ")): \(what)") }
        print("\(log.entries.filter { $0.item == nil }.count) rows not in the catalog: \(log.entries.filter { $0.item == nil }.map(\.base).sorted().joined(separator: ", "))")
    }

    static func count(_ files: [String]) {
        var days: [String: Set<String>] = [:], seen: Set<String> = []
        var all: Set<String> = [], reads = 0
        for file in files {
            var day: String?
            for line in ((try? String(contentsOfFile: file, encoding: .utf8)) ?? "").split(separator: "\n") {
                // Most lines are screen text; only the two kinds below are looked into.
                guard line.hasPrefix("20") || line.contains(" notice of ") else { continue }
                if let header = line.firstMatch(of: #/^(\d{4}-\d\d-\d\d), /#) { day = String(header.1) }
                guard let day, let found = line.firstMatch(of: #/^(\d+:\d\d:\d\d) notice of (.+), (quality .+%|celestial|quality untold), level (\d+)/#),
                      seen.insert("\(day) \(line)").inserted else { continue }
                let item = "\(found.2), \(found.3), level \(found.4)"
                days[day, default: []].insert(item)
                all.insert(item)
                reads += 1
            }
        }
        for (day, items) in days.sorted(by: { $0.key < $1.key }) { print("\(day): \(items.count) different items") }
        print("\(reads) item notices, \(all.count) different items over \(days.count) days")
    }

    static func cost(_ count: Int) {
        let now = Date()
        let rows = (0..<count).map { i in
            ItemLog.Entry(item: "arisen-banshee-robe", base: "Arisen Banshee Robe", word: "ornate", name: "187% Arisen Banshee Robe",
                          read: now.addingTimeInterval(Double(i - count) * 600),
                          copy: ScannedCopy(day: "2027-01-01", level: 10, stats: ["defense": 412, "resistance": 398, "hp": 220, "ward": 24], quality: 187...188))
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("measure_item_list-\(ProcessInfo.processInfo.processIdentifier).json")
        defer { try? FileManager.default.removeItem(at: file) }
        try! JSONEncoder().encode(rows).write(to: file, options: .atomic)
        let size = (try! Data(contentsOf: file)).count
        let read = time { _ = try! JSONDecoder().decode([ItemLog.Entry].self, from: Data(contentsOf: file)) }
        let save = time {
            var kept = try! JSONDecoder().decode([ItemLog.Entry].self, from: Data(contentsOf: file))
            // The same item again moves to the top: looked for by what makes it the same.
            let new = kept[0]
            kept.removeAll { $0.base == "none" && $0.copy.level == new.copy.level && $0.copy.quality == new.copy.quality }
            kept.append(new)
            try! JSONEncoder().encode(kept).write(to: file, options: .atomic)
        }
        print("\(count) items: \(String(format: "%.1f", Double(size) / 1e6)) MB, read \(String(format: "%.0f", read)) ms, save one more \(String(format: "%.0f", save)) ms")
    }

    /// The median of five runs, in ms.
    static func time(_ run: () -> Void) -> Double {
        (0..<5).map { _ in
            let start = DispatchTime.now().uptimeNanoseconds
            run()
            return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
        }.sorted()[2]
    }
}
