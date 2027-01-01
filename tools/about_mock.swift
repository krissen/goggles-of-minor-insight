// Draws two variants of the page About (behind the gear, issue #71), short and fuller, in the game's look:
//
//   swiftc -parse-as-library -o local/about_mock tools/mock_kit.swift tools/about_mock.swift
//   local/about_mock local/about-mock.png                                   (run from the repository root)
//
// A mock to choose from, not the app's code; the texts are English only until one is chosen. What the sources do not say
// is written as [MISSING: …] in orange.

import AppKit
import SwiftUI

private struct Missing: View {
    let what: String
    var body: some View {
        Text("[MISSING: \(what)]").font(Game.text(12)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 6)
    }
}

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

private let what = "GoMI is my companion app for Orna. It reads your screen and tells how good an item is, gomi (trash) or gold, and its keyboard types the name for you. GoMI also keeps your player record and your kingdom's wars and raids."
private let fan = "A fan project, not affiliated with Northern Forge Studios."
private var privacy: some View {
    VStack(spacing: 0) {
        link("Privacy")
        Missing(what: "a privacy policy; App Review 5.1.1 asks for one")
    }
}

private struct Short: View {
    var body: some View {
        Phone(title: "About", back: true) {
            Name()
            Words(words: what)
            Row("Made by", .value("Kristian Niemi"))
            Row("Version", .value("0.1.0"))
            link("Documentation")
            link("Report a fault")
            link("Source code")
            privacy
            link("Sponsor me on GitHub")
            Foot("Formulas and base stats from YACO (OrnaCodex) by 67au. \(fan)")
        }
    }
}

private struct Full: View {
    var body: some View {
        Phone(title: "About", back: true) {
            Name()
            Words(words: what + " Everything happens on your phone.")
            Head(title: "Who makes it")
            Words(words: "I am Kristian Niemi (krissen), a player. I built GoMI to scratch my personal, highly subjective needs, and I share it with other players.")
                .padding(.top, 10)
            Missing(what: "a line about you, in your words")
            Head(title: "Help")
            link("Documentation")
            link("Report a fault")
            Foot("All faults in the app are mine. I will gladly fix them if I hear of them.")
            link("Source code")
            Head(title: "Support")
            link("Sponsor me on GitHub")
            Foot("A gift, entirely optional.")
            Head(title: "Thanks to")
            Row("YACO (OrnaCodex), 67au", .nothing, "Assessment formulas and base stats. MIT licence.")
            Row("Orna Fight Tracker, Pokrzywnik", .nothing, "The list of element words.")
            Row("Cinzel Decorative, Merriweather Sans", .nothing, "Typefaces. SIL Open Font License 1.1.")
            link("Licences")
            privacy
            Row("Version", .value("0.1.0"))
            Foot("\(fan) The game, its names and its art belong to them. GoMI is free software under the MIT licence.")
        }
    }
}

@main struct AboutMock {
    @MainActor static func main() {
        draw("about_mock") {
            HStack(alignment: .top, spacing: 34) {
                Captioned(caption: "A: short") { Short() }
                Captioned(caption: "B: fuller") { Full() }
            }
        }
    }
}
