// Measures how the two other pages that are read by scrolling are told from every other page, for the signal of their stops:
//
//   swiftc -O -parse-as-library -o /tmp/scroll_pages tools/measure_scroll_pages.swift Sources/GogglesCore/*.swift
//   /tmp/scroll_pages Sources/GogglesCore/Resources/items.json --items SCREEN.TXT ...
//   swift tools/ocr.swift --boxes FRAMES/*.png > /tmp/record.txt
//   /tmp/scroll_pages Sources/GogglesCore/Resources/items.json --record /tmp/record.txt ...
//
// --items takes the app's saved screen texts, each reading once however many files hold it, through the app's tracker
// and announcer in order. It counts the readings while an adorned item's quality awaits Slots: those of its page, and
// those of another page, with the first words of each so that they can be looked at; then how each such item ended.
// --record takes what tools/ocr.swift --boxes printed. For each picture of the record it prints the headings, where the
// lowest row stands, and whether that is the record's end.

import Foundation

extension Bundle { static var module: Bundle { .main } }
private struct File: Decodable { let items: [CatalogItem] }

@main
struct ScrollPages {
    static func main() throws {
        let args = Array(CommandLine.arguments.dropFirst())
        guard args.count >= 3, ["--items", "--record"].contains(args[1]) else {
            let help = args.contains("-h") || args.contains("--help")
            print("usage: scroll_pages ITEMS.JSON --items SCREEN.TXT... | --record BOXES.TXT...")
            exit(help ? 0 : 2)
        }
        let texts = try args.dropFirst(2).map { try String(decoding: Data(contentsOf: URL(fileURLWithPath: $0)), as: UTF8.self) }
        if args[1] == "--record" { record(texts) } else { items(texts, catalog: Catalog(items: try JSONDecoder().decode(File.self, from: Data(contentsOf: URL(fileURLWithPath: args[0]))).items)) }
    }

    private static func items(_ texts: [String], catalog: Catalog) {
        var told = Set<Substring>(), tracker = Tracker(), announcer = Announcer()
        var (waits, readings, on, ended) = (false, 0, 0, [String: Int]())
        var off: [(place: Substring, text: String)] = []
        for line in texts.flatMap({ $0.split(separator: "\n") }) {
            guard line.contains(" tick "), let start = line.range(of: "]: "), told.insert(line).inserted else { continue }
            if line.contains(" tick 1 ") { (tracker, announcer, waits) = (Tracker(), Announcer(), false) }
            readings += 1
            let all = line[start.upperBound...].components(separatedBy: " | ")
            let lines = all.map { $0.hasPrefix("~") ? String($0.dropFirst()) : $0 }
            let reading = tracker.read(lines: lines, whole: all.filter { !$0.hasPrefix("~") }, catalog: catalog)
            _ = announcer.take(reading, items: tracker.items, template: NameTemplate.standard)
            if waits {
                if reading.onPage { on += 1 } else { off.append((line.prefix(28), lines.prefix(7).joined(separator: " | "))) }
            }
            let now = announcer.outcome == .scroll && reading.adorned
            if waits, !now { ended["\(announcer.outcome.map { "\($0)" } ?? "none")", default: 0] += 1 }
            waits = now
        }
        print("\(readings) readings; while an adorned item awaits Slots: \(on) of its page, \(off.count) of another")
        print("ended as: \(ended.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
        for other in off { print("  \(other.place): \(other.text)") }
    }

    private static func record(_ texts: [String]) {
        for block in texts.flatMap({ $0.components(separatedBy: "== ").dropFirst() }) {
            let lines = block.split(separator: "\n")
            let rows: [(left: Double, right: Double, y: Double, text: String)] = lines.dropFirst().compactMap { line in
                let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
                guard parts.count == 4, let y = Double(parts[0]), let left = Double(parts[1]), let right = Double(parts[2]) else { return nil }
                return (left, right, y, parts[3].trimmingCharacters(in: .whitespaces))
            }
            let screen = PlayerScreen(rows: rows)
            guard !screen.stats.isEmpty else { continue }
            print("\(lines[0].split(separator: "/").suffix(2).joined(separator: "/")): \(screen.stats.count) values, \(screen.sections.sorted().joined(separator: " ")), lowest row \(screen.lowest.map { String(format: "%.3f", $0) } ?? "-")\(screen.reachesEnd ? ", end" : "")")
        }
    }
}
