// Draws two ways of telling the player that a saved file could not be read, and the notification of a capture that cannot
// save, in the game's look, one picture a language:
//
//   swiftc -parse-as-library -o local/kept_file_mock tools/mock_kit.swift tools/kept_file_mock.swift
//   local/kept_file_mock local/kept-files                                    (run from the repository root)
//
// A mock to choose from, not the app's code. The dates are invented: 90 days from 1 January 2027.

import AppKit
import SwiftUI

private struct Words {
    let raids, kingdom, war, row, rowDetail, page, what, new, until, update, share, remove, removes, settings, heading, item, since: String
    let start, scans, chosen, app, noticeTitle, notice: String
}

private let english = Words(
    raids: "Raids", kingdom: "Kingdom", war: "War", row: "The app cannot read your saved raids.", rowDetail: "The app keeps the old file until 1 April.",
    page: "Saved raids", what: "The app cannot read your saved raids.", new: "The app started a new file on 1 January.",
    until: "The app keeps the old file until 1 April.", update: "An update might restore your raids before then.",
    share: "Share the file", remove: "Remove the file", removes: "You can remove the old file now. Your new raids stay.",
    settings: "Settings", heading: "Old files", item: "Raids", since: "Kept until 1 April",
    start: "Goggles", scans: "Start capture", chosen: "See the old file behind the gear.", app: "GOGGLES",
    noticeTitle: "Raid not saved: Dracon", notice: "The app cannot read your saved raids. It saves no raid until it can read them.")

private let swedish = Words(
    raids: "Raider", kingdom: "Rike", war: "Krig", row: "Appen kan inte läsa dina sparade raider.", rowDetail: "Appen sparar den gamla filen till 1 april.",
    page: "Sparade raider", what: "Appen kan inte läsa dina sparade raider.", new: "Appen började en ny fil 1 januari.",
    until: "Appen sparar den gamla filen till 1 april.", update: "En uppdatering kan återställa dina raider innan dess.",
    share: "Dela filen", remove: "Ta bort filen", removes: "Du kan ta bort den gamla filen nu. Dina nya raider finns kvar.",
    settings: "Inställningar", heading: "Gamla filer", item: "Raider", since: "Sparas till 1 april",
    start: "Goggles", scans: "Starta skanning", chosen: "Se den gamla filen bakom kugghjulet.", app: "GOGGLES",
    noticeTitle: "Raid inte sparad: Dracon", notice: "Appen kan inte läsa dina sparade raider. Inga raider sparas förrän appen kan läsa dem.")

private let size = CGSize(width: 375, height: 667)

/// A row that leads on, marked as a warning.
private struct Warning: View {
    let words: String
    var detail: String?
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(words).fixedSize(horizontal: false, vertical: true)
                if let detail { Text(detail).font(Game.text(12)).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.system(size: 13)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .overlay(alignment: .bottom) { Color.white.opacity(0.12).frame(height: 0.5).padding(.leading, 16) }
    }
}

private struct Action: View {
    let title: String
    var color = Game.tint
    var body: some View {
        Text(title).foregroundStyle(color).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 11)
            .overlay(alignment: .bottom) { Color.white.opacity(0.12).frame(height: 0.5).padding(.leading, 16) }
    }
}

/// The choice at the top of the Kingdom tab, and an empty Raids page under it.
private struct RaidsPage: View {
    let w: Words
    var body: some View {
        Phone(title: w.kingdom, size: size) {
            Warning(words: w.row, detail: w.rowDetail)
            HStack(spacing: 0) {
                ForEach([w.war, w.raids], id: \.self) { name in
                    Text(name).font(.system(size: 13)).frame(maxWidth: .infinity).padding(.vertical, 6)
                        .background(name == w.raids ? Color(white: 0.4) : .clear, in: Capsule())
                }
            }
            .padding(2).background(Color.white.opacity(0.14), in: Capsule()).padding(16)
            Text("0 orns").font(Game.text(22)).padding(.vertical, 12)
        }
    }
}

private struct Detail: View {
    let w: Words
    var body: some View {
        Phone(title: w.page, back: true, size: size) {
            Foot([w.what, w.new, w.until, w.update].joined(separator: " "))
            Action(title: w.share)
            Action(title: w.remove, color: .red)
            Foot(w.removes)
        }
    }
}

private struct Gear: View {
    let w: Words
    var body: some View {
        Phone(title: w.settings, back: true, size: size) {
            Head(title: w.heading)
            Row(w.item, .value(w.since))
            Foot([w.what, w.new, w.update].joined(separator: " "))
            Action(title: w.share)
            Action(title: w.remove, color: .red)
            Foot(w.removes)
        }
    }
}

private struct Start: View {
    let w: Words
    var body: some View {
        Phone(title: w.start, size: size) {
            Warning(words: w.row, detail: w.chosen)
            Text(w.scans).foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 12).background(Game.tint, in: Capsule()).padding(16)
        }
    }
}

private struct Banner: View {
    let w: Words
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(w.app).font(.system(size: 12)).foregroundStyle(.secondary)
            Text(w.noticeTitle).font(.system(size: 15, weight: .semibold))
            Text(w.notice).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(width: 359, alignment: .leading).background(Color(white: 0.18), in: RoundedRectangle(cornerRadius: 22))
    }
}

private struct Sheet: View {
    let w: Words
    var body: some View {
        VStack(alignment: .leading, spacing: 30) {
            HStack(alignment: .top, spacing: 30) {
                Captioned(caption: "A1. A row on the page whose file it is", width: size.width) { RaidsPage(w: w) }
                Captioned(caption: "A2. A tap on the row", width: size.width) { Detail(w: w) }
            }
            HStack(alignment: .top, spacing: 30) {
                Captioned(caption: "B1. A row on Start", width: size.width) { Start(w: w) }
                Captioned(caption: "B2. A section behind the gear", width: size.width) { Gear(w: w) }
            }
            Captioned(caption: "A and B. The notification of a capture that cannot save (the file is locked, not broken)", width: 780) { Banner(w: w) }
        }
    }
}

@main struct KeptFileMock {
    @MainActor static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        let usage = "usage: kept_file_mock FOLDER    (run from the repository root)"
        if arguments.contains("-h") || arguments.contains("--help") { return print(usage) }
        guard arguments.count == 1, !arguments[0].hasPrefix("-") else {
            print(usage)
            exit(2)
        }
        try? FileManager.default.createDirectory(atPath: arguments[0], withIntermediateDirectories: true)
        write("\(arguments[0])/en.png") { Sheet(w: english) }
        write("\(arguments[0])/sv.png") { Sheet(w: swedish) }
    }
}
