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

import Foundation
import Vision

struct Seen: Codable { var x, y: Double; var text: String; var confidence: Float }

/// A player's name in one list, in one folder.
struct Slot: Hashable { var player: String; var list: War.List }

@main struct WarNames {
    static func rows(in folder: String) throws -> [[Seen]] {
        let cache = URL(fileURLWithPath: folder + ".rows.json")
        if let data = try? Data(contentsOf: cache) { return try JSONDecoder().decode([[Seen]].self, from: data) }
        let names = try FileManager.default.contentsOfDirectory(atPath: folder).sorted().filter { $0.hasSuffix(".jpg") || $0.hasSuffix(".png") }
        let screens = names.map { name in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            do { try VNImageRequestHandler(url: URL(fileURLWithPath: "\(folder)/\(name)")).perform([request]) } catch { print("\(name): text not read: \(error)") }
            return (request.results ?? []).compactMap { result in
                result.topCandidates(1).first.map { Seen(x: result.boundingBox.midX, y: 1 - result.boundingBox.midY, text: $0.string, confidence: $0.confidence) }
            }
        }
        try JSONEncoder().encode(screens).write(to: cache)
        return screens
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

    static func main() throws {
        var arguments = Array(CommandLine.arguments.dropFirst())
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
                let rows: [War.Row] = screen.map { (x: $0.x, y: $0.y, light: 0.5, text: $0.text) }
                guard rows.contains(where: { $0.text == "KINGDOM WAR" }) || rows.filter({ $0.text == "VS" }).count > 1 else { continue }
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
                    let rows: [War.Row] = screen.map { (x: $0.x, y: $0.y, light: 0.5, text: $0.text) }
                    guard rows.contains(where: { $0.text == "KINGDOM WAR" }) || rows.filter({ $0.text == "VS" }).count > 1 else { continue }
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
