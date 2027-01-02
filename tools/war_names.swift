// Measures how the players' names are read on the Kingdom War page, against the spellings in the rosters that
// the app has fetched: whether the two lists of a war agree, whether they pair the players in the same order,
// how many readings one player gets, and what rules for bringing the two lists into agreement would give.
// Each folder is one recording's frames, or the screenshots of one war. The app's own reading is compiled in:
//
//   swiftc -O -parse-as-library Sources/GogglesCore/War.swift tools/war_names.swift -o local/war_names
//   local/war_names wars.json local/war/ongoing local/war/shots
//
// wars.json is the app's saved file (or an export), which holds the rosters and the name of the own kingdom.
// Frames of a recording: ffmpeg -i recording.mp4 -vf fps=4 -q:v 2 local/war/ongoing/%03d.jpg
// The text read from a folder's pictures is kept in <folder>.rows.json; delete it to read them again.
//
// A reading is taken for the roster name nearest to it, if at most half of it differs. "Right" is the roster's
// spelling, to the letter. A player who is in no roster is given by eye, as own=Name or foe=Name before the
// folders: the name is then "right" in the count, while the rules still know only the rosters.
// The output names real players: keep it out of the repository.
//
// With --early, and no wars.json, it measures instead what holding back Defense pairs with no class would do,
// where names and classes stand on a card, and how many false pairs come of names taken out of Defense screens:
//
//   local/war_names --early [--list] local/war/ongoing local/war/paused
//
// With --screens it prints the pairs of each screen. Build it against two versions of War.swift and diff the outputs:
//
//   local/war_names --screens [--unknown] local/war/ongoing local/war/paused
//
// --reshape makes the pictures of another shape of screen, and --units measures in what unit the positions hold:
//
//   local/war_names --reshape 0.82 local/war/ongoing
//   local/war_names --units local/war/ongoing local/war/ongoing_s82
//
// --kingdoms measures, on diagnostics' screen.txt and saved wars.json, how often one capture reads the opposing
// kingdom in more than one way, which saved wars are doubles for it, and which different kingdoms each rule for
// "the same name" would take for one:
//
//   local/war_names --kingdoms $(find local -name screen.txt -o -name wars.json)
//   local/war_names --replay [--list] [--carried] local/war/ongoing local/war/ongoing_s82
//
// With --carried a screen without the tabs gets the tab seen last, as in the app.

// --duels measures how a page is told to be of a war already saved, by the duels it shows: each screen of a folder, read
// alone, and each run of 1 to 7 pairs of a saved war is held against every saved war of the same kingdom and of the
// others. A folder is given with the kingdom it is against, as saved wars name it:
//
//   local/war_names --duels $(find local -name wars.json) "EASTFOLD=local/war/ongoing"
//
// --doubles shows what joining the wars that a saved file holds twice makes of it; the file is not changed:
//
//   local/war_names --doubles $(find local -name wars.json)
//
// --tags lists the readings of names in saved wars that mending a misread bracket of a tag changes:
//
//   local/war_names --tags $(find local -name wars.json)
//
// --respell lists the names of saved wars that this version of War.swift chooses otherwise than they were saved, with
// how often each reading was seen; the files are not changed:
//
//   local/war_names --respell $(find local -name wars.json)
//
// --lone lists the pairs of saved wars that one list alone has, and which of them are no duel by War.misread; then how
// many real duels that rule would take, were their other half unread, and which players of one roster it takes for each other:
//
//   local/war_names --lone $(find local -name wars.json)
//
// --edge lists the pairs that a screen without the tabs gives only when the tab seen before is carried to it, with where
// they stand and whether they are duels of the whole recording. That is what War.pageTop is set by; build it against a
// War.swift with another limit to see what that lets in from above the list:
//
//   local/war_names --edge local/war/ongoing local/war/paused
//
// --signs measures what becomes of the signs in the names, "_" or "[" for one: each reading of a name is held against the
// spelling with the same letters in NAMES, a file with one name on a line, given by eye from the pictures. A line for each
// sign and place says how often it was read, dropped or read as another, and how often a sign was read that is not there.
// With --list every name's readings are listed, and without NAMES that is all. --reading reads the pictures another way
// and prints how long a picture takes: "uncorrected" without language correction, "words" with NAMES as custom words,
// "twice" from the picture at twice the size, "app" as the app does:
//
//   local/war_names --signs [--list] [--reading uncorrected] [NAMES.txt] local/signs/*(/)

import CoreImage
import Foundation
import ImageIO
import Vision

struct Seen: Codable { var x, y: Double; var text: String; var confidence: Float; var height: Double? }

/// A player's name in one list, in one folder.
struct Slot: Hashable { var player: String; var list: War.List }

/// The path to write to, as tools/guard_write.sh answers it; the run ends if it refuses.
func guarded(_ path: String) throws -> URL {
    let check = Process(), answer = Pipe()
    check.executableURL = URL(fileURLWithPath: "/bin/sh")
    check.arguments = [URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("guard_write.sh").path, path]
    check.standardOutput = answer
    try check.run()
    let printed = answer.fileHandleForReading.readDataToEndOfFile()
    check.waitUntilExit()
    if check.terminationStatus != 0 { exit(1) }
    return URL(fileURLWithPath: String(decoding: printed.dropLast(), as: UTF8.self))
}

// --strays tells how often a screen gives a pair that no name of finds its duel, where on the screen it stands and how sure
// Vision is of it, beside the real pairs. names.txt has the true names, one a line. It also reads each folder down and up,
// taking each picture or each third, sixth, tenth or twentieth, and prints the fewest real pairs, the most strays and how
// many topmost pairs were left out. Build it with War.cardBelow = 0 to see the same without that rule:
//
//   local/war_names --strays names.txt local/war/ongoing local/war/paused
//
@main struct WarNames {
    /// `way` is how the pictures are read when not as the app does, and is part of the cache's name.
    static func rows(in folder: String, way: String = "app", words: [String] = []) throws -> [[Seen]] {
        let cache = URL(fileURLWithPath: folder + (way == "app" ? "" : ".\(way)") + ".rows.json")
        if let data = try? Data(contentsOf: cache) { return try JSONDecoder().decode([[Seen]].self, from: data) }
        let names = try FileManager.default.contentsOfDirectory(atPath: folder).sorted().filter { $0.hasSuffix(".jpg") || $0.hasSuffix(".png") }
        let started = Date()
        let screens = names.map { name in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            if way == "uncorrected" { request.usesLanguageCorrection = false }
            if way == "words" { request.customWords = words }
            let url = URL(fileURLWithPath: "\(folder)/\(name)")
            let large = way == "twice" ? CIImage(contentsOf: url)?.applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": 2]) : nil
            do { try (large.map { VNImageRequestHandler(ciImage: $0) } ?? VNImageRequestHandler(url: url)).perform([request]) } catch { print("\(name): text not read: \(error)") }
            return (request.results ?? []).compactMap { result in
                result.topCandidates(1).first.map { Seen(x: result.boundingBox.midX, y: 1 - result.boundingBox.midY, text: $0.string, confidence: $0.confidence, height: result.boundingBox.height) }
            }
        }
        print("\(folder), read as \(way): \(names.count) pictures, \(Int(Date().timeIntervalSince(started) * 1000) / max(names.count, 1)) ms each")
        try JSONEncoder().encode(screens).write(to: guarded(cache.path))
        return screens
    }

    /// What stands before the first letter of a name, between each two, and after the last.
    static func gaps(_ name: String) -> [String] {
        name.reduce(into: [""]) { gaps, sign in
            if sign.isLetter || sign.isNumber { gaps.append("") } else { gaps[gaps.count - 1].append(sign) }
        }
    }

    static func respell(_ files: [String]) throws {
        var shown: Set<String> = [], names = 0
        for file in files {
            let saved = try JSONDecoder().decode(WarLog.self, from: Data(contentsOf: URL(fileURLWithPath: file)))
            var anew = saved
            anew.respell()
            for (old, new) in zip(saved.wars, anew.wars) {
                for (was, now) in zip(old.war.battles, new.war.battles) {
                    names += 2
                    for (from, to, seen) in [(was.attacker, now.attacker, was.seen?.attacker), (was.defender, now.defender, was.seen?.defender)] where from != to {
                        let read = (seen ?? [:]).sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map { "\"\($0.key)\" \($0.value)" }.joined(separator: ", ")
                        let line = "\(old.day) \(old.war.theirs ?? "?"), \(now.list?.rawValue ?? "-"): \"\(from)\" -> \"\(to)\" (in this list: \(read))"
                        if shown.insert(line).inserted { print(line) }
                    }
                }
            }
        }
        print("\(files.count) files, \(names) names, \(shown.count) different changes")
    }

    static func signs(_ arguments: [String]) throws {
        var arguments = arguments, way = "app"
        if let at = arguments.firstIndex(of: "--reading"), at + 1 < arguments.count {
            way = arguments[at + 1]
            arguments.removeSubrange(at...at + 1)
            guard ["app", "uncorrected", "words", "twice"].contains(way) else { return print("unknown reading \(way)") }
        }
        let list = arguments.contains("--list")
        arguments.removeAll { $0 == "--list" }
        let given = try arguments.first { $0.hasSuffix(".txt") }.map { try String(contentsOfFile: $0, encoding: .utf8).split(separator: "\n").map(String.init) } ?? []
        var readings: [String: [String: Int]] = [:]
        for folder in arguments where !folder.hasSuffix(".txt") {
            for screen in try rows(in: folder, way: way, words: given) {
                for pair in War().pairs(on: rows(screen)) { for name in [pair.attacker, pair.defender] { readings[War.letters(name), default: [:]][name, default: 0] += 1 } }
            }
        }
        if list {
            for (letters, read) in readings.sorted(by: { $0.key < $1.key }) {
                let name = given.first { War.letters($0) == letters }
                print("\(name ?? "?"): " + read.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map { "\"\($0.key)\" \($0.value)" }.joined(separator: ", "))
            }
        }
        guard !given.isEmpty else { return }
        var became: [String: [String: Int]] = [:], right = 0, all = 0, otherCase = 0
        for name in given {
            let real = gaps(name)
            for (reading, times) in readings[War.letters(name)] ?? [:] {
                let read = gaps(reading)
                all += times
                right += reading == name ? times : 0
                guard read.count == real.count else { continue }
                otherCase += reading.filter { $0.isLetter || $0.isNumber } == name.filter { $0.isLetter || $0.isNumber } ? 0 : times
                for at in real.indices {
                    let place = at == 0 ? "before" : at == real.count - 1 ? "after" : "inside"
                    became["\(place) \(real[at].isEmpty ? "nothing" : "\"\(real[at])\"")", default: [:]][real[at] == read[at] ? "right" : read[at].isEmpty ? "dropped" : "as \"\(read[at])\"", default: 0] += times
                }
            }
        }
        print("read as \(way): \(all) readings of \(given.count { readings[War.letters($0)] != nil }) names with their letters right, \(right) right to the sign, \(otherCase) with a letter in the other case or accent")
        for (sign, ways) in became.sorted(by: { $0.key < $1.key }) {
            print("  \(sign): " + ways.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
        }
    }

    /// The share of the longer text that has to be changed to make the two alike, by letters and digits.
    static func apart(_ a: String, _ b: String) -> Double {
        let a = Array(War.letters(a)), b = Array(War.letters(b))
        if a.isEmpty || b.isEmpty { return 1 }
        var row = Array(0...b.count)
        for (i, letter) in a.enumerated() {
            var last = row[0]
            row[0] = i + 1
            for (j, other) in b.enumerated() {
                let next = min(row[j] + 1, row[j + 1] + 1, last + (letter == other ? 0 : 1))
                last = row[j + 1]
                row[j + 1] = next
            }
        }
        return Double(row[b.count]) / Double(max(a.count, b.count))
    }

    static func nearest(_ text: String, _ names: [String], within: Double) -> String? {
        names.map { ($0, apart(text, $0)) }.filter { $0.1 <= within }.min { $0.1 < $1.1 }?.0
    }

    static func rows(_ screen: [Seen]) -> [War.Row] {
        let lines: [War.Row] = screen.map { (x: $0.x, y: $0.y, light: 0.5, text: $0.text) }
        return lines + zip(lines, screen).compactMap { line, seen in War.isAnchor(seen.text) ? seen.height.map { War.textHeight($0, of: line) } : nil }
    }

    static func strays(_ arguments: [String]) throws {
        let names = try String(contentsOfFile: arguments[0], encoding: .utf8).split(separator: "\n").map(String.init)
        var real: [(y: Double, place: Int, sure: Float)] = [], stray = real
        for folder in arguments.dropFirst() {
            for (number, seen) in try rows(in: folder).enumerated() {
                let screen = rows(seen)
                guard screen.contains(where: { War.isHeading($0.text) }) || screen.filter({ $0.text == "VS" }).count > 1 else { continue }
                // As in the app, where the tab seen before is carried to a screen without the tabs.
                let tabs = War.showsTabs(screen), pairs = War().pairs(on: tabs ? screen : screen + [War.carried(.attack)])
                for (place, pair) in pairs.enumerated() {
                    let lines = [pair.attacker, pair.defender].map { text in seen.first { $0.text == text } }
                    let sure = lines.map { $0?.confidence ?? -1 }, y = lines.compactMap { $0?.y }.min() ?? -1
                    let at = (y: y, place: tabs ? place + 100 : place, sure: sure.max()!)
                    if [pair.attacker, pair.defender].contains(where: { text in names.contains { War.same($0, text) } }) { real.append(at); continue }
                    stray.append(at)
                    print(String(format: "%@ picture %d: pair %d%@ at %.4f, confidence %.1f %.1f: ", folder.split(separator: "/").last.map(String.init)!, number + 1, place + 1, tabs ? " under the tabs" : "", y, sure[0], sure[1]) + "\(pair.attacker) - \(pair.defender)")
                }
            }
        }
        // Read in several orders and paces, as scrolling down and up and stopping often or seldom.
        for folder in arguments.dropFirst() {
            let screens = try rows(in: folder).map { rows($0) }.filter { screen in screen.contains { War.isHeading($0.text) } || screen.filter { $0.text == "VS" }.count > 1 }
            var gaps: [Double] = []
            for screen in screens {
                let ys = War().pairs(on: War.showsTabs(screen) ? screen : screen + [War.carried(.attack)]).compactMap { pair in screen.first { $0.text == pair.attacker }?.y }
                gaps += zip(ys.dropFirst(), ys).map { $0 - $1 }.filter { $0 > 0 }
            }
            gaps.sort()
            var line = "\(folder.split(separator: "/").last!): next pair \(gaps.isEmpty ? "-" : [0, gaps.count / 2, gaps.count * 9 / 10, gaps.count * 99 / 100, gaps.count - 1].map { String(format: "%.3f", gaps[$0]) }.joined(separator: " ")) below; real pairs, strays, left out:"
            for up in [false, true] {
                for pace in [1, 3, 6, 10, 20] {
                    var least = (Int.max, 0, 0)
                    for first in 0..<min(pace, 6) {
                        var war = War(), tab: War.List?, left = 0
                        for screen in stride(from: first, to: screens.count, by: pace).map({ up ? screens[screens.count - 1 - $0] : screens[$0] }) {
                            if let list = War.marked(screen) { tab = list }
                            war.read(War.showsTabs(screen) ? screen : screen + (tab.map { [War.carried($0)] } ?? [])) { if $0.contains("not taken") && $0.contains("topmost") { left += 1 } }
                        }
                        let wrong = war.battles.count { pair in ![pair.attacker, pair.defender].contains { text in names.contains { War.same($0, text) } } }
                        least = (min(least.0, war.battles.count - wrong), max(least.1, wrong), least.2 + left)
                    }
                    line += " \(up ? "up" : "down")/\(pace) \(least.0) \(least.1) \(least.2)"
                }
            }
            print(line)
        }
        for (name, all) in [("real", real), ("stray", stray)] {
            print("\(name): \(all.count) pairs; first without the tabs \(all.count { $0.place == 0 }), first under them \(all.count { $0.place == 100 })")
            for y in [0.075, 0.08, 0.085, 0.09, 0.1, 0.11, 0.12, 0.15, 0.2] {
                let high = all.filter { $0.place == 0 && $0.y < y }
                print(String(format: "  first and above %.3f: %d, both names unsure in %d", y, high.count, high.count { $0.sure <= 0.3 }))
            }
        }
    }

    /// What holding pairs back would do, and what becomes of a Defense screen with lines missing. Each folder is read in its own order and with its Defense screens first,
    /// as when a capture starts in Defense and knows no class. A pair is wrong when its two players are not a pair
    /// of the whole reading's Attack list. With --list each wrong or held pair is named.
    static func early(_ arguments: [String]) throws {
        let list = arguments.contains("--list")
        for folder in arguments where folder != "--list" {
            let screens = try rows(in: folder).filter { screen in screen.contains { War.isHeading($0.text) } || screen.filter { $0.text == "VS" }.count > 1 }
            var whole = War()
            for screen in screens { whole.read(rows(screen)) }
            let attacks = whole.battles.filter { whole.list(of: $0) == .attack }
            func fought(_ pair: War.Battle) -> Bool { attacks.contains { War.same($0.attacker, pair.defender) && War.same($0.defender, pair.attacker) } }
            func seen(_ player: String, in pairs: [War.Battle]) -> Bool { pairs.contains { War.same($0.attacker, player) || War.same($0.defender, player) } }
            // The list of each screen, by the whole reading.
            let lists: [War.List?] = screens.map { screen in
                return whole.pairs(on: rows(screen)).compactMap { pair in whole.battles.first { War.same($0.attacker, pair.attacker) || War.same($0.defender, pair.defender) }.flatMap(whole.list) }.first
            }
            let natural = Array(screens.indices)
            defer { holes(screens.map { rows($0) }, whole: whole) }
            print("\n== \(folder): \(screens.count) screens of the page, \(lists.filter { $0 == .attack }.count) Attack, \(lists.filter { $0 == .defence }.count) Defense; \(attacks.count) pairs in Attack")
            for (label, order) in [("as recorded", natural), ("Defense first", natural.filter { lists[$0] == .defence } + natural.filter { lists[$0] != .defence })] {
                var war = War()
                var early = 0, earlyBare = 0, attackSeen = false
                // Each different pair read from a Defense screen with no class under its names, by when it was first read.
                var held: [String: (pair: War.Battle, at: Int, known: Int?)] = [:]
                var attackSoFar: [War.Battle] = []
                for (step, at) in order.enumerated() {
                    let found = war.pairs(on: rows(screens[at]))
                    war.read(rows(screens[at]))
                    if lists[at] == .attack { attackSeen = true; attackSoFar += found }
                    if lists[at] == .defence, !attackSeen { early += 1; earlyBare += found.contains { bare($0, on: rows(screens[at])) } ? 1 : 0 }
                    if lists[at] == .defence {
                        for pair in found where bare(pair, on: rows(screens[at])) {
                            let key = "\(pair.attacker) / \(pair.defender)"
                            if held[key] == nil { held[key] = (pair, step, nil) }
                        }
                    }
                    for (key, entry) in held where entry.known == nil && seen(entry.pair.attacker, in: attackSoFar) && seen(entry.pair.defender, in: attackSoFar) { held[key]!.known = step }
                }
                let wrong = held.filter { !fought($0.value.pair) }, right = held.filter { fought($0.value.pair) }
                // A pair is saved wrong when no right reading shares a name with it and so takes it over.
                let saved = war.battles.filter { war.list(of: $0) == .defence && !fought($0) }
                print("\(label): \(early) Defense screens before any Attack, \(earlyBare) of them with a pair with no class; readings with no class: \(right.count) right pairs, \(wrong.count) wrong; wrong pairs left in the saved war: \(saved.count)")
                let waits = right.values.compactMap { entry in entry.known.map { $0 - entry.at } }.sorted()
                print("   hold until both are in Attack: stops \(wrong.values.filter { $0.known == nil }.count) of \(wrong.count) wrong; holds \(right.values.filter { $0.known != $0.at }.count) right, never lets \(right.values.filter { $0.known == nil }.count) through; screens waited, median \(waits.isEmpty ? 0 : waits[waits.count / 2]), most \(waits.last ?? 0)")
                if list {
                    for (key, entry) in wrong { print("      wrong: \(key)\(entry.known == nil ? "" : ", both players in Attack")") }
                    for pair in saved { print("      saved wrong: \(pair.attacker) / \(pair.defender)") }
                }
            }
        }
    }

    static func edge(_ folders: [String]) throws {
        for folder in folders {
            let screens = try rows(in: folder).map { rows($0) }.filter { screen in screen.contains { War.isHeading($0.text) } || screen.filter { $0.text == "VS" }.count > 1 }
            var whole = War()
            for screen in screens { whole.read(screen) }
            func isDuel(_ pair: War.Battle) -> Bool {
                whole.battles.contains { War.letters($0.attacker) == War.letters(pair.attacker) && War.letters($0.defender) == War.letters(pair.defender) }
                    && whole.battles.contains { War.letters($0.attacker) == War.letters(pair.defender) && War.letters($0.defender) == War.letters(pair.attacker) }
            }
            let heights = Dictionary(try rows(in: folder).joined().map { ("\($0.y) \($0.text)", $0.height ?? 0) }) { first, _ in first }
            let bare = screens.filter { !War.showsTabs($0) }
            var found: [(y: Double, gap: Double, tall: Double, right: Bool, pair: String)] = []
            for screen in bare {
                let without = War().pairs(on: screen)
                for pair in War().pairs(on: screen + [War.carried(.attack)]) where !without.contains(where: { $0.attacker == pair.attacker && $0.defender == pair.defender }) {
                    guard let name = screen.first(where: { $0.text == pair.attacker }) else { continue }
                    let under = screen.filter { $0.y > name.y + 0.004 && abs($0.x - name.x) < 0.1 }.min { $0.y < $1.y }
                    found.append((name.y, (under?.y ?? 0) - name.y, heights["\(name.y) \(name.text)"] ?? 0, isDuel(pair), "\(pair.attacker) - \(pair.defender)"))
                }
            }
            print("\(folder): \(screens.count) screens, \(bare.count) without the tabs; \(found.count) pairs only with the carried tab, \(found.count { $0.right }) as in both lists")
            for one in found.sorted(by: { $0.y < $1.y }) { print(String(format: "   name at %.4f, %.4f tall, next line %.4f under it, %@: %@", one.y, one.tall, one.gap, one.right ? "duel" : "none", one.pair)) }
        }
    }

    static let constellations = ["Ursa", "Hydrus", "Ara", "Dorado", "Auriga", "Corvus", "Hercules"]

    /// Whether a name of a pair has no level or class of a known constellation under it on the screen.
    static func bare(_ pair: War.Battle, on screen: [War.Row]) -> Bool {
        ![pair.attacker, pair.defender].allSatisfy { text in
            screen.filter { $0.text == text }.contains { name in
                screen.contains { row in
                    abs(row.x - name.x) < 0.2 && (0.005..<0.025).contains(row.y - name.y) &&
                        (row.text.hasPrefix("Level") || row.text.hasPrefix("Ascension") || constellations.contains { row.text.hasSuffix($0) })
                }
            }
        }
    }

    /// Where a line stands on its card: down from the card's "REPLAY", or else its "VS".
    static func place(_ line: War.Row, on screen: [War.Row]) -> (anchor: String, down: Double)? {
        for anchor in ["REPLAY", "VS"] {
            let near = screen.filter { $0.text == anchor && abs(line.y - $0.y) < 0.04 }.map { line.y - $0.y }
            if let down = near.min(by: { abs($0) < abs($1) }) { return (anchor, down) }
        }
        return nil
    }

    /// Takes lines out of the Defense screens, card by card, with every class made unknown, and reads each
    /// screen alone: the pairs that then have a class line for a name, and what each rule would do with them.
    static func holes(_ screens: [[War.Row]], whole: War) {
        var places: [String: [Double]] = [:]
        var totals: [String: (cases: Int, falsePairs: Int, atNamePlace: Int, atClassPlace: Int, nowhere: Int)] = [:]
        for screen in screens {
            // The classes get a word that no list of classes has, and a number that tells the lines apart.
            var classes: Set<String> = []
            let rows = screen.enumerated().map { index, row -> War.Row in
                guard constellations.contains(where: { row.text.hasSuffix($0) }), !row.text.hasPrefix("Level") else { return row }
                classes.insert("\(row.text) q\(index)")
                return (row.x, row.y, row.light, "\(row.text) q\(index)")
            }
            guard !classes.isEmpty, !rows.contains(where: { $0.text.hasPrefix("Level") && $0.y > 0.45 }) else { continue }
            let pairs = War().pairs(on: rows)
            for row in rows where classes.contains(row.text) { if let found = place(row, on: rows) { places["class under \(found.anchor)", default: []].append(found.down) } }
            for pair in pairs where !classes.contains(pair.attacker) && !classes.contains(pair.defender) {
                guard let left = rows.first(where: { $0.text == pair.attacker }), let right = rows.first(where: { $0.text == pair.defender }) else { continue }
                for row in [left, right] { if let found = place(row, on: rows) { places["name under \(found.anchor)", default: []].append(found.down) } }
                let under = [left, right].compactMap { name in rows.first { classes.contains($0.text) && abs($0.x - name.x) < 0.2 && (0.005..<0.025).contains($0.y - name.y) }?.text }
                for (kind, out) in [("one name missing", [left.text]), ("both names missing", [left.text, right.text]), ("both class lines missing", under)] where !out.isEmpty {
                    let holed = rows.filter { !out.contains($0.text) }
                    var total = totals[kind] ?? (0, 0, 0, 0, 0)
                    total.cases += 1
                    for found in War().pairs(on: holed) where classes.contains(found.attacker) || classes.contains(found.defender) {
                        total.falsePairs += 1
                        let line = holed.first { classes.contains($0.text) && ($0.text == found.attacker || $0.text == found.defender) }!
                        switch place(line, on: holed) {
                        case nil: total.nowhere += 1
                        case let at? where at.down < (at.anchor == "VS" ? 0.022 : 0.008): total.atNamePlace += 1
                        default: total.atClassPlace += 1
                        }
                    }
                    totals[kind] = total
                }
            }
        }
        for (key, values) in places.sorted(by: { $0.key < $1.key }) {
            let sorted = values.sorted()
            print(String(format: "   %@: %d lines, %.3f to %.3f, middle 96%% %.3f to %.3f", key, sorted.count, sorted.first!, sorted.last!, sorted[sorted.count / 50], sorted[sorted.count * 49 / 50]))
        }
        for (kind, total) in totals.sorted(by: { $0.key < $1.key }) {
            print("   \(kind): \(total.cases) cards, \(total.falsePairs) false pairs; line at a class's place \(total.atClassPlace), at a name's \(total.atNamePlace), with no VS or REPLAY by it \(total.nowhere)")
        }
    }

    /// The pairs of each screen read alone, one line each, to hold two versions of the reading against each other.
    /// With --unknown every class gets a word that no list of classes has.
    static func screens(_ arguments: [String]) throws {
        for folder in arguments where folder != "--unknown" {
            for (at, screen) in try rows(in: folder).enumerated() {
                let read = rows(screen).enumerated().map { index, row -> War.Row in
                    guard arguments.contains("--unknown"), constellations.contains(where: { row.text.hasSuffix($0) }), !row.text.hasPrefix("Level") else { return row }
                    return (row.x, row.y, row.light, "\(row.text) q\(index)")
                }
                for pair in War().pairs(on: read) { print("\(folder) \(at): \(pair.attacker) / \(pair.defender)") }
            }
        }
    }

    /// Each folder read as one recording: how many pairs each list gets, how many of them have a class or a level
    /// for a name, and with --list the pairs themselves.
    static func replay(_ arguments: [String]) throws {
        for folder in arguments where !["--list", "--carried"].contains(folder) {
            let screens = try rows(in: folder).filter { screen in screen.contains { War.isHeading($0.text) } || screen.filter { $0.text == "VS" }.count > 1 }.map { rows($0) }
            var war = War(), whole = War(), tab: War.List?
            for screen in screens { whole.read(screen) }
            for screen in screens {
                // The cached lines have no fill of the tabs' buttons, so the list of the tabs seen last is that of their pairs.
                if War.showsTabs(screen) { tab = whole.pairs(on: screen).compactMap { pair in whole.battles.first { War.same($0.attacker, pair.attacker) }.flatMap(whole.list) }.first }
                let carried = arguments.contains("--carried") && !War.showsTabs(screen) ? tab.map { [War.carried($0)] } ?? [] : []
                war.read(screen + carried)
            }
            let lines = war.lines
            let wrong = lines.filter { line in [line.own, line.foe].contains { name in name.hasPrefix("Level") || constellations.contains { name.hasSuffix($0) } } }
            print("\(folder): attack \(lines.filter { $0.list == .attack }.count), defence \(lines.filter { $0.list == .defence }.count), no list \(lines.filter { $0.list == nil }.count), with a class or a level for a name \(wrong.count)")
            if arguments.contains("--list") { for line in lines { print("  \(line.list?.rawValue ?? "-")|\(line.own)|\(line.foe)") } }
        }
    }

    /// Writes a folder's pictures to <folder>_s<factor> on a canvas that is `factor` times as high, with the picture
    /// at its top: every line keeps its size in pixels, so its share of the height changes. A lower canvas cuts the
    /// bottom off, as a scrolled list does anyway. A higher one is black under the picture, and there the round buttons
    /// of the bottom eighth, which War cuts off by their place, are painted over first.
    static func reshape(_ folder: String, by factor: Double) throws {
        let out = "\(folder)_s\(Int(factor * 100))"
        try FileManager.default.createDirectory(at: guarded(out), withIntermediateDirectories: true)
        for name in try FileManager.default.contentsOfDirectory(atPath: folder) where name.hasSuffix(".jpg") || name.hasSuffix(".png") {
            guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: "\(folder)/\(name)") as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
            let (width, height) = (image.width, image.height), high = Int(Double(height) * factor)
            guard let context = CGContext(data: nil, width: width, height: high, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { continue }
            context.draw(image, in: CGRect(x: 0, y: high - height, width: width, height: height))
            if factor > 1 {
                context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
                context.fill(CGRect(x: 0, y: high - height, width: width, height: height / 8))
            }
            guard let whole = context.makeImage(),
                  let target = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(out)/\(name)") as CFURL, "public.jpeg" as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(target, whole, nil)
            CGImageDestinationFinalize(target)
        }
    }

    /// How far under its card's "REPLAY" or "VS" a name and a class stand, in each unit that could measure it.
    /// A class is a line that ends in a known constellation, a name any other side line with one of those under it.
    static func units(_ folders: [String]) throws {
        var found: [String: [Double]] = [:], tall: [String: [Double]] = [:]
        for folder in folders {
            let shape = folder.range(of: #"_s\d+$"#, options: .regularExpression).map { String(folder[$0].dropFirst()) } ?? "s100"
            for screen in try rows(in: folder) where screen.contains(where: { War.isHeading($0.text) }) || screen.filter({ $0.text == "VS" }).count > 1 {
                // Attack has a level under its names, and there only the names are asked for.
                let attack = screen.contains { ($0.text.contains("evel ") || $0.text.hasPrefix("Ascens")) && abs($0.x - 0.5) > 0.1 && $0.y > 0.45 }
                // The page's own measure: from the middle of one tab to the middle of the other, as a share of the width.
                let tabs = screen.first { $0.text == "Defense" }.flatMap { right in screen.first { $0.text == "Attack" }.map { right.x - $0.x } }
                func isClass(_ row: Seen) -> Bool { constellations.contains { row.text.hasSuffix($0) } }
                for anchor in screen where ["VS", "REPLAY"].contains(anchor.text) { tall["\(anchor.text) \(shape)", default: []].append(anchor.height!) }
                // A card's truth: a name with its class right under it, and the anchor that stands by that name.
                for name in screen where abs(name.x - 0.5) > 0.1 && !isClass(name) {
                    let tall = name.height!
                    guard let under = screen.first(where: { (attack ? $0.text.hasPrefix("Level ") : isClass($0)) && abs($0.x - name.x) < 0.2 && (0.4 * tall...2.5 * tall).contains($0.y - name.y) }),
                          !name.text.contains("evel "),
                          // The monarchs' card pushes its "REPLAY" down, and the rule reads nothing from it.
                          !screen.contains(where: { ["KING", "QUEEN"].contains($0.text) && abs(name.y - $0.y) < 0.05 }) else { continue }
                    func by(_ anchor: String) -> Seen? {
                        screen.filter { $0.text == anchor && (-1.2 * tall...3.5 * tall).contains(name.y - $0.y) }.min { abs(name.y - $0.y) < abs(name.y - $1.y) }
                    }
                    // "VS" is asked only where no "REPLAY" is, as the rule does.
                    guard let at = by("REPLAY") ?? by("VS") else { continue }
                    for (kind, line) in attack ? [("attack name", name)] : [("name", name), ("class", under)] {
                        let down = line.y - at.y
                        var values = ["share of the height": down, "heights of the anchor's text": down / at.height!, "heights of the line's text": down / line.height!]
                        if let pitch = tabs { values["distances between the tabs"] = down / pitch }
                        for (unit, value) in values { found["\(at.text) | \(unit) | \(shape) | \(kind)", default: []].append(value) }
                    }
                }
            }
        }
        for (key, values) in tall.sorted(by: { $0.key < $1.key }) {
            let sorted = values.sorted()
            print(String(format: "height of %@: middle %.4f, %.4f to %.4f", key, sorted[sorted.count / 2], sorted[sorted.count / 100], sorted[sorted.count * 99 / 100]))
        }
        for anchor in ["REPLAY", "VS"] {
            for unit in ["share of the height", "heights of the anchor's text", "heights of the line's text", "distances between the tabs"] {
                var all: [String: [Double]] = [:]
                for (key, values) in found.sorted(by: { $0.key < $1.key }) where key.hasPrefix("\(anchor) | \(unit) |") {
                    let part = key.components(separatedBy: " | "), sorted = values.sorted()
                    all[part[3], default: []] += sorted
                    print(String(format: "%@ %@ %@ %@: %d, %.4f to %.4f, middle 99%% %.4f to %.4f", anchor, unit, part[2], part[3], sorted.count,
                                 sorted.first!, sorted.last!, sorted[sorted.count / 200], sorted[sorted.count - 1 - sorted.count / 200]))
                }
                guard let names = all["name"]?.sorted(), let classes = all["class"]?.sorted() else { continue }
                let (top, bottom) = (names[names.count - 1 - names.count / 200], classes[classes.count / 200])
                print(String(format: "== %@, %@, all shapes: names to %.4f, classes from %.4f, gap %.4f, margin %.0f%% of the limit between them (worst line: %.0f%%)",
                             anchor, unit, top, bottom, bottom - top, (bottom - top) / (bottom + top) * 100, (classes[0] - names.last!) / (classes[0] + names.last!) * 100))
                if let others = all["attack name"]?.sorted() {
                    print(String(format: "   names of Attack, to %.4f (99.5%%), %.4f at most", others[others.count - 1 - others.count / 200], others.last!))
                }
                // With one limit for every shape, half way between the two.
                let limit = (top + bottom) / 2
                for shape in Set(found.keys.map { $0.components(separatedBy: " | ")[2] }).sorted() {
                    let (n, c) = (found["\(anchor) | \(unit) | \(shape) | name"] ?? [], found["\(anchor) | \(unit) | \(shape) | class"] ?? [])
                    print(String(format: "   %@, limit %.4f: %d of %d names taken for classes, %d of %d classes for names", shape, limit, n.filter { $0 >= limit }.count, n.count, c.filter { $0 < limit }.count, c.count))
                    let a = found["\(anchor) | \(unit) | \(shape) | attack name"] ?? []
                    print("      Attack: \(a.filter { $0 >= limit }.count) of \(a.count) names taken for classes")
                }
            }
        }
    }

    static func kingdoms(_ files: [String]) throws {
        func folded(_ name: String) -> String { String(War.letters(name).map { "1l".contains($0) ? "i" : $0 == "0" ? "o" : $0 }) }
        func distance(_ a: String, _ b: String) -> Int {
            var row = Array(0...b.count)
            for (i, letter) in a.enumerated() {
                var last = row[0]
                row[0] = i + 1
                for (j, other) in b.enumerated() { (last, row[j + 1]) = (row[j + 1], min(row[j] + 1, row[j + 1] + 1, last + (letter == other ? 0 : 1))) }
            }
            return row[b.count]
        }
        func near(_ a: String, _ b: String, _ part: Int) -> Bool {
            let (a, b) = (folded(a), folded(b))
            return a == b || min(a.count, b.count) >= 6 && (a.hasPrefix(b) || b.hasPrefix(a) || distance(a, b) <= max(a.count, b.count) / part)
        }
        let rules: [(String, (String, String) -> Bool)] = [("as the players' names", { War.same($0, $1) }), ("1, l as i, 0 as o; a sixth", { near($0, $1, 6) }),
                                                           ("the same folding; a fifth", { near($0, $1, 5) }), ("the same folding; a quarter", { near($0, $1, 4) }),
                                                           ("as the app has it (War.sameKingdom)", { War.sameKingdom($0, $1) })]
        var names = Set<String>(), captures: [(String, [String: Int])] = [], wars: [(String, [WarLog.Entry])] = []
        for file in files {
            let url = URL(fileURLWithPath: file), short = url.pathComponents.suffix(2).joined(separator: "/")
            if url.pathExtension == "json" {
                let log = try JSONDecoder().decode(WarLog.self, from: Data(contentsOf: url))
                names.formUnion(log.rosters.keys)
                names.formUnion(log.wars.flatMap { [$0.war.ours, $0.war.theirs].compactMap { $0 } })
                wars.append((short, log.wars))
                continue
            }
            var read: [String: Int] = [:]
            for line in try String(contentsOf: url, encoding: .utf8).split(separator: "\n") {
                guard let at = line.range(of: "]: ") else { continue }
                let lines = line[at.upperBound...].components(separatedBy: " | ").map { $0.hasPrefix("~") ? String($0.dropFirst()) : $0 }
                guard let top = lines.firstIndex(where: War.isHeading), let versus = lines[top...].firstIndex(of: "VS"), versus + 2 < lines.count,
                      !lines[versus + 1].hasPrefix("Level"), !lines[versus + 2].hasPrefix("Level") else { continue }
                read[lines[versus + 2], default: 0] += 1
            }
            guard !read.isEmpty else { continue }
            captures.append((short, read))
            names.formUnion(read.keys)
        }
        print("captures with the page's header: \(captures.count), with more than one reading of the opponent: \(captures.count { $0.1.count > 1 })")
        for (file, read) in captures { print("  \(file): \(read.sorted { $0.value > $1.value }.map { "\($0.key) x\($0.value)" }.joined(separator: ", "))") }
        let all = names.sorted()
        for (rule, same) in rules {
            var doubles = Set<String>(), merged = Set<String>()
            var saved = 0
            for (_, entries) in wars {
                for (at, entry) in entries.enumerated() {
                    saved += 1
                    if let theirs = entry.war.theirs, entries[..<at].contains(where: { $0.day == entry.day && War.same($0.war.ours ?? "", entry.war.ours ?? "") && same($0.war.theirs ?? "", theirs) }) {
                        doubles.insert("\(entry.day) \(theirs)")
                    }
                }
            }
            for (at, a) in all.enumerated() { for b in all[..<at] where same(a, b) { merged.insert("\(b) = \(a)") } }
            print("\(rule): \(doubles.count) doubled wars among \(saved) saved entries, \(merged.count) pairs of names taken for one, of \(all.count) names")
            for line in doubles.sorted() { print("    double: \(line)") }
            for line in merged.sorted() { print("    one: \(line)") }
        }
    }

    static func duels(_ arguments: [String]) throws {
        var saved: [UUID: WarLog.Entry] = [:], pages: [(source: String, kingdom: String, id: UUID?, war: War)] = []
        for argument in arguments where argument.hasSuffix(".json") {
            let log = try JSONDecoder().decode(WarLog.self, from: Data(contentsOf: URL(fileURLWithPath: argument)))
            for entry in log.wars where entry.war.battles.count > 1 && entry.war.battles.count >= saved[entry.id]?.war.battles.count ?? 0 { saved[entry.id] = entry }
        }
        for entry in saved.values {
            for size in 1...7 where size <= entry.war.battles.count {
                for start in 0...(entry.war.battles.count - size) {
                    pages.append(("saved, \(size) pairs", entry.war.theirs ?? "", entry.id, War(of: Array(entry.war.battles[start..<(start + size)]))))
                }
            }
        }
        for argument in arguments where argument.contains("=") {
            let parts = argument.split(separator: "=", maxSplits: 1).map(String.init)
            for screen in try rows(in: parts[1]) {
                let pairs = War().pairs(on: rows(screen))
                if !pairs.isEmpty { pages.append(("screens", parts[0], nil, War(of: pairs))) }
            }
        }
        for source in Set(pages.map(\.source)).sorted() {
            for own in [true, false] {
                var counts: [String: Int] = [:]
                for page in pages where page.source == source {
                    for entry in saved.values where entry.id != page.id && War.sameKingdom(entry.war.theirs ?? "", page.kingdom) == own {
                        let (shared, against) = entry.war.duels(with: page.war)
                        counts["\(shared) shared, \(against) against", default: 0] += 1
                    }
                }
                print("\(source), against \(own ? "the same war" : "another war"): \(counts.values.reduce(0, +))")
                for (kind, times) in counts.sorted(by: { $0.value > $1.value }) { print("   \(kind): \(times)") }
            }
        }
    }

    /// Saved files with their doubles joined, as the app does it at its start: the wars before and after.
    static func doubles(_ files: [String]) throws {
        func line(_ entry: WarLog.Entry) -> String {
            let sizes = entry.war.sizes
            return "\(entry.id.uuidString.prefix(4)) \(entry.war.theirs ?? "-") \(entry.war.outcome ?? "-") \(sizes.attack)+\(sizes.defence) of \(entry.war.battles.count), \(entry.war.battles.count { $0.winner != nil }) won, \(entry.war.removedCount) removed\(entry.isRead ? ", read" : "")"
        }
        for file in files {
            var log = try JSONDecoder().decode(WarLog.self, from: Data(contentsOf: URL(fileURLWithPath: file)))
            let before = log.wars, clock = ContinuousClock.now
            let joined = log.joinDoubles()
            print("\(file): \(before.count) wars, \(joined) joined in \(ContinuousClock.now - clock)")
            guard joined > 0 else { continue }
            for entry in before { print("   before: \(line(entry))") }
            for entry in log.wars { print("   after:  \(line(entry))") }
        }
    }

    /// Every reading of a name in saved wars that mending the tags changes, by the names of its own war.
    static func tags(_ files: [String]) throws {
        var changed: [String: Int] = [:], names = Set<String>()
        for file in files {
            for entry in try JSONDecoder().decode(WarLog.self, from: Data(contentsOf: URL(fileURLWithPath: file))).wars {
                for (at, battle) in entry.war.battles.enumerated() {
                    for (side, readings) in [(\War.Battle.attacker, battle.seen?.attacker), (\War.Battle.defender, battle.seen?.defender)] {
                        for reading in Set((readings ?? [:]).keys).union([battle[keyPath: side]]) {
                            var battles = entry.war.battles
                            battles[at][keyPath: side] = reading
                            var war = War(of: battles)
                            war.mendTags()
                            names.insert(reading)
                            let mended = war.battles[at][keyPath: side]
                            if mended != reading { changed["\(reading) -> \(mended)", default: 0] += 1 }
                        }
                    }
                }
            }
        }
        print("\(names.count) readings of names, \(changed.count) changed")
        for (line, times) in changed.sorted(by: { $0.key < $1.key }) { print("   \(line) (\(times))") }
    }

    /// The pairs of saved wars that no list has mirrored and what each limit makes of them; then the same of every duel with
    /// its other half taken away, and of every two players of the rosters who are not in a war, put into it.
    static func lone(_ files: [String]) throws {
        let limits = [4, 5, 6, 7]
        func pairs(_ battles: [War.Battle], as war: War) -> War {
            var other = War(of: battles)
            (other.ours, other.theirs) = (war.ours, war.theirs)
            return other
        }
        var told = Set<String>(), real = Set<String>(), taken: [Int: Set<String>] = [:], names: [String: Set<String>] = [:], last: [UUID: War] = [:]
        for file in files {
            let log = try JSONDecoder().decode(WarLog.self, from: Data(contentsOf: URL(fileURLWithPath: file)))
            for (kingdom, players) in log.rosters { names[kingdom, default: []].formUnion(players) }
            for entry in log.wars {
                let war = entry.war
                if war.battles.count >= last[entry.id]?.battles.count ?? 0 { last[entry.id] = war }
                for (at, battle) in war.battles.enumerated() {
                    let line = "\(entry.id.uuidString.prefix(4)) \(battle.attacker) - \(battle.defender)"
                    if let mirror = war.battles.firstIndex(where: { War.letters($0.attacker) == War.letters(battle.defender) && War.letters($0.defender) == War.letters(battle.attacker) }) {
                        real.insert(line)
                        let less = pairs(war.battles.indices.filter { $0 != mirror }.map { war.battles[$0] }, as: war)
                        for limit in limits where less.misread(sharing: limit).contains(mirror < at ? at - 1 : at) { taken[limit, default: []].insert(line) }
                    } else if told.insert(line).inserted {
                        let by = limits.filter { war.misread(sharing: $0).contains(at) }
                        let times = battle.seen.map { "read \($0.attacker.values.reduce(0, +)) times" } ?? "readings not kept"
                        print("\(by.isEmpty ? "stays" : "taken at \(by.map(String.init).joined(separator: ", "))"): \(line), \(times), beside \(war.battles.count - 1) others")
                    }
                }
            }
        }
        let once = last.values.flatMap { war in war.battles.filter { $0.seen?.attacker.values.reduce(0, +) == 1 }.map { pair in
            war.battles.contains { War.letters($0.attacker) == War.letters(pair.defender) && War.letters($0.defender) == War.letters(pair.attacker) }
        } }
        print("read once: \(once.count) pairs of \(last.values.reduce(0) { $0 + $1.battles.count }) in \(last.count) wars, \(once.count { $0 }) of them in both lists")
        for limit in limits {
            var tried = 0, wrong = 0
            for war in last.values where war.battles.count > 1 {
                let own = names[war.ours ?? ""] ?? [], foe = names[war.theirs ?? ""] ?? [], playing = Set(war.battles.flatMap { [$0.attacker, $0.defender] })
                for one in own.subtracting(playing) { for other in foe.subtracting(playing) {
                    for (attacker, defender) in [(one, other), (other, one)] {
                        tried += 1
                        if pairs(war.battles + [War.Battle(attacker: attacker, defender: defender)], as: war).misread(sharing: limit).contains(war.battles.count) { wrong += 1 }
                    }
                } }
            }
            print("\(limit) letters in a row: \(taken[limit]?.count ?? 0) of \(real.count) real duels taken with their other half unread, \(wrong) of \(tried) pairs of players not in the war")
        }
        // Two players of one roster side by side: how often one has enough of the other's letters, a duel's other side aside.
        for limit in limits {
            var tried = 0, wrong = Set<String>()
            for players in names.values {
                for name in players { for other in players where other != name {
                    tried += 1
                    let duel = [War.Battle(attacker: name, defender: "Dogwood"), War.Battle(attacker: "Dogwood", defender: name)]
                    if War(of: duel + [War.Battle(attacker: other, defender: "Dogwood Dogwood")]).misread(sharing: limit).contains(2) { wrong.insert("\(other) for \(name)") }
                } }
            }
            print("\(limit) letters in a row: \(wrong.count) of \(tried) players taken for another of their roster")
            if limit == 6 { for line in wrong.sorted() { print("   \(line)") } }
        }
    }

    static func main() throws {
        // -h and --help say how to run it; any other argument with "-" that is not known is refused, before anything is read or written.
        if let flag = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("-") && !["--early", "--screens", "--reshape", "--replay", "--units", "--list", "--unknown", "--kingdoms", "--duels", "--doubles", "--tags", "--lone", "--edge", "--carried", "--signs", "--reading", "--respell", "--strays"].contains($0) }) {
            let help = !Set(CommandLine.arguments).isDisjoint(with: ["-h", "--help"])
            print("usage: war_names wars.json FOLDER... | --early|--screens|--replay|--units|--kingdoms|--duels|--doubles|--tags|--lone|--edge|--signs|--respell ... | --reshape FACTOR FOLDER...")
            if !help { print("unknown argument \(flag)") }
            exit(help ? 0 : 2)
        }
        var arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.first == "--strays", arguments.count > 2 { return try strays(Array(arguments.dropFirst())) }
        if arguments.first == "--early" { return try early(Array(arguments.dropFirst())) }
        if arguments.first == "--screens" { return try screens(Array(arguments.dropFirst())) }
        if arguments.first == "--reshape", arguments.count > 2, let factor = Double(arguments[1]) { return try arguments.dropFirst(2).forEach { try reshape($0, by: factor) } }
        if arguments.first == "--replay" { return try replay(Array(arguments.dropFirst())) }
        if arguments.first == "--units" { return try units(Array(arguments.dropFirst())) }
        if arguments.first == "--kingdoms" { return try kingdoms(Array(arguments.dropFirst())) }
        if arguments.first == "--duels" { return try duels(Array(arguments.dropFirst())) }
        if arguments.first == "--edge" { return try edge(Array(arguments.dropFirst())) }
        if arguments.first == "--lone" { return try lone(Array(arguments.dropFirst())) }
        if arguments.first == "--respell" { return try respell(Array(arguments.dropFirst())) }
        if arguments.first == "--signs" { return try signs(Array(arguments.dropFirst())) }
        if arguments.first == "--tags" { return try tags(Array(arguments.dropFirst())) }
        if arguments.first == "--doubles" { return try doubles(Array(arguments.dropFirst())) }
        guard arguments.count > 1 else { return print("usage: war_names wars.json folder...") }
        let saved = try JSONDecoder().decode(WarLog.self, from: Data(contentsOf: URL(fileURLWithPath: arguments.removeFirst())))
        guard let ours = saved.wars.last?.war.ours, let own = saved.rosters.first(where: { War.same($0.key, ours) })?.value else { return print("no roster for the own kingdom") }
        var seen: [String: [String]] = ["own": [], "foe": []]
        arguments.removeAll { argument in
            let parts = argument.split(separator: "=", maxSplits: 1).map(String.init)
            guard parts.count == 2, seen[parts[0]] != nil else { return false }
            seen[parts[0]]!.append(parts[1])
            return true
        }
        var totals: [String: (right: Int, fixed: Int, worse: Int, differing: Int, settled: Int)] = [:]
        var order: [String] = []

        for folder in arguments {
            let screens = try rows(in: folder)
            let texts = screens.flatMap { $0.map(\.text) }
            // The other kingdom is the roster that most of the lines are a name in.
            let others = saved.rosters.filter { $0.value != own }
            guard let foe = others.max(by: { a, b in
                texts.filter { nearest($0, a.value, within: 0.17) != nil }.count < texts.filter { nearest($0, b.value, within: 0.17) != nil }.count
            }) else { continue }

            let (mine, theirs) = (own + seen["own"]!, foe.value + seen["foe"]!)
            // Every reading of every pair, picture by picture.
            var readings: [Slot: [(text: String, confidence: Float)]] = [:]
            var pairs: [War.List: Set<[String]>] = [.attack: [], .defence: []]
            var unknown: [String: Int] = [:]
            // Which pair stands directly above which, list by list.
            var above: [War.List: Set<[String]>] = [.attack: [], .defence: []]
            for screen in screens {
                let rows = Self.rows(screen)
                guard rows.contains(where: { War.isHeading($0.text) }) || rows.filter({ $0.text == "VS" }).count > 1 else { continue }
                var war = War()
                war.read(rows)
                var previous: (list: War.List, players: [String])?
                for battle in war.battles {
                    let found = [battle.attacker, battle.defender].map { text in (text: text, mine: nearest(text, mine, within: 0.5), theirs: nearest(text, theirs, within: 0.5)) }
                    let attack = found[0].mine != nil && found[1].theirs != nil
                    guard attack || found[0].theirs != nil && found[1].mine != nil else {
                        unknown["\(battle.attacker) / \(battle.defender)", default: 0] += 1
                        previous = nil
                        continue
                    }
                    let list: War.List = attack ? .attack : .defence
                    let players = attack ? [found[0].mine!, found[1].theirs!] : [found[1].mine!, found[0].theirs!]
                    pairs[list]!.insert(players)
                    if let previous, previous.list == list { above[list]!.insert(previous.players + players) }
                    previous = (list, players)
                    for (player, text) in zip(players, attack ? [found[0].text, found[1].text] : [found[1].text, found[0].text]) {
                        let confidence = screen.first { $0.text == text }?.confidence ?? 0
                        readings[Slot(player: player, list: list), default: []].append((text, confidence))
                    }
                }
            }

            // What the app keeps: without the rosters, and with them.
            func kept(rosters: Bool) -> [Slot: String] {
                var log = WarLog()
                if rosters { log.learn(saved.rosters) }
                for screen in screens {
                    let rows = Self.rows(screen)
                    guard rows.contains(where: { War.isHeading($0.text) }) || rows.filter({ $0.text == "VS" }).count > 1 else { continue }
                    log.read(rows, at: Date(timeIntervalSince1970: 0), day: "")
                }
                var names: [Slot: String] = [:]
                for line in log.wars.flatMap(\.war.lines) {
                    guard let list = line.list, let player = nearest(line.own, mine, within: 0.5), let other = nearest(line.foe, theirs, within: 0.5) else { continue }
                    (names[Slot(player: player, list: list)], names[Slot(player: other, list: list)]) = (line.own, line.foe)
                }
                return names
            }
            let raw = kept(rosters: false), spelt = kept(rosters: true)

            print("\n== \(folder): against \(foe.key), \(screens.count) pictures, \(unknown.values.reduce(0, +)) pair readings that fit no roster")
            for (pair, times) in unknown.sorted(by: { $0.value > $1.value }).prefix(4) { print("     no roster: \(pair) (\(times))") }

            let players = Set(readings.keys.map(\.player))
            for (label, names) in [("without rosters", raw), ("with rosters", spelt)] {
                for (side, roster) in [("own", mine), ("foe", theirs)] {
                    // A name in both kingdoms' rosters is counted as our own.
                    let both = players.filter { roster.contains($0) && (side == "own" || !mine.contains($0)) }.compactMap { player in
                        names[Slot(player: player, list: .attack)].flatMap { a in names[Slot(player: player, list: .defence)].map { (player, a, $0) } }
                    }
                    let differ = both.filter { $0.1 != $0.2 }
                    print("a) \(label), \(side): \(both.count) players in both lists, \(both.count - differ.count) the same, \(differ.count) differ, \(both.filter { $0.1 == $0.0 && $0.2 == $0.0 }.count) right in both")
                    for (player, attack, defence) in differ { print("     \(player): Attack \"\(attack)\", Defense \"\(defence)\"") }
                }
            }

            let (attack, defence) = (above[.attack]!, above[.defence]!)
            let next = Dictionary(attack.map { (Array($0.prefix(2)), Array($0.suffix(2))) }, uniquingKeysWith: { first, _ in first })
            let against = defence.filter { step in next[Array(step.prefix(2))].map { $0 != Array(step.suffix(2)) } ?? false }.count
            print("b) pairs seen: \(pairs[.attack]!.count) in Attack, \(pairs[.defence]!.count) in Defense, \(pairs[.attack]!.intersection(pairs[.defence]!).count) the same two players in both; a pair directly above another: \(attack.count) such steps in Attack, \(defence.count) in Defense, \(attack.intersection(defence).count) in both, \(against) against each other")

            var distinct: [Int: Int] = [:], commonRight = 0
            func common(_ texts: [String]) -> String { Dictionary(grouping: texts, by: { $0 }).max { ($0.value.count, $1.key) < ($1.value.count, $0.key) }!.key }
            for (slot, read) in readings {
                distinct[Set(read.map(\.text)).count, default: 0] += 1
                commonRight += common(read.map(\.text)) == slot.player ? 1 : 0
            }
            let all = readings.values.flatMap { $0 }
            print("c) \(readings.count) names (player and list), \(all.count) readings; names with 1, 2, ... different readings: \(distinct.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", ")); most common reading right for \(commonRight)")
            let right = readings.map { slot, read in read.filter { $0.text == slot.player }.count }.reduce(0, +)
            print("   readings right: \(right) of \(all.count); confidences: \(Dictionary(grouping: all, by: \.confidence).sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.filter { _ in true }.count)" }.joined(separator: ", "))")

            // d) Each rule gives a name for each slot, and is compared with what the app keeps.
            func every(_ player: String) -> [(text: String, confidence: Float)] { (readings[Slot(player: player, list: .attack)] ?? []) + (readings[Slot(player: player, list: .defence)] ?? []) }
            func sure(_ player: String) -> String? {
                let read = every(player)
                guard let best = read.map(\.confidence).max() else { return nil }
                return common(read.filter { $0.confidence == best }.map(\.text))
            }
            func close(_ name: String, _ player: String, _ within: Double) -> String { nearest(name, mine.contains(player) ? own : foe.value, within: within) ?? name }
            for (base, names) in [("no roster", raw), ("roster", spelt)] {
                var rules: [(String, (Slot, String) -> String)] = [
                    ("as kept now", { _, now in now }),
                    ("most common, both lists", { slot, now in every(slot.player).isEmpty ? now : common(every(slot.player).map(\.text)) }),
                    ("highest confidence", { slot, now in sure(slot.player) ?? now }),
                    ("most common, same list", { slot, now in readings[slot].map { common($0.map(\.text)) } ?? now }),
                ]
                if base == "roster" {
                    rules += [("roster within 1/4", { slot, now in close(now, slot.player, 0.25) }),
                              ("roster within 1/3", { slot, now in close(now, slot.player, 0.34) }),
                              ("most common, then roster", { slot, now in close(every(slot.player).isEmpty ? now : common(every(slot.player).map(\.text)), slot.player, 0.17) }),
                              ("roster within 1/3, else most common in both lists", { slot, now in
                                  nearest(now, mine.contains(slot.player) ? own : foe.value, within: 0.34) ?? (every(slot.player).isEmpty ? now : common(every(slot.player).map(\.text))) }),
                              ("roster name in either list", { slot, now in
                                  [names[Slot(player: slot.player, list: .attack)], names[Slot(player: slot.player, list: .defence)]].contains(slot.player) ? slot.player : now })]
                }
                for (rule, apply) in rules {
                    let key = "\(base): \(rule)"
                    if totals[key] == nil { order.append(key) }
                    var total = totals[key] ?? (0, 0, 0, 0, 0)
                    for (slot, now) in names {
                        let new = apply(slot, now)
                        total.right += new == slot.player ? 1 : 0
                        total.fixed += now != slot.player && new == slot.player ? 1 : 0
                        total.worse += now == slot.player && new != slot.player ? 1 : 0
                        // The names that differ between the lists are counted once, in Attack.
                        guard slot.list == .attack, let other = names[Slot(player: slot.player, list: .defence)], other != now else { continue }
                        total.differing += 1
                        total.settled += new == slot.player && apply(Slot(player: slot.player, list: .defence), other) == slot.player ? 1 : 0
                    }
                    totals[key] = total
                }
                print("   \(base): \(names.count) names kept")
            }
        }

        print("\nd) all folders: names right | set right | made worse | of the names that differ between the lists, right in both")
        for key in order {
            let total = totals[key]!
            print("   \(key): \(total.right) | \(total.fixed) | \(total.worse) | \(total.settled) of \(total.differing)")
        }
    }
}
