// Draws where the app can say that a list of the war is left to read, for a player who switches to Goggles with a war read
// in part, side by side with the Swedish:
//
//   swiftc -parse-as-library -o local/half_war_mock tools/mock_kit.swift tools/half_war_mock.swift
//   local/half_war_mock local/half-war-mock.png                             (run from the repository root)

import SwiftUI

let left = "Attack is read. Defense is not read to its end: scroll it to its end in the game."
let howTo = "Open your kingdom's War page and scroll Attack and Defense to their ends."
let words: [(en: String, sv: String)] = [
    (left, "Attack är läst. Defense är inte läst till slutet: bläddra dit i spelet."),
    ("Kingdom war read in part", "Kingdom War läst till en del"),
]

/// A row whose explanation is what is left to do, with the sign of it.
struct Left: View {
    let caption: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(caption)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.circle.fill").font(.system(size: 12)).foregroundStyle(.orange)
                Text(left).font(Game.text(12)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Color.white.opacity(0.12).frame(height: 0.5).padding(.leading, 16) }
    }
}

struct Start<War: View>: View {
    var bar = false
    @ViewBuilder let war: War
    var body: some View {
        Phone(title: "Orna Goggles") {
            Row("Stop capture", .nothing, "Capturing. Switch to Orna.")
            Head(title: "The app scans for")
            Row("Items", .nothing, "Open an item in your inventory.")
            Row("Player record", .nothing, "Open Player Record in the game, under Achievements, and scroll to the end.")
            war
        }
        .overlay(alignment: .top) {
            if bar {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                    Text(left).font(Game.text(12)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "xmark")
                }
                .padding(12).background(Game.bar, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Game.rule)).padding(.horizontal, 12).padding(.top, 40)
            }
        }
    }
}

struct Sheet: View {
    var body: some View {
        HStack(alignment: .top, spacing: 34) {
            Captioned(caption: "A (recommended). On Start, where the player lands: the row Kingdom war says what is left, until it is read.") {
                Start { Left(caption: "Kingdom war") }
            }
            Captioned(caption: "B. At the top of the page Kingdom, over the war. Seen only by those who open it.") {
                Phone(title: "Kingdom war") {
                    Left(caption: "Kingdom war read in part")
                    Head(title: "Attack")
                    Row("Alder", .value("Won"))
                    Row("Cedar", .value("Lost"))
                    Head(title: "Defense")
                    Row("Birch", .value("No action"))
                }
            }
            Captioned(caption: "C. The app's own notice over the page, gone after 5 seconds. It lies where the phone's notice comes.") {
                Start(bar: true) { Row("Kingdom war", .nothing, howTo) }
            }
            Captioned(caption: "Swedish", width: 480) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(words, id: \.en) { Text($0.en).font(.system(size: 13)); Text($0.sv).font(.system(size: 13)).foregroundStyle(.secondary) }
                }
                .frame(width: 440, alignment: .leading).padding(14).background(.black, in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }
}

@main struct HalfWarMock {
    @MainActor static func main() { draw("half_war_mock") { Sheet() } }
}
