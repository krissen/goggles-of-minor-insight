// Measures for the list of read items (issue #132): how many different items a player's logs hold a day, and what a
// list of a given length costs in a file of the kind the raids have (JSON, written whole).
//
//   swiftc -O -parse-as-library -o local/measure_item_list Sources/GogglesCore/*.swift tools/measure_item_list.swift
//   local/measure_item_list                       size, and the time to save one item more: 1000, 5000, 10000, 50000 items
//   local/measure_item_list local/diag-*/log.txt  different items a day: name, quality and level, from the item notices
//
// The logs only name an item that a notice was sent about, so the count is of those. A line of a log that several
// files hold is counted once. The times are a Mac's; a phone is slower.

import Foundation

// The package's catalog looks for its bundle, which this build has none of; nothing here reads the catalog.
extension Bundle { static var module: Bundle { .main } }

/// A row as proposed: what a wishlist keeps of a copy, with the item it is a copy of and when it was read.
private struct Row: Codable {
    let id: UUID
    let item, shownName: String
    let read: Date
    let copy: ScannedCopy
}

@main struct MeasureItemList {
    static func main() {
        let files = Array(CommandLine.arguments.dropFirst())
        let usage = "usage: measure_item_list [LOG...]"
        if files.contains("-h") || files.contains("--help") { return print(usage) }
        guard !files.contains(where: { $0.hasPrefix("-") }) else {
            print(usage)
            exit(2)
        }
        files.isEmpty ? [1000, 5000, 10_000, 50_000].forEach(cost) : count(files)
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
            Row(id: UUID(), item: "arisen-banshee-robe", shownName: "Ornate Arisen Banshee Robe", read: now.addingTimeInterval(Double(i - count) * 600),
                copy: ScannedCopy(day: "2027-01-01", level: 10, stats: ["defense": 412, "resistance": 398, "hp": 220, "ward": 24], quality: 187...188,
                                  name: "187% Arisen Banshee Robe", wearing: nil))
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("measure_item_list-\(ProcessInfo.processInfo.processIdentifier).json")
        defer { try? FileManager.default.removeItem(at: file) }
        try! JSONEncoder().encode(rows).write(to: file, options: .atomic)
        let size = (try! Data(contentsOf: file)).count
        let read = time { _ = try! JSONDecoder().decode([Row].self, from: Data(contentsOf: file)) }
        let save = time {
            var kept = try! JSONDecoder().decode([Row].self, from: Data(contentsOf: file))
            // The same item again moves to the top: looked for by what makes it the same.
            let new = kept[0]
            kept.removeAll { $0.item == "none" && $0.copy.level == new.copy.level && $0.copy.quality == new.copy.quality }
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
