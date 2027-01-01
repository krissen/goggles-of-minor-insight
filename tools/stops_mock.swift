// Draws the variants of the page Scroll-on signal (Settings, Notifications, Scroll-on signal) side by side, with the Swedish of every string:
//
//   swiftc -parse-as-library -o /tmp/stops_mock tools/mock_kit.swift tools/stops_mock.swift
//   /tmp/stops_mock local/stops-mock.png                                    (run from the repository root)
//
// Orange text in the picture is the mock's own remarks, not the app's.

import SwiftUI

let atOnce = "At once: when the picture is taken; the scanning goes on after it. When read: later, when the names are read."
let twice = "Twice: two vibrations, 0.4 seconds apart."
let nothing = "With Nothing, no notice about stops is sent, not even that all are read. You are still told when stops were missed and a list has to be scrolled again."
// Two wordings of the row for a war already read.
let rowA = "Also in a war already read"
let helpA = "Off: no signal at a stop in a war that is already read. On: a signal at each stop until both lists have been seen again."
let rowB = "Signal in a read war"
let helpB = "Off: silent in a war that is already read. On: each stop is signalled until you have scrolled through both lists."

// The strings with their Swedish, in the order of the page.
let words: [(en: String, sv: String)] = [
    ("Scroll-on signal", "Signal att bläddra vidare"),
    ("Nothing", "Inget"),
    ("Silent notice", "Tyst notis"),
    ("Notice with sound", "Notis med ljud"),
    ("Vibration", "Vibration"),
    ("Vibration, once", "Vibration, en gång"),
    ("Vibration, twice", "Vibration, två gånger"),
    ("The signal comes", "Signalen kommer"),
    ("At once", "Direkt"),
    ("When the stop is read", "När stoppet är läst"),
    (atOnce, "Direkt: när bilden är tagen; skanningen fortsätter efteråt. När stoppet är läst: senare, när namnen är lästa."),
    ("Vibration pattern", "Vibrationsmönster"),
    ("Once", "En gång"),
    ("Twice", "Två gånger"),
    (twice, "Två gånger: två vibrationer med 0,4 sekunders mellanrum."),
    (rowA, "Också i ett redan läst krig"),
    (helpA, "Av: ingen signal vid stopp i ett krig som redan är läst. På: en signal vid varje stopp tills båda listorna har setts igen."),
    (rowB, "Signal i ett läst krig"),
    (helpB, "Av: tyst i ett krig som redan är läst. På: varje stopp signaleras tills du har bläddrat igenom båda listorna."),
    (nothing, "Med Inget skickas ingen notis om stopp, inte ens att alla är lästa. Du får ändå veta när stopp har missats och en lista måste bläddras igenom igen."),
]

struct Remark: View {
    let words: String
    init(_ words: String) { self.words = words }
    var body: some View {
        Text(words).font(.system(size: 12)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 10)
    }
}

struct Sheet: View {
    var body: some View {
        HStack(alignment: .top, spacing: 34) {
            Captioned(caption: "A (recommended). Names the case, as the notice War already read does.") {
                Phone(title: "Scroll-on signal", back: true) {
                    Row("Scroll-on signal", .picker("Vibration"))
                    Row("The signal comes", .picker("At once"), atOnce)
                    Row("Vibration pattern", .picker("Once"), twice)
                    Row(rowA, .on, helpA)
                    Foot(nothing)
                    Remark("The row is shown with every scroll-on signal, and not with Nothing:")
                    Row("Scroll-on signal", .picker("Nothing"))
                }
            }
            Captioned(caption: "B. Shorter row name, and the help says what you do.") {
                Phone(title: "Scroll-on signal", back: true) {
                    Row("Scroll-on signal", .picker("Vibration"))
                    Row("The signal comes", .picker("At once"), atOnce)
                    Row("Vibration pattern", .picker("Once"), twice)
                    Row(rowB, .on, helpB)
                    Foot(nothing)
                }
            }
            Captioned(caption: "Swedish", width: 620) {
                VStack(spacing: 0) {
                    ForEach(words, id: \.en) { pair in
                        HStack(alignment: .top, spacing: 12) {
                            Text(pair.en).frame(width: 290, alignment: .leading)
                            Text(pair.sv).frame(width: 290, alignment: .leading)
                        }
                        .font(.system(size: 13)).fixedSize(horizontal: false, vertical: true).padding(.vertical, 5)
                        .overlay(alignment: .bottom) { Color.white.opacity(0.15).frame(height: 0.5) }
                    }
                }
                .padding(14).background(.black, in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }
}

@main struct StopsMock {
    @MainActor static func main() { draw("stops_mock") { Sheet() } }
}
