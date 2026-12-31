// Draws the variants of the page Stops (Settings, Notices, Stops) side by side, with the Swedish of every string:
//
//   swiftc -parse-as-library -o /tmp/stops_mock tools/mock_kit.swift tools/stops_mock.swift
//   /tmp/stops_mock local/stops-mock.png                                    (run from the repository root)
//
// Orange text in the picture is the mock's own remarks, not the app's.

import SwiftUI

let atOnce = "At once: when the picture is taken; the scanning goes on after it. When read: later, when the names are read."
let twice = "Twice: two vibrations, 0.4 seconds apart."
let nothing = "With Nothing, no notice about stops is sent, not even that all are read. You are still told when stops were missed and a list has to be scrolled again."
let warRead = "Off: only the notice. On: the phone also vibrates three times when both lists are complete."

// The strings with their Swedish, in the order of the page.
let words: [(en: String, sv: String)] = [
    ("Stops", "Stopp"),
    ("Stop signal", "Stoppsignal"),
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
    ("Vibrate when the war is read", "Vibrera när kriget är läst"),
    (warRead, "Av: bara notisen. På: telefonen vibrerar också tre gånger när båda listorna är klara."),
    (nothing, "Med Inget skickas ingen notis om stopp, inte ens att alla är lästa. Du får ändå veta när stopp har missats och en lista måste bläddras igenom igen."),
]

/// A choice in a list where all are seen, with a tick at the chosen one.
struct Choice: View {
    let name: String
    let chosen: Bool
    init(_ name: String, _ chosen: Bool = false) { (self.name, self.chosen) = (name, chosen) }
    var body: some View {
        Row(name).overlay(alignment: .trailing) {
            if chosen { Image(systemName: "checkmark").foregroundStyle(Game.tint).padding(.trailing, 16) }
        }
    }
}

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
            Captioned(caption: "A (recommended). A menu for each choice. Rows that do nothing are not shown.") {
                Phone(title: "Stops", back: true) {
                    Row("Stop signal", .picker("Vibration"))
                    Row("The signal comes", .picker("At once"), atOnce)
                    Row("Vibration pattern", .picker("Once"), twice)
                    Foot(nothing)
                    Remark("With Silent notice or Notice with sound, the pattern is not shown:")
                    Row("Stop signal", .picker("Silent notice"))
                    Row("The signal comes", .picker("At once"), atOnce)
                    Remark("With Nothing, as it is until the player chooses:")
                    Row("Stop signal", .picker("Nothing"))
                }
            }
            Captioned(caption: "B. Every choice in sight, one tap each. The pattern is part of the signal, so no row comes and goes but the time.") {
                Phone(title: "Stops", back: true) {
                    Head(title: "Stop signal")
                    Choice("Nothing")
                    Choice("Silent notice")
                    Choice("Notice with sound")
                    Choice("Vibration, once", true)
                    Choice("Vibration, twice")
                    Foot(nothing)
                    Head(title: "The signal comes")
                    Choice("At once", true)
                    Choice("When the stop is read")
                    Foot(atOnce)
                    Remark("The second part is not shown with Nothing.")
                }
            }
            Captioned(caption: "C. As A, with the idea of three vibrations when the war is read. The idea can be added to B as well.") {
                Phone(title: "Stops", back: true) {
                    Row("Stop signal", .picker("Vibration"))
                    Row("The signal comes", .picker("At once"), atOnce)
                    Row("Vibration pattern", .picker("Once"), twice)
                    Row("Vibrate when the war is read", .off, warRead)
                    Foot(nothing)
                    Remark("An idea, not decided. The last switch would be there with every stop signal, also Nothing, since it is not about a stop. Its other place is under The war is read on the page Notices.")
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
