// Draws the rows under "The app scans for" on Start in all their states, at the standard text size and at the largest,
// in English and in Swedish, without a simulator:
//
//   swiftc -parse-as-library -o local/start_rows App/ScanRow.swift tools/mock_kit.swift tools/start_rows.swift
//   local/start_rows local/start-rows.png                                   (run from the repository root)
//
// The rows are the app's own view. What stands around them, and the text sizes, are this tool's: the Mac has no text
// size to follow, so the largest is the 53 and 44 points that iOS gives 17 and 13. The names and numbers are invented.

import SwiftUI

private extension EnvironmentValues { @Entry var largest = false }

/// In place of those in App/Theme.swift, which need the phone.
private struct Sized: ViewModifier {
    @Environment(\.largest) private var largest
    func body(content: Content) -> some View { content.font(Game.text(largest ? 44 : 13)) }
}
extension View {
    func lookFont(_ style: Font.TextStyle) -> some View { modifier(Sized()) }
    func bareButton() -> some View { buttonStyle(.plain) }
}

struct Words {
    let head, items, record, war: String
    let prompts, read, left, whenRead, whenLeft: [String]
}
let english = Words(
    head: "The app scans for", items: "Items", record: "Player record", war: "Kingdom war",
    prompts: ["Open an item in your inventory.", "Open Player Record in the game, under Achievements, and scroll to the end.", "Open your kingdom's War page and scroll Attack and Defense to their ends."],
    read: ["172% Asgard Helmet", "57 values", "SOUTHMARCH, 13 pairs in each list"],
    left: ["Balor Helmet has no quality yet. Scroll slowly down to Slots in the game.", "The ranks are read. Scroll Player Record to its end in the game.", "Attack is read. Scroll Defense to its end in the game."],
    whenRead: ["today 14:20", "28 Dec", "yesterday 20:10"], whenLeft: ["today 14:32", "today 14:30", "today 14:05"])
let swedish = Words(
    head: "Appen skannar efter", items: "Föremål", record: "Spelarstatistik", war: "Kingdom War",
    prompts: ["Öppna ett föremål i ditt inventarie.", "Öppna Player Record i spelet, under Achievements, och bläddra till slutet.", "Öppna rikets sida War och bläddra Attack och Defense till slutet."],
    read: ["172% Asgard Helmet", "57 värden", "SOUTHMARCH, 13 par i varje lista"],
    left: ["Balor Helmet har ingen kvalitet än. Bläddra långsamt ned till Slots i spelet.", "Placeringarna är lästa. Bläddra Player Record till slutet i spelet.", "Attack är läst. Bläddra Defense till slutet i spelet."],
    whenRead: ["idag 14:20", "28 dec.", "igår 20:10"], whenLeft: ["idag 14:32", "idag 14:30", "idag 14:05"])

/// The section three times over: nothing read, read and unfinished.
struct States: View {
    let words: Words
    let largest: Bool

    var body: some View {
        VStack(spacing: 0) {
            block(words.prompts, nil, left: false)
            block(words.read, words.whenRead, left: false)
            block(words.left, words.whenLeft, left: true)
        }
        .font(Game.text(largest ? 53 : 17)).environment(\.largest, largest)
        .frame(width: 402).padding(.vertical, 14).background(.black, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private func block(_ texts: [String], _ when: [String]?, left: Bool) -> some View {
        Head(title: words.head)
        ForEach(0..<3) { at in
            ScanRow(name: LocalizedStringKey([words.items, words.record, words.war][at]), text: texts[at], when: when?[at], isLeft: left) {}
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .overlay(alignment: .bottom) { Color.white.opacity(0.12).frame(height: 0.5).padding(.leading, 16) }
        }
        Spacer().frame(height: 24)
    }
}

struct Sheet: View {
    var body: some View {
        HStack(alignment: .top, spacing: 34) {
            Captioned(caption: "Standard text size") { States(words: english, largest: false) }
            Captioned(caption: "Swedish") { States(words: swedish, largest: false) }
            Captioned(caption: "Largest text size") { States(words: english, largest: true) }
            Captioned(caption: "Largest, Swedish") { States(words: swedish, largest: true) }
        }
    }
}

@main struct StartRows {
    @MainActor static func main() { draw("start_rows") { Sheet() } }
}
