// Draws the variants of the settings for notices side by side in one picture, with the Swedish of every string:
//
//   swiftc -parse-as-library -o /tmp/notice_mock tools/mock_kit.swift tools/notice_mock.swift
//   /tmp/notice_mock local/notice-mock.png                                  (run from the repository root)
//
// Orange text and lines in the picture are the mock's own remarks, not the app's.

import SwiftUI

// The strings of the mock with their Swedish, in the order the table gives them.
let words: [(en: String, sv: String)] = [
    ("Settings", "Inställningar"),
    ("Notices", "Notiser"),
    ("Items", "Föremål"),
    ("Player record", "Player Record"),
    ("Kingdom war", "Kingdom war"),
    ("Raids", "Raider"),
    ("Item notice", "Föremålsnotis"),
    ("Off: no notice; the name still goes to the keyboard. On: a notice for each item.", "Av: ingen notis; namnet går ändå till tangentbordet. På: en notis för varje föremål."),
    ("Record notice", "Notis om Player Record"),
    ("Off: saved without a notice. On: a notice when the record is saved.", "Av: sparas utan notis. På: en notis när Player Record är sparat."),
    ("War notices", "Krigsnotiser"),
    ("Off: no notice of the war. On: the notices chosen for it.", "Av: inga notiser om kriget. På: de notiser du valt för det."),
    ("War notice choices", "Val för krigsnotiser"),
    ("The scan starts", "Skanningen börjar"),
    ("Off: no notice. On: a notice when the war page is seen.", "Av: ingen notis. På: en notis när krigssidan syns."),
    ("A list is read", "En lista är läst"),
    ("Off: no notice. On: Attack or Defense is read, go on with the other.", "Av: ingen notis. På: Attack eller Defense är läst, fortsätt med den andra."),
    ("The war is read", "Kriget är läst"),
    ("Off: no notice. On: a notice when both lists are complete.", "Av: ingen notis. På: en notis när båda listorna är klara."),
    ("A read war is seen again", "Ett läst krig visas igen"),
    ("Off: no notice. On: a notice of new outcomes, or that nothing is new.", "Av: ingen notis. På: en notis om nya utfall, eller om att inget är nytt."),
    ("Nothing new, said again after", "Inget nytt, sägs igen efter"),
    ("Stops", "Stopp"),
    ("Stop signal", "Stoppsignal"),
    ("Nothing", "Inget"),
    ("Silent notice", "Tyst notis"),
    ("Notice with sound", "Notis med ljud"),
    ("Vibration", "Vibration"),
    ("The signal comes", "Signalen kommer"),
    ("At once", "Direkt"),
    ("When the stop is read", "När stoppet är läst"),
    ("Pattern", "Mönster"),
    ("Once, Twice, Three times", "En gång, Två gånger, Tre gånger"),
    ("At once: as soon as the page is still. When read: a little later, and the stop is then sure to be kept.", "Direkt: så fort sidan står stilla. När stoppet är läst: lite senare, och då är stoppet säkert sparat."),
    ("Raid notice", "Raidnotis"),
    ("Off: counted without a notice; mark a Duo under Raids. On: a notice with the Duo button.", "Av: räknas utan notis; markera Duo under Raider. På: en notis med Duo-knappen."),
    ("Some, All, Off", "Vissa, Alla, Av"),
    ("A stopped capture is told unless you stop it in Goggles. “Scroll again” is sent while War notices is on.", "Att fångsten stoppat meddelas om du inte stoppar den i Goggles. ”Skrolla igen” skickas när Krigsnotiser är på."),
    ("iOS has notices off", "iOS har notiserna av"),
    ("Open iOS Settings", "Öppna iOS-inställningar"),
    ("Capture stopped", "Fångsten har stoppat"),
    ("Start it again in Goggles.", "Starta den igen i Goggles."),
]

let itemsHelp = words[7].en, recordHelp = words[9].en, warHelp = words[11].en, raidHelp = words[35].en, problems = words[37].en

/// The choices for the war, the same on a page of their own and in the long page.
struct WarRows: View {
    var body: some View {
        Row("The scan starts", .on, words[14].en)
        Row("A list is read", .on, words[16].en)
        Row("The war is read", .on, words[18].en)
        Row("A read war is seen again", .on, words[20].en)
        Row("Nothing new, said again after", .picker("1 hr"))
        Row("Stops", .link("Nothing"))
    }
}

/// Shown only when the phone does not let the app's notices through.
struct Refused: View {
    var body: some View {
        Text("only when iOS refuses:").font(.system(size: 12)).foregroundStyle(.orange).padding(.top, 8)
        Row("iOS has notices off", .nothing)
        Row("Open iOS Settings").foregroundStyle(Game.tint)
    }
}

struct Sheet: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 34) {
            HStack(alignment: .top, spacing: 34) {
                Captioned(caption: "A. One Notices page, behind one row in Settings. Everything but the stops on it.") {
                    Phone(title: "Notices", back: true) {
                        Head(title: "Items")
                        Row("Item notice", .on, itemsHelp)
                        Head(title: "Player record")
                        Row("Record notice", .on, recordHelp)
                        Head(title: "Kingdom war")
                        Row("War notices", .on, warHelp)
                        WarRows()
                        Head(title: "Raids")
                        Row("Raid notice", .on, raidHelp)
                        Foot(problems)
                        Refused()
                    }
                }
                Captioned(caption: "B (recommended). One switch for each part. The war's choices and the stops on pages of their own.") {
                    Phone(title: "Notices", back: true) {
                        Row("Item notice", .on, itemsHelp)
                        Row("Record notice", .on, recordHelp)
                        Row("War notices", .on, warHelp)
                        Row("War notice choices", .link("All"))
                        Row("Stops", .link("Nothing"))
                        Row("Raid notice", .on, raidHelp)
                        Foot(problems)
                        Refused()
                    }
                }
                Captioned(caption: "C. No Notices page: each section of Settings gets its switch. Choices lie where the part is set.") {
                    Phone(title: "Settings", back: true) {
                        Head(title: "Name template")
                        Row("Item notice", .on, itemsHelp)
                        Row("Quality in a range", .picker("Lowest"))
                        Row("Empty the field before…", .off)
                        Head(title: "Kingdom war")
                        Row("Scan the war stop by stop", .on)
                        Row("Still for", .picker("0.3 sec"))
                        Row("Stillness limit", .picker("0.5%"))
                        Row("War notices", .on, warHelp)
                        Row("War notice choices", .link("All"))
                        Row("Stops", .link("Nothing"))
                        Row("Share the CSV as a file", .off)
                        Row("Share the Markdown table…", .off)
                        Head(title: "Raids")
                        Row("Raid notice", .on, raidHelp)
                        Row("Calendar", .on)
                        Row("Periods", .off)
                        Row("New raids as Duo", .off)
                        Head(title: "Player record")
                        Row("Record notice", .on, recordHelp)
                        Row("Save place with measurements", .off)
                        Foot(problems)
                    }
                }
                Captioned(caption: "Swedish", width: 620) { Table() }
            }
            HStack(alignment: .top, spacing: 34) {
                Captioned(caption: "B and C: War notice choices. The row before says All, Some or Off.") {
                    Phone(title: "War notices", back: true) {
                        Row("The scan starts", .on, words[14].en)
                        Row("A list is read", .on, words[16].en)
                        Row("The war is read", .on, words[18].en)
                        Row("A read war is seen again", .on, words[20].en)
                        Row("Nothing new, said again after", .picker("1 hr"))
                    }
                }
                Captioned(caption: "All variants: Stops, as it is until the player chooses.") {
                    Phone(title: "Stops", back: true) {
                        Row("Stop signal", .picker("Nothing"))
                        Text("the page is reached only while Scan the war stop by stop is on").font(.system(size: 12)).foregroundStyle(.orange).padding(16)
                    }
                }
                Captioned(caption: "All variants: Stops with a signal. The second row is shown with any signal, Pattern only with Vibration.") {
                    Phone(title: "Stops", back: true) {
                        Row("Stop signal", .picker("Vibration"))
                        Row("The signal comes", .picker("At once"))
                        Row("Pattern", .picker("Twice"))
                        Foot(words[33].en)
                    }
                }
                Captioned(caption: "New: a capture that stops is told over the game, unless you stop it in Goggles.") {
                    HStack(spacing: 10) {
                        Image(systemName: "eyeglasses").font(.system(size: 20)).frame(width: 38, height: 38)
                            .background(Game.bar, in: RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Capture stopped").font(.system(size: 15, weight: .semibold))
                            Text("Start it again in Goggles.").font(.system(size: 15))
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14).frame(width: 380).background(Color(white: 0.2), in: RoundedRectangle(cornerRadius: 24))
                }
            }
        }
    }
}

struct Table: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(words, id: \.en) { pair in
                HStack(alignment: .top, spacing: 12) {
                    Text(pair.en).frame(width: 290, alignment: .leading)
                    Text(pair.sv).frame(width: 290, alignment: .leading)
                }
                .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true).padding(.vertical, 4)
                .overlay(alignment: .bottom) { Color.white.opacity(0.15).frame(height: 0.5) }
            }
        }
        .padding(14).background(.black, in: RoundedRectangle(cornerRadius: 14))
    }
}

@main struct NoticeMock {
    @MainActor static func main() { draw("notice_mock") { Sheet() } }
}
