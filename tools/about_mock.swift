// Draws the page About (behind the gear, issue #71) as App/About.swift has it, kept like it by hand, in the game's look:
//
//   swiftc -parse-as-library -o local/about_mock tools/mock_kit.swift tools/about_mock.swift
//   local/about_mock local/about-mock.png                                   (run from the repository root)
//
// A drawing, not a picture of the app: tools/preview_pages.sh takes those in the simulator.

import AppKit
import SwiftUI

/// The name as the heading of Start has it.
private struct Name: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSImage(contentsOfFile: "App/Assets.xcassets/Logo.imageset/logo-dark.png") ?? NSImage())
                .interpolation(.none).resizable().frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: -2) {
                Text("Goggles").font(Game.heading(22))
                Text(verbatim: "of Minor Insight").font(Game.heading(11))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.bottom, 14)
    }
}

private struct Words: View {
    let words: String
    var body: some View {
        Text(words).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.bottom, 14)
    }
}

private func link(_ caption: String) -> some View { Row(caption).foregroundStyle(Game.tint) }

/// A row that copies or leads away, with its sign at the end.
private struct Contact: View {
    let name, value, sign: String
    var body: some View {
        HStack {
            Text(name).foregroundStyle(Game.tint)
            Spacer()
            Text(value).foregroundStyle(.secondary)
            Image(systemName: sign).foregroundStyle(Game.tint)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .overlay(alignment: .bottom) { Color.white.opacity(0.12).frame(height: 0.5).padding(.leading, 16) }
    }
}

private struct About: View {
    var body: some View {
        Phone(title: "About", back: true) {
            Name()
            Words(words: "GoMI is a companion app for Orna. It reads your screen and tells you whether an item is gomi (Japanese: trash) or ornate. Its keyboard can insert the name for you (199% Gnome's Hat). GoMI also keeps your player record, your kingdom's wars and the raids you start. Everything happens on your phone.")
            Head(title: "Who makes it")
            Words(words: "I am Kristian Niemi (IGN: ShaidarHaran). Made the app to scratch my own, highly subjective itches. Maybe you\u{2019}ll find some of it useful, too?")
                .padding(.top, 10)
            Head(title: "Help")
            link("Documentation")
            link("Report a fault")
            link("Source code")
            Foot("All faults in the app are mine. I will gladly fix them if I hear of them.")
            Head(title: "Contact")
            Contact(name: "Discord", value: "krissen.", sign: "doc.on.doc")
            Contact(name: "Reddit", value: "u/krisniem", sign: "arrow.up.right")
            Contact(name: "Bluesky", value: "@hurlumhei.bsky.social", sign: "arrow.up.right")
            Contact(name: "Email", value: "goggles.gomi.app@gmail.com", sign: "arrow.up.right")
            Head(title: "Thanks to")
            Row("YACO (OrnaCodex), 67au", .nothing, "Assessment formulas and base stats. MIT licence.")
            Row("Orna Fight Tracker, Pokrzywnik", .nothing, "The list of element words.")
            Row("Cinzel Decorative, Merriweather Sans", .nothing, "Typefaces. SIL Open Font License 1.1.")
            link("Licences")
            link("Privacy")
            Contact(name: "Version", value: "0.1.0", sign: "doc.on.doc")
            Foot("A fan project, not affiliated with Northern Forge Studios. The game, its names and its art belong to them. GoMI is free software under the MIT licence.")
        }
    }
}

@main struct AboutMock {
    @MainActor static func main() {
        draw("about_mock") { Captioned(caption: "About, drawn") { About() } }
    }
}
