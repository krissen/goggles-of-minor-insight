// The measuring part of tools/measure_assess.py, which builds it with the package's sources and says what it prints.

import Foundation

// The package gives the catalog its bundle; compiled by hand there is none, and the path is given instead.
extension Bundle { static var module: Bundle { .main } }

/// One item as the Tracker ended with it.
struct Seen {
    let source: String
    let screen: ItemScreen
    let scan: Scan?
    let adornments: Adornments
    /// "Slots 1/4" says an adornment is worn, so the plain stats are not the item's own.
    let worn: Bool
}

func catalog(_ items: [[String: Any]], boss: (Int) -> Int) throws -> Catalog {
    let changed = items.map { item in item.merging(["boss": boss(item["boss"] as? Int ?? 0)]) { $1 } }
    return Catalog(items: try JSONDecoder().decode([CatalogItem].self, from: JSONSerialization.data(withJSONObject: changed)))
}

/// Every item of every source, keyed by the source and the Tracker's count, so that two runs line up.
func run(_ sources: [(String, [String])], _ catalog: Catalog, hideRating: Bool) -> [String: Seen] {
    var seen: [String: Seen] = [:]
    for (number, (source, frames)) in sources.enumerated() {
        var tracker = Tracker(), worn = false
        for frame in frames {
            var parts = frame.components(separatedBy: " | ")
            if hideRating { parts = parts.map { $0.replacingOccurrences(of: "Rating: ", with: "Rated ") } }
            let lines = parts.map { $0.hasPrefix("~") ? String($0.dropFirst()) : $0 }
            let before = tracker.items
            let reading = tracker.read(lines: lines, whole: parts.filter { !$0.hasPrefix("~") }, catalog: catalog)
            if tracker.items != before { worn = false }
            worn = worn || lines.contains { $0.range(of: #"^Slots [1-9]"#, options: .regularExpression) != nil }
            guard let held = tracker.held, reading.screen != nil || reading.scan != nil else { continue }
            let key = "\(number).\(tracker.items)"
            seen[key] = Seen(source: source, screen: held, scan: reading.scan ?? seen[key]?.scan, adornments: tracker.adornments, worn: worn)
        }
    }
    return seen
}

func said(_ scan: Scan?) -> String {
    guard let scan else { return "nothing" }
    let r = scan.result
    return r.exact ? (r.range.count == 1 ? "\(r.quality)" : "\(r.range.lowerBound)-\(r.range.upperBound)") : "?"
}

/// The same item read twice, in one source or in several, is one row.
func identity(_ s: Seen) -> String { "\(s.screen.displayName) L\(s.screen.level) \(s.screen.stats.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))\(s.screen.rating.map { " rating \($0)" } ?? "")" }

func truth(_ s: Seen, _ catalog: Catalog) -> Int? {
    let celestial = catalog.matches(name: s.screen.name).first?.celestial ?? (s.screen.level > 13)
    // As the app: a rating that gives a quality outside the class the game shows is a misread.
    return s.screen.rating.map { Int(($0 * 2).rounded()) - Assessment.forgeBonus(level: s.screen.level, celestial: celestial) }
        .flatMap { s.screen.qualityClass.contains($0) ? $0 : nil }
}

/// An item's screen without its rating, to find the same item in a run that hid the ratings.
func unrated(_ s: Seen) -> String { "\(s.source) \(s.screen.displayName) \(s.screen.level) \(s.screen.stats.sorted { $0.key < $1.key })" }

@main struct MeasureAssess {
    static func main() throws {
        let paths = CommandLine.arguments
        let file = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: paths[1]))) as! [String: Any]
        let items = file["items"] as! [[String: Any]]
        var sources: [(String, [String])] = []
        for line in try String(contentsOfFile: paths[2], encoding: .utf8).split(separator: "\n") {
            if line.hasPrefix("=== ") { sources.append((String(line.dropFirst(4)), [])) } else { sources[sources.count - 1].1.append(String(line)) }
        }
        let today = try catalog(items) { $0 }, both = try catalog(items) { _ in 0 }, other = try catalog(items) { -$0 }
        for hidden in [false, true] { scaling(sources, today: today, both: both, other: other, hidden: hidden) }
        bands(run(sources, today, hideRating: false), today)
        separators(sources)
    }

    static func scaling(_ sources: [(String, [String])], today: Catalog, both: Catalog, other: Catalog, hidden: Bool) {
        let now = run(sources, today, hideRating: hidden), b = run(sources, both, hideRating: hidden), o = run(sources, other, hideRating: hidden)
        let shown = hidden ? run(sources, today, hideRating: false) : now
        var ratings: [String: Int] = [:]
        for s in shown.values { if let quality = truth(s, today) { ratings[unrated(s)] = quality } }
        var rows: [String: (now: Seen, both: Scan?, fallback: Scan?, truth: Int?)] = [:]
        for (key, s) in now {
            let answer = ratings[unrated(s)]
            if hidden, answer == nil { continue }
            let fallback = s.scan?.result.exact == true ? s.scan : (o[key]?.scan?.result.exact == true ? o[key]?.scan : s.scan)
            // The fullest look at an item wins: the one with an answer.
            if let old = rows[identity(s)], old.now.scan?.result.exact == true { continue }
            rows[identity(s)] = (s, b[key]?.scan, fallback, answer)
        }
        let known = rows.values.filter { today.matches(name: $0.now.screen.name).isEmpty == false }
        print("\n## scaling, rating \(hidden ? "hidden (rated items only)" : "as read")")
        print("items \(rows.count), in the catalog \(known.count)")
        for (name, pick) in [("today", { (r: (now: Seen, both: Scan?, fallback: Scan?, truth: Int?)) in r.now.scan }),
                             ("both always", { $0.both }), ("other only if catalog fails", { $0.fallback })] {
            let exact = known.filter { pick($0)?.result.exact == true }
            let rated = exact.filter { $0.truth != nil }
            let right = rated.filter { pick($0)!.result.range.contains($0.truth!) }
            print("\(name): one answer for \(exact.count); of those rated \(rated.count), holding the rating's quality \(right.count), not \(rated.count - right.count)")
        }
        for (key, r) in rows.sorted(by: { $0.key < $1.key }) where hidden && r.now.scan?.result.exact == true && !r.now.scan!.result.range.contains(r.truth!) {
            print("  stats and rating part: \(key) | stats \(said(r.now.scan)) | rating \(r.truth!)\(r.now.worn ? " | adornment worn" : "") | \(r.now.source)")
        }
        print("changed (item | today | both always | fallback | rating's quality | source)")
        for (key, r) in rows.sorted(by: { $0.key < $1.key }) where said(r.now.scan) != said(r.both) || said(r.now.scan) != said(r.fallback) {
            let boss = today.matches(name: r.now.screen.name).first.map { "boss \($0.boss)" } ?? "not in catalog"
            print("\(key) [\(boss)\(r.now.worn ? ", adornment worn" : "")] | \(said(r.now.scan)) | \(said(r.both)) | \(said(r.fallback)) | \(r.truth.map(String.init) ?? "-") | \(r.now.source)")
        }
    }

    static func bands(_ seen: [String: Seen], _ catalog: Catalog) {
        let theirs = ["broken": 70...89, "poor": 90...100, "superior": 101...120, "famed": 121...140, "legendary": 141...170, "ornate": 171...200]
        var rows: [String: String] = [:]
        for s in seen.values {
            guard let word = s.screen.qualityWord, let their = theirs[word] else { continue }
            let ours = s.screen.qualityClass
            // Before the app narrows to the band: every item of the name and every scaling it allows.
            var spans: [ClosedRange<Int>] = []
            if !s.worn && s.adornments.isEmpty && s.screen.levelCertain {
                for item in catalog.matches(name: s.screen.name) {
                    for boss in item.celestial ? [false] : item.boss == 0 ? [false, true] : [item.boss > 0] {
                        if let r = Assessment.quality(stats: s.screen.stats, baseStats: item.stats, level: s.screen.level, bossScaling: boss, celestial: item.celestial), r.exact {
                            spans.append(r.range)
                        }
                    }
                }
            }
            let rated = truth(s, catalog)
            let span = rated.map { $0...$0 } ?? (spans.isEmpty ? nil : spans.map(\.lowerBound).min()!...spans.map(\.upperBound).max()!)
            // Above the cap the stats are an adorned or invented item's and say nothing about a band.
            guard let span, span.lowerBound <= ItemScreen.qualityCap else { continue }
            func place(_ band: ClosedRange<Int>) -> String { band.contains(span.lowerBound) && band.contains(span.upperBound) ? "in" : band.overlaps(span) ? "partly" : "OUT" }
            rows[identity(s)] = "\(word) | \(span.lowerBound)-\(span.upperBound) (\(rated != nil ? "rating" : "stats")) | \(place(ours)) | \(place(their)) | \(s.screen.displayName) L\(s.screen.level) | \(s.source)"
        }
        print("\n## bands (word | quality | our band | theirs | item | source)")
        for row in rows.values.sorted() { print(row) }
    }

    static func separators(_ sources: [(String, [String])]) {
        let rule = try! NSRegularExpression(pattern: "(?<=\\d)[ \u{00A0}\u{202F},.'’](?=\\d{3}(?!\\d))")
        func ruled(_ s: String) -> String { rule.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "") }
        func read(_ text: String) -> String {
            if text.hasPrefix("Rating") {
                let screen = ItemScreen(lines: ["X", "Inventory", "X", text, "STATS", "DETAILS"])
                return screen?.rating.map { "\($0)" } ?? "nothing"
            }
            let stats = ItemScreen.statBlock(["STATS", text]) ?? [:]
            return stats.isEmpty ? "nothing" : stats.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
        }
        print("\n## separators (text | read today | read with the rule)")
        for text in ["Att: 1654", "Att: 1 654", "Att: 1\u{202F}654", "Att: 1\u{00A0}654", "Att: 1,654", "Att: 1.654", "Att: 1'654", "Att: 1’654",
                     "Att: -1 634", "HP: 12 345 678", "Att: 1,654 (+1,366) Mag: 2.052", "Crit: 24% (+23)", "Ward: 202% (+182)", "Ward: 1,5%",
                     "Att: 329, 316", "Rating: 99.0/100", "Rating: 99,0/100", "Rating: 100/100"] {
            let name = text.replacingOccurrences(of: "\u{202F}", with: "<narrow nbsp>").replacingOccurrences(of: "\u{00A0}", with: "<nbsp>")
            print("\(name) | \(read(text)) | \(read(ruled(text)))")
        }
        var found: [String: Set<String>] = [:], differ = Set<String>()
        for line in sources.flatMap(\.1).flatMap({ $0.components(separatedBy: " | ") }) where line.range(of: #"(Att|Mag|Def|Res|Dex|Ward|Crit|HP|Mana|Foresight|Rating):"#, options: .regularExpression) != nil {
            for (name, pattern) in [("space", #"\d \d{3}(?!\d)"#), ("narrow or no-break space", "\\d[\u{00A0}\u{202F}]\\d{3}(?!\\d)"), ("comma", #"\d,\d{3}(?!\d)"#),
                                    ("full stop", #"\d\.\d{3}(?!\d)"#), ("apostrophe", #"\d['’]\d{3}(?!\d)"#)] where line.range(of: pattern, options: .regularExpression) != nil {
                found[name, default: []].insert(line)
            }
            if read(line) != read(ruled(line)) { differ.insert("\(line) | \(read(line)) | \(read(ruled(line)))") }
        }
        print("\nin the sources, distinct stat or rating lines: " + (found.isEmpty ? "none with a separator" : found.map { "\($0.key) \($0.value.count)" }.sorted().joined(separator: ", ")))
        for (name, lines) in found where name != "space" { for line in lines.sorted() { print("  \(name): \(line)") } }
        print("lines the rule reads differently: \(differ.count)")
        for line in differ.sorted().prefix(40) { print("  \(line)") }
    }
}
