// Draws variants of the rows under "The app scans for" on Start, each in all its states, with the Swedish of every text:
//
//   swiftc -parse-as-library -o local/start_mock tools/mock_kit.swift tools/start_mock.swift
//   local/start_mock local/start-mock.png                                   (run from the repository root)
//
// Orange text in the picture is the mock's own remarks, not the app's. The names and numbers are invented.

import SwiftUI

/// What one row says in its states. `left` is nil for a row that has no unfinished state.
struct Scanned {
    let name, prompt, read, when: String
    var left: (what: String, when: String)?
}
let rows = [
    Scanned(name: "Items", prompt: "Open an item in your inventory.", read: "172% Asgard Helmet", when: "today 14:20",
            left: ("Balor Helmet has no quality yet. Scroll slowly down to Slots in the game.", "today 14:32")),
    Scanned(name: "Player record", prompt: "Open Player Record in the game, under Achievements, and scroll to the end.", read: "57 values", when: "yesterday",
            left: ("The ranks are read. Scroll Player Record to its end in the game.", "today")),
    Scanned(name: "Kingdom war", prompt: "Open your kingdom's War page and scroll Attack and Defense to their ends.", read: "SOUTHMARCH, 13 pairs in each list", when: "yesterday 20:10",
            left: ("Attack is read. Scroll Defense to its end in the game.", "today 14:05")),
    Scanned(name: "Kingdom raids", prompt: "Open a raid of your kingdom, wait until its cost shows, and start it.", read: "Dracon, 650 orns", when: "28 Dec 10:41"),
]

let words: [(en: String, sv: String)] = [
    ("172% Asgard Helmet", "172% Asgard Helmet"),
    ("57 values", "57 värden"),
    ("SOUTHMARCH, 13 pairs in each list", "SOUTHMARCH, 13 par i varje lista"),
    ("Dracon, 650 orns", "Dracon, 650 orns"),
    ("Balor Helmet has no quality yet. Scroll slowly down to Slots in the game.", "Balor Helmet har ingen kvalitet än. Bläddra långsamt ner till Slots i spelet."),
    ("The ranks are read. Scroll Player Record to its end in the game.", "Placeringarna är lästa. Bläddra Player Record till slutet i spelet."),
    ("Attack is read. Scroll Defense to its end in the game.", "Attack är läst. Bläddra Defense till slutet i spelet."),
    ("Defense is read. Scroll Attack to its end in the game.", "Defense är läst. Bläddra Attack till slutet i spelet."),
    ("Scroll Attack and Defense to their ends in the game.", "Bläddra Attack och Defense till slutet i spelet."),
    ("Scroll Attack again in the game: it has fewer pairs than Defense.", "Bläddra igenom Attack igen i spelet: där är färre par än i Defense."),
    ("today 14:32", "idag 14:32"),
    ("yesterday", "igår"),
]

enum Variant { case sentence, trailing, both }
enum State { case nothing, read, left }

struct ScanRow: View {
    let row: Scanned
    let state: State
    let variant: Variant

    var body: some View {
        let left = state == .left ? row.left : nil
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(row.name)
                Spacer(minLength: 8)
                if variant == .trailing, state != .nothing { Text(left?.when ?? row.when).font(Game.text(13)).foregroundStyle(.secondary) }
                Image(systemName: "chevron.right").font(.system(size: 13)).foregroundStyle(.secondary)
            }
            if state == .nothing {
                small(row.prompt)
            } else {
                if left == nil || variant == .both { small(variant == .trailing ? row.read : "\(row.read), \(row.when)") }
                if let left {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: "exclamationmark.circle.fill").font(.system(size: 12)).foregroundStyle(.orange)
                        small(left.what).foregroundStyle(.white)
                    }
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Color.white.opacity(0.12).frame(height: 0.5).padding(.leading, 16) }
    }

    private func small(_ words: String) -> some View {
        Text(words).font(Game.text(12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// The section of the page three times over, once for each state.
struct States: View {
    let variant: Variant
    var body: some View {
        VStack(spacing: 0) {
            block("Nothing read yet, as today but for the arrow", .nothing)
            block("Read: what was read last, and when", .read)
            block("Unfinished: what is left to do in the game. Raids have no such state.", .left)
        }
        .font(Game.text(16)).frame(width: 402).padding(.bottom, 14).background(.black, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private func block(_ remark: String, _ state: State) -> some View {
        Text(remark).font(.system(size: 12)).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 8)
        Head(title: "The app scans for")
        ForEach(rows, id: \.name) { ScanRow(row: $0, state: state, variant: variant) }
    }
}

struct Sheet: View {
    var body: some View {
        HStack(alignment: .top, spacing: 34) {
            Captioned(caption: "A. One line under the name, with the time last. What is left takes its place.") { States(variant: .sentence) }
            Captioned(caption: "B (recommended). The time stands at the right in every row. What is left takes the place of what was read.") { States(variant: .trailing) }
            Captioned(caption: "C. As A, but the last finished reading stays, with what is left of the newest under it.") { States(variant: .both) }
            Captioned(caption: "Swedish. The texts for nothing read yet are those of today.", width: 520) {
                VStack(spacing: 0) {
                    ForEach(words, id: \.en) { pair in
                        HStack(alignment: .top, spacing: 12) {
                            Text(pair.en).frame(width: 240, alignment: .leading)
                            Text(pair.sv).frame(width: 240, alignment: .leading)
                        }
                        .font(.system(size: 13)).fixedSize(horizontal: false, vertical: true).padding(.vertical, 6)
                        .overlay(alignment: .bottom) { Color.white.opacity(0.15).frame(height: 0.5) }
                    }
                }
                .padding(14).background(.black, in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }
}

@main struct StartMock {
    @MainActor static func main() { draw("start_mock") { Sheet() } }
}
