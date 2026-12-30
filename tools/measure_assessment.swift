// Runs the assessment formula forwards, quality and level in and stats out, against item screens the app has read.
//
//   tools/measure_assessment.sh FOLDER_OR_FILE...   (builds this and reads new images first)
//
// The files are the app's diagnostic logs, or what `swift tools/ocr.swift IMAGES` prints. Each different item screen of
// a catalogue item gives one block. "quality" is from the game's rating (an independent appraisal) or else from the
// stats themselves, which makes the difference of the stats that decided it zero by construction: only rated items,
// and dexterity and crit (which decide nothing), test the formula. "diff" is formula minus screen. "scaled" is what
// dexterity and crit would be if quality moved them like the rest. The two ends are 200 % and 70 %, the lowest
// quality YACO names. The summary counts which way of rounding
// gives the screens, the stats that agree, and then, stat by stat, the screens at another quality
// than 100 % (or a forged level) where the stat tells scaled from unscaled. An adorned item's stats include what the
// adornments add. "assessed" is what the app's assessment says of the screen, for comparing two builds.

import Foundation

// The package gives the catalogue its bundle; compiled by hand there is none, and the path is given instead.
extension Bundle { static var module: Bundle { .main } }

struct File: Decodable { let items: [CatalogItem] }
@main struct MeasureAssessment {
    static func main() throws {
        let paths = Array(CommandLine.arguments.dropFirst())
        let catalog = Catalog(items: try JSONDecoder().decode(File.self, from: Data(contentsOf: URL(fileURLWithPath: paths[0]))).items)

        var seen = Set<String>()
        var tally: [String: (same: Int, all: Int)] = [:]
        var apart: [String: (scaled: Int, unscaled: Int, neither: Int)] = [:]
        var screens = 0, unknown = 0, noQuality = 0
        // How the game rounds, where the product is not whole.
        let roundings: [(name: String, rule: FloatingPointRoundingRule)] = [("up", .up), ("down", .down), ("nearest", .toNearestOrAwayFromZero)]
        var rounded = [0, 0, 0], notWhole = 0

        for path in paths.dropFirst() {
            for text in try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n") {
                guard let start = text.range(of: "ms: ") ?? (text.hasPrefix("all: ") ? text.range(of: "all: ") : nil) else { continue }
                var lines = text[start.upperBound...].components(separatedBy: " | ")
                // A screenshot scrolled a little has lost "Inventory", which the app asks for: put it back to measure it.
                var headless = false
                if !lines.contains("Inventory"), lines.contains(where: { $0.hasPrefix("STATS") }),
                   let at = lines.firstIndex(where: { $0.hasPrefix("Level ") || $0.hasPrefix("Rating") }), at > 0 {
                    lines = [lines[at - 1], "Inventory"] + lines[(at - 1)...]
                    headless = true
                }
                guard let screen = ItemScreen(lines: lines),
                      seen.insert("\(screen.displayName) \(screen.level) \(screen.stats.sorted { $0.key < $1.key }) \(screen.rating ?? -1)").inserted
                else { continue }
                if headless, catalog.matches(name: screen.name).isEmpty { continue }  // a scrolled screen with no name over "Level"
                screens += 1
                guard let scan = Scan(screen: screen, catalog: catalog), !scan.item.id.isEmpty else { unknown += 1; continue }
                let item = scan.item
                print("assessed \(screen.displayName) | \(scan.result.quality) \(scan.result.range) exact \(scan.result.exact)\(headless ? ", header put back" : "")")
                let forge = Assessment.forgeBonus(level: screen.level, celestial: item.celestial)
                let rated = screen.rating.map { Int(($0 * 2).rounded()) - forge }
                guard let quality = rated ?? (scan.result.exact ? scan.result.quality : nil) else {
                    print("\(screen.displayName) | level \(screen.level) | no quality from stats or rating")
                    noQuality += 1
                    continue
                }
                // The number of adornments worn, from "Slots 1/4".
                let slots = lines.first { $0.hasPrefix("Slots ") }.flatMap { Int($0.dropFirst(6).prefix { $0.isNumber }) }
                let adorned = slots ?? 0 > 0 || lines.contains { $0.hasPrefix("ADORN") }
                let group = "\(rated == nil ? "fitted" : "rated")\(adorned ? " adorned" : slots == nil ? " slots unread" : "")\(screen.level > 10 ? " forged" : "")"
                // An unknown scaling is settled by whichever gives more of the stats.
                let scaling = (item.boss == 0 && !item.celestial ? [false, true] : [item.boss > 0]).max { a, b in
                    agreeing(a) < agreeing(b)
                }!
                func forward(_ key: String, _ quality: Int, _ boss: Bool) -> Int {
                    Assessment.value(of: key, base: item.stats[key] ?? 0, level: screen.level, quality: quality, bossScaling: boss, celestial: item.celestial)
                }
                func agreeing(_ boss: Bool) -> Int { screen.stats.filter { forward($0.key, quality, boss) == $0.value }.count }
                if !adorned {
                    // The grown base times the quality, not yet divided by 100.
                    func product(_ key: String, _ quality: Int) -> Int {
                        let base = item.stats[key] ?? 0
                        let grown = base + (screen.level == 1 ? 0 : screen.level * Assessment.levelIncrement(base: base, bossScaling: scaling))
                        return grown * (quality + forge)
                    }
                    let scaled = screen.stats.filter { $0.key != "crit" && $0.key != "dexterity" && item.stats[$0.key] ?? 0 != 0 }
                    for (key, read) in scaled where rated != nil && product(key, quality) % 100 != 0 {
                        notWhole += 1
                        for (i, r) in roundings.enumerated() where Int((Double(product(key, quality)) / 100).rounded(r.rule)) == read { rounded[i] += 1 }
                    }
                }
                print("\(screen.displayName) | level \(screen.level) | quality \(quality) (\(group)) | boss \(item.boss)\(item.celestial ? " celestial" : "")")
                for key in Set(screen.stats.keys).union(item.stats.keys).sorted() {
                    let base = item.stats[key] ?? 0
                    let read = screen.stats[key]
                    let formula = forward(key, quality, scaling)
                    var line = "    \(key): base \(base), read \(read.map(String.init) ?? "-"), formula \(formula)"
                    if let read {
                        line += ", diff \(formula - read)"
                        let stat = key == "crit" || key == "dexterity" ? key : "quality stats"
                        tally["\(group): \(stat)", default: (0, 0)].same += formula == read ? 1 : 0
                        tally["\(group): \(stat)", default: (0, 0)].all += 1
                        let scaled = Assessment.stat(base: base, level: screen.level, quality: quality, bossScaling: scaling, celestial: item.celestial)
                        let unscaled = key == "crit" ? base : base + (screen.level == 1 ? 0 : screen.level * Assessment.levelIncrement(base: base, bossScaling: scaling))
                        if stat == key { line += ", scaled \(scaled)" }
                        if base != 0, scaled != unscaled, !group.contains("adorned") {
                            apart[key, default: (0, 0, 0)].scaled += read == scaled ? 1 : 0
                            apart[key, default: (0, 0, 0)].unscaled += read == unscaled ? 1 : 0
                            apart[key, default: (0, 0, 0)].neither += read != scaled && read != unscaled ? 1 : 0
                        }
                    }
                    print(line + " | at 200: \(forward(key, 200, scaling)), at 70: \(forward(key, 70, scaling))")
                }
            }
        }
        print("\nitem screens \(screens), not in the catalogue \(unknown), no quality \(noQuality)")
        for (name, count) in tally.sorted(by: { $0.key < $1.key }) { print("\(name): \(count.same) of \(count.all) the same") }
        print("rounding, rated and not adorned, \(notWhole) stats with a product not whole: " + zip(roundings, rounded).map { "\($0.0.name) \($0.1)" }.joined(separator: ", "))
        for (key, n) in apart.sorted(by: { $0.key < $1.key }) { print("\(key): \(n.scaled) read as scaled, \(n.unscaled) as unscaled, \(n.neither) neither") }
    }
}
