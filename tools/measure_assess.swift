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

/// The quality the game's rating gives, whatever our bands say: what the bands are tested against.
func rated(_ s: Seen, _ catalog: Catalog) -> Int? {
    let celestial = catalog.matches(name: s.screen.name).first?.celestial ?? (s.screen.level > 13)
    return s.screen.rating.map { Int(($0 * 2).rounded()) - Assessment.forgeBonus(level: s.screen.level, celestial: celestial) }
}

/// The rating as the app takes it, for the runs that measure what the app would answer: one that gives a quality
/// outside the class the game shows is a misread there. What this leaves out is listed in the output.
func truth(_ s: Seen, _ catalog: Catalog) -> Int? {
    rated(s, catalog).flatMap { s.screen.qualityClass.contains($0) ? $0 : nil }
}

/// A heading with the number of entries, and every entry: nothing is left out without a word.
func list(_ heading: String, _ entries: Set<String>) {
    print("\(heading): \(entries.count)")
    for entry in entries.sorted() { print("  \(entry)") }
}

/// The band table, and the items that could not be compared with a band, each with the reason.
func bandTable(_ seen: [String: Seen], _ catalog: Catalog) -> (rows: [String], left: Set<String>) {
    let theirs = ["broken": 70...89, "poor": 90...100, "superior": 101...120, "famed": 121...140, "legendary": 141...170, "ornate": 171...200]
    var rows: [String: String] = [:], left: [String: String] = [:], compared = Set<String>()
    for (_, s) in seen.sorted(by: { $0.key < $1.key }) {
        // A plain name at level 10 or below is a band of ours too (100). The forge words name a level, not a band.
        guard let word = s.screen.qualityWord ?? (s.screen.level <= 10 ? "plain" : nil),
              word == "plain" || theirs[word] != nil else { continue }
        // Before the app narrows to the band: every item of the name and every scaling it allows.
        let matches = catalog.matches(name: s.screen.name)
        let own = !s.worn && s.adornments.isEmpty && s.screen.levelCertain
        var spans: [ClosedRange<Int>] = []
        for item in own ? matches : [] {
            for boss in item.celestial ? [false] : item.boss == 0 ? [false, true] : [item.boss > 0] {
                if let r = Assessment.quality(stats: s.screen.stats, baseStats: item.stats, level: s.screen.level, bossScaling: boss, celestial: item.celestial), r.exact {
                    spans.append(r.range)
                }
            }
        }
        let stats = spans.isEmpty ? nil : spans.map(\.lowerBound).min()!...spans.map(\.upperBound).max()!
        // The forge bonus in a rating depends on the level, so an uncertain level leaves the rating unusable too.
        let rating = s.screen.levelCertain ? rated(s, catalog) : nil
        let span = rating.map { $0...$0 } ?? stats.flatMap { $0.lowerBound <= ItemScreen.qualityCap ? $0 : nil }
        let item = "\(s.screen.displayName) L\(s.screen.level)"
        guard let span else {
            let why = !s.screen.levelCertain ? "level uncertain" : s.worn || !s.adornments.isEmpty ? "adorned" : matches.isEmpty ? "not in the catalog"
                : stats == nil ? "stats give no one quality" : "stats above the cap"
            left[identity(s)] = "\(item) | \(why)\(s.screen.rating.map { " | rating \($0)" } ?? "") | \(s.source)"
            continue
        }
        compared.insert(identity(s))
        func place(_ band: ClosedRange<Int>) -> String { band.contains(span.lowerBound) && band.contains(span.upperBound) ? "in" : band.overlaps(span) ? "partly" : "OUT" }
        let other = rating.flatMap { quality in stats.flatMap { $0.contains(quality) ? nil : " | stats say \($0.lowerBound)-\($0.upperBound)" } } ?? ""
        let row = "\(word) | \(span.lowerBound)-\(span.upperBound) (\(rating != nil ? "rating" : "stats")) | \(place(s.screen.qualityClass)) | \(theirs[word].map(place) ?? "-") | \(item)\(other)"
        rows[row] = rows[row] ?? s.source
    }
    return (rows.map { "\($0.key) | \($0.value)" }.sorted(), Set(left.filter { !compared.contains($0.key) }.values))
}

/// Run every time: a rating outside our band must reach the table. The case is invented.
func selfCheck(_ catalog: Catalog) {
    let frame = "Legendary Test Charm | Inventory | Legendary Test Charm | Rating: 85.0/100 | STATS | DETAILS"
    let rows = bandTable(run([("self-check", [frame])], catalog, hideRating: false), catalog).rows
    precondition(rows == ["legendary | 170-170 (rating) | OUT | in | Legendary Test Charm L1 | self-check"], "self-check: \(rows)")
}

/// The item without its rating and its source: a rating read on any look at it is the item's, and a run that
/// hid the ratings finds it too. The Tracker's count shifts when ratings are hidden and cannot be used for this.
func unrated(_ s: Seen) -> String { "\(s.screen.displayName) L\(s.screen.level) \(s.screen.stats.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))" }

@main struct MeasureAssess {
    static func main() throws {
        let paths = CommandLine.arguments
        let file = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: paths[1]))) as! [String: Any]
        let items = file["items"] as! [[String: Any]]
        var sources: [(String, [String])] = []
        var notices: [String: [(title: String, body: String)]] = [:]
        for line in try String(contentsOfFile: paths[2], encoding: .utf8).split(separator: "\n") {
            if line.hasPrefix("+++ ") {
                let parts = line.dropFirst(4).components(separatedBy: " | ")
                notices[sources[sources.count - 1].0, default: []].append((parts[0], parts.dropFirst().joined(separator: " | ").replacingOccurrences(of: " / ", with: " ")))
            } else if line.hasPrefix("=== ") { sources.append((String(line.dropFirst(4)), [])) } else { sources[sources.count - 1].1.append(String(line)) }
        }
        let today = try catalog(items) { $0 }, both = try catalog(items) { _ in 0 }, other = try catalog(items) { -$0 }
        selfCheck(today)
        if paths.count > 3 { return paths[3] == "--adornments" ? adornments(sources, today) : names(sources, notices: notices, today) }
        for hidden in [false, true] { scaling(sources, today: today, both: both, other: other, hidden: hidden) }
        bands(run(sources, today, hideRating: false), today)
        separators(sources)
        header(sources, notices: notices)
    }

    /// --adornments: every item whose Slots were read, with what it was told to wear.
    static func adornments(_ sources: [(String, [String])], _ catalog: Catalog) {
        var rows: [String: String] = [:]
        for (source, frames) in sources {
            var tracker = Tracker(), announcer = Announcer()
            for frame in frames {
                let parts = frame.components(separatedBy: " | ")
                let reading = tracker.read(lines: parts.map { $0.hasPrefix("~") ? String($0.dropFirst()) : $0 },
                                           whole: parts.filter { !$0.hasPrefix("~") }, catalog: catalog)
                let notice = announcer.take(reading, items: tracker.items, template: NameTemplate.standard)
                guard reading.slotsRead, let scan = reading.scan, let wearing = scan.wearing else { continue }
                let slot = catalog.matches(name: scan.item.name).first?.place ?? "?"
                let named = wearing.worn.map { "\($0.count) \($0.quality.map { $0 + " " } ?? "")\($0.name)" }.joined(separator: ", ")
                let told = wearing.qualityLines.joined(separator: " ")
                rows["\(source) | \(scan.screen.displayName) L\(scan.screen.level)"] = "slot \(slot) | slots \(tracker.adornments.used ?? -1), unread \(wearing.unread) | named: \(named) | told: \(told) | quality \(said(scan)) | notice \(notice != nil || !told.isEmpty ? "yes" : "NO")"
            }
        }
        print("items with Slots read: \(rows.count)")
        for (key, row) in rows.sorted(by: { $0.key < $1.key }) { print("\(key) | \(row)") }
    }

    /// --names: every name read on an item page, as built, and in how many frames, so that two versions of the parser
    /// can be compared; then the names the catalog lacks, with those one letter from a name it has.
    static func names(_ sources: [(String, [String])], notices: [String: [(title: String, body: String)]], _ catalog: Catalog) {
        var read: [String: Int] = [:], unlisted: [String: (frames: Int, near: String)] = [:], near: [String: String] = [:]
        var (pages, unread) = (0, 0)
        for (source, frames) in sources {
            var sent = OwnNotices()
            for notice in notices[source] ?? [] { sent.add(title: notice.title, body: notice.body) }
            for frame in frames {
                let lines = frame.components(separatedBy: " | ").map { $0.hasPrefix("~") ? String($0.dropFirst()) : $0 }
                guard ItemScreen.statBlock(lines) != nil, !ItemScreen.isRenaming(lines) else { continue }
                pages += 1
                let rows = lines.enumerated().map { (y: 0.04 + 0.031 * Double($0.offset), text: $0.element) }
                let end = sent.reach(rows)
                let below = end.map { end in rows.filter { $0.y >= end }.map(\.text) } ?? lines
                guard let screen = ItemScreen(lines: below, underNotice: end != nil) else {
                    unread += 1
                    continue
                }
                read["\(screen.displayName) | \(source)", default: 0] += 1
                guard !screen.random, catalog.matches(name: screen.name).isEmpty else { continue }
                if near[screen.name] == nil {
                    let words = screen.name.lowercased().split(separator: " ")
                    let tails = words.indices.prefix { $0 == 0 || Elements.words.contains(String(words[$0 - 1])) }.map { words[$0...].joined(separator: " ") }
                    near[screen.name] = catalog.items.first { item in tails.contains { ItemScreen.oneApart($0, item.name.lowercased()) } }?.name ?? ""
                }
                unlisted[screen.displayName, default: (0, near[screen.name]!)].frames += 1
            }
        }
        print("frames with stats \(pages): name read \(pages - unread), not read \(unread)")
        for (name, count) in read.sorted(by: { $0.key < $1.key }) { print("name: \(name) x\(count)") }
        print("names not in the catalog: \(unlisted.count)")
        for (name, it) in unlisted.sorted(by: { $0.key < $1.key }) { print("  \(name) x\(it.frames)\(it.near.isEmpty ? "" : " | one letter from \(it.near)")") }
    }

    /// What it takes to read a screen as an item's, on the same frames: "header" asks for "Inventory" under the
    /// name, "toast" also reads the name under the picture where a toast covers that (as built), and "name only"
    /// would take any line above STATS that looks like an item's name, with no header and no toast. The truth for
    /// a frame is what "header" reads on a frame of the same source with the same stats.
    static func header(_ sources: [(String, [String])], notices: [String: [(title: String, body: String)]]) {
        let frames = sources.map { source, frames in
            (source, frames.map { $0.components(separatedBy: " | ").map { $0.hasPrefix("~") ? String($0.dropFirst()) : $0 } })
        }
        func key(_ lines: [String]) -> String { (ItemScreen.statBlock(lines) ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ") }
        func strict(_ lines: [String]) -> ItemScreen? {
            guard let at = lines.firstIndex(of: "Inventory"), at > 0, !lines[at - 1].contains("ed: ") else { return nil }
            return ItemScreen(lines: lines)
        }
        // A made-up toast in front of each line in turn asks the package's own rule about that line.
        func nameOnly(_ lines: [String]) -> ItemScreen? {
            ItemScreen(lines: lines) ?? lines.indices.lazy.prefix { !lines[$0].hasPrefix("STATS") }
                .compactMap { ItemScreen(lines: ["Renamed: x"] + lines[$0...].filter { $0 != "Inventory" }) }.first
        }
        // "toast" is the rule without the app's own notices, "own notice" as built.
        // The lines of a log have no places: they are given those of lines of text under each other.
        var sent = OwnNotices()
        func built(_ lines: [String]) -> ItemScreen? {
            let rows = lines.enumerated().map { (y: 0.04 + 0.031 * Double($0.offset), text: $0.element) }
            guard let end = sent.reach(rows) else { return ItemScreen(lines: lines) }
            return ItemScreen(lines: rows.filter { $0.y >= end }.map(\.text), underNotice: true)
        }
        let rules: [(String, ([String]) -> ItemScreen?)] = [("header", strict), ("toast", { ItemScreen(lines: $0) }),
                                                            ("own notice", built), ("name only", nameOnly)]
        print("header rule, \(frames.reduce(0) { $0 + $1.1.count }) frames")
        for (rule, read) in rules {
            var (count, right, missed) = (0, 0, 0)
            var wrong: [String: Int] = [:], unchecked: [String: Int] = [:]
            for (source, frames) in frames {
                sent = OwnNotices()
                for notice in notices[source] ?? [] { sent.add(title: notice.title, body: notice.body) }
                var truth: [String: Set<String>] = [:]
                for lines in frames where !key(lines).isEmpty {
                    if let screen = strict(lines) { truth[key(lines), default: []].insert(screen.displayName) }
                }
                for lines in frames {
                    let known = truth[key(lines)]
                    guard let screen = read(lines) else {
                        if known != nil, !ItemScreen.isRenaming(lines) { missed += 1 }
                        continue
                    }
                    count += 1
                    if strict(lines) != nil { continue }
                    guard let known else {
                        unchecked[screen.displayName, default: 0] += 1
                        continue
                    }
                    if known.contains(screen.displayName) { right += 1 } else { wrong["\(screen.displayName) for \(known.sorted().joined(separator: " or ")) | \(source)", default: 0] += 1 }
                }
            }
            print("  \(rule): \(count) read; beyond the header rule \(right) confirmed, \(wrong.values.reduce(0, +)) wrong, \(unchecked.values.reduce(0, +)) with no frame to check them by; \(missed) frames with a known item's stats not read")
            for (line, count) in wrong.sorted(by: { $0.key < $1.key }) { print("    wrong: \(line) x\(count)") }
            for (name, count) in unchecked.sorted(by: { $0.key < $1.key }) { print("    unchecked: \(name) x\(count)") }
        }
    }

    static func scaling(_ sources: [(String, [String])], today: Catalog, both: Catalog, other: Catalog, hidden: Bool) {
        let now = run(sources, today, hideRating: hidden), b = run(sources, both, hideRating: hidden), o = run(sources, other, hideRating: hidden)
        let shown = hidden ? run(sources, today, hideRating: false) : now
        var ratings: [String: Int] = [:], rejected = Set<String>(), differing = Set<String>()
        // In the order of the keys, here and below: a dictionary's own order differs from run to run.
        for (_, s) in shown.sorted(by: { $0.key < $1.key }) {
            if let quality = truth(s, today) {
                if let other = ratings[unrated(s)], other != quality { differing.insert("\(unrated(s)) | \(other) and \(quality)") }
                ratings[unrated(s)] = quality
            } else if let quality = rated(s, today) {
                rejected.insert("\(s.screen.displayName) L\(s.screen.level) | rating gives \(quality) | \(s.source)")
            }
        }
        var rows: [String: (now: Seen, both: Scan?, fallback: Scan?, truth: Int?)] = [:]
        var replaced = Set<String>()
        for (key, s) in now.sorted(by: { $0.key < $1.key }) {
            let answer = ratings[unrated(s)]
            if hidden, answer == nil { continue }
            let fallback = s.scan?.result.exact == true ? s.scan : (o[key]?.scan?.result.exact == true ? o[key]?.scan : s.scan)
            // The fullest look at an item wins: the one with an answer.
            if let old = rows[unrated(s)] {
                let kept = old.now.scan?.result.exact == true
                if said(old.now.scan) != said(s.scan) { replaced.insert("\(unrated(s)) | kept \(said(kept ? old.now.scan : s.scan)), left out \(said(kept ? s.scan : old.now.scan)) | \(s.source)") }
                if kept { continue }
            }
            rows[unrated(s)] = (s, b[key]?.scan, fallback, answer)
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
        list("rated items whose rating the app's band rejects, so it is no answer here", rejected)
        list("rated items not in the catalog, not counted above", Set(rows.values.filter { $0.truth != nil && today.matches(name: $0.now.screen.name).isEmpty }.map { "\($0.now.screen.displayName) | \($0.now.source)" }))
        list("readings of one item with another answer, one kept", replaced)
        list("items whose readings have ratings that differ, one kept", differing)
        print("changed (item | today | both always | fallback | rating's quality | source)")
        for (key, r) in rows.sorted(by: { $0.key < $1.key }) where said(r.now.scan) != said(r.both) || said(r.now.scan) != said(r.fallback) {
            let boss = today.matches(name: r.now.screen.name).first.map { "boss \($0.boss)" } ?? "not in catalog"
            print("\(key) [\(boss)\(r.now.worn ? ", adornment worn" : "")] | \(said(r.now.scan)) | \(said(r.both)) | \(said(r.fallback)) | \(r.truth.map(String.init) ?? "-") | \(r.now.source)")
        }
    }

    static func bands(_ seen: [String: Seen], _ catalog: Catalog) {
        let table = bandTable(seen, catalog)
        print("\n## bands (word | quality | our band | theirs | item | source)")
        for row in table.rows { print(row) }
        list("\nnot compared with a band (item | why | source)", table.left)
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
        for line in differ.sorted() { print("  \(line)") }
    }
}
