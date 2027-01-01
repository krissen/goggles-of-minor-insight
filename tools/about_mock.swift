// Draws the variants of the page About (behind the gear, issue #71) on a narrow and a wide phone, in the game's look
// and in the system's light one, with the row that leads to it, and prints every string with its Swedish:
//
//   swiftc -parse-as-library -o local/about_mock tools/mock_kit.swift tools/about_mock.swift
//   local/about_mock local/about-mock.png                                   (run from the repository root)
//
// A mock to choose from, not the app's code. The margins and the system look's colours are this tool's. The dictionary
// entry is JMdict's word for word, as in the README, and stays in English in the Swedish app.

import AppKit
import SwiftUI

private let name = "Goggles of Minor Insight"
private let short = (en: "GoMI for short", sv: "Kallas GoMI")
private let word = "ごみ (ゴミ, 塵)"
private let meaning = "noun: rubbish, trash, garbage, refuse, litter"
private let example = (jpn: "彼女は玄関のごみをはいた。", eng: "She swept the dirt from the porch.")
private let sifts = (en: "The app helps you sift through gomi and ornates, trash and gold.", sv: "Appen hjälper dig att sålla bland gomi och ornates, skräp och guld.")
private let credit = (
    en: "Dictionary entry from [JMdict](https://www.edrdg.org/wiki/index.php/JMdict-EDICT_Dictionary_Project) by the Electronic Dictionary Research and Development Group, [CC BY-SA 4.0](https://www.edrdg.org/edrdg/licence.html). Example sentence from [Tatoeba](https://tatoeba.org/en/sentences/show/90216), [CC BY 2.0 FR](https://creativecommons.org/licenses/by/2.0/fr/).",
    sv: "Uppslaget kommer från [JMdict](https://www.edrdg.org/wiki/index.php/JMdict-EDICT_Dictionary_Project) av Electronic Dictionary Research and Development Group, [CC BY-SA 4.0](https://www.edrdg.org/edrdg/licence.html). Exempelmeningen kommer från [Tatoeba](https://tatoeba.org/en/sentences/show/90216), [CC BY 2.0 FR](https://creativecommons.org/licenses/by/2.0/fr/).")
private let rows = (about: (en: "About", sv: "Om appen"), code: (en: "Source code", sv: "Källkod"), docs: (en: "Documentation", sv: "Dokumentation"),
                    version: (en: "Version", sv: "Version"), sources: (en: "Sources and licences", sv: "Källor och licenser"))

private struct Style {
    let dark: Bool
    var ground: Color { dark ? .black : Color(red: 0.95, green: 0.95, blue: 0.97) }
    var card: Color { dark ? .black : .white }
    var ink: Color { dark ? .white : .black }
    var tint: Color { dark ? Game.tint : Color(red: 0, green: 0.48, blue: 1) }
    func text(_ size: CGFloat) -> Font { dark ? Game.text(size) : .system(size: size) }
    func heading(_ size: CGFloat) -> Font { dark ? Game.heading(size) : .system(size: size, weight: .bold) }
}

private enum Variant: String, CaseIterable {
    case a = "A: list, the credit under the entry"
    case b = "B: centred, the entry as the page"
    case c = "C: short page, the credit on a page of its own"
}

private struct Logo: View {
    let side: CGFloat
    var body: some View {
        Image(nsImage: NSImage(contentsOfFile: "App/Assets.xcassets/Logo.imageset/logo.png") ?? NSImage())
            .interpolation(.none).resizable().frame(width: side, height: side).clipShape(RoundedRectangle(cornerRadius: side / 5))
    }
}

/// A section: cards in the system's look, ruled rows on the ground in the game's.
private struct Block<Content: View>: View {
    let style: Style
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(style.card, in: RoundedRectangle(cornerRadius: style.dark ? 0 : 20))
            .overlay(alignment: .top) { if style.dark { Game.rule.frame(height: 1) } }
            .padding(.horizontal, style.dark ? 0 : 16)
    }
}

private struct Line: View {
    let style: Style
    let caption: String
    var value: String?
    var chevron = false
    var link = false
    var body: some View {
        HStack {
            Text(caption).foregroundStyle(link ? style.tint : style.ink)
            Spacer(minLength: 8)
            if let value { Text(value).foregroundStyle(style.ink.opacity(0.5)) }
            if chevron { Image(systemName: "chevron.right").font(.system(size: 13)).foregroundStyle(style.ink.opacity(0.4)) }
        }
        .font(style.text(16)).padding(.horizontal, 16).padding(.vertical, 12)
        .overlay(alignment: .bottom) { style.ink.opacity(0.12).frame(height: 0.5).padding(.leading, 16) }
    }
}

private struct Entry: View {
    let style: Style
    var centred = false
    var body: some View {
        VStack(alignment: centred ? .center : .leading, spacing: 6) {
            Text(word).font(style.text(centred ? 26 : 19))
            Text("gomi").font(style.text(15)).italic()
            Text(meaning).font(style.text(14))
            Text(example.jpn).font(style.text(14)).padding(.top, 6)
            Text(example.eng).font(style.text(14)).foregroundStyle(style.ink.opacity(0.6))
        }
        .multilineTextAlignment(centred ? .center : .leading).fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: centred ? .center : .leading).padding(16)
    }
}

private struct Note: View {
    let style: Style
    let words: String
    var centred = false
    var body: some View {
        Text(LocalizedStringKey(words)).font(style.text(12)).foregroundStyle(style.ink.opacity(0.55)).tint(style.tint)
            .multilineTextAlignment(centred ? .center : .leading).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: centred ? .center : .leading).padding(.horizontal, style.dark ? 16 : 32)
    }
}

private struct Links: View {
    let style: Style
    var sources = false
    var body: some View {
        Block(style: style) {
            Line(style: style, caption: rows.code.en, link: true)
            Line(style: style, caption: rows.docs.en, link: true)
            if sources { Line(style: style, caption: rows.sources.en, chevron: true) }
            Line(style: style, caption: rows.version.en, value: "0.1.0")
        }
    }
}

/// A phone's screen with the page's title; what is longer than the screen is drawn whole, with the fold marked.
private struct Screen<Content: View>: View {
    let style: Style
    let size: CGSize
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Image(systemName: "chevron.left").foregroundStyle(style.tint).frame(width: 24)
                Text(title).font(style.heading(17)).frame(maxWidth: .infinity)
                Spacer().frame(width: 24)
            }
            .padding(.horizontal, 16).padding(.top, 36)
            content
            Spacer(minLength: 24)
        }
        .frame(width: size.width).frame(minHeight: size.height, alignment: .top).fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(style.ink).background(style.ground).environment(\.colorScheme, style.dark ? .dark : .light)
        .overlay(alignment: .top) {
            GeometryReader { page in
                if page.size.height > size.height + 1 { Color.orange.frame(height: 2).offset(y: size.height) }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 32)).overlay(RoundedRectangle(cornerRadius: 32).stroke(Game.rule, lineWidth: 2))
    }
}

private struct About: View {
    let variant: Variant
    let style: Style
    let size: CGSize

    var body: some View {
        Screen(style: style, size: size, title: rows.about.en) {
            switch variant {
            case .a:
                HStack(spacing: 12) {
                    Logo(side: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name).font(style.heading(20)).fixedSize(horizontal: false, vertical: true)
                        Text(short.en).font(style.text(13)).foregroundStyle(style.ink.opacity(0.55))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                VStack(spacing: 6) {
                    Block(style: style) { Entry(style: style) }
                    Note(style: style, words: credit.en)
                    Note(style: style, words: sifts.en)
                }
                Links(style: style)
            case .b:
                VStack(spacing: 8) {
                    Logo(side: 96)
                    Text(name).font(style.heading(22)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    Text(short.en).font(style.text(13)).foregroundStyle(style.ink.opacity(0.55))
                }
                .padding(.horizontal, 24)
                Block(style: style) { Entry(style: style, centred: true) }
                Note(style: style, words: sifts.en, centred: true)
                Links(style: style)
                Note(style: style, words: credit.en, centred: true)
            case .c:
                VStack(spacing: 8) {
                    Logo(side: 72)
                    Text(name).font(style.heading(20)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 24)
                Block(style: style) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("ごみ gomi").font(style.text(19))
                        Text(meaning).font(style.text(14))
                    }
                    .padding(16)
                }
                Note(style: style, words: sifts.en)
                Links(style: style, sources: true)
            }
        }
    }
}

/// The foot of the page behind the gear, where the row stands last.
private struct Gear: View {
    let style: Style
    var body: some View {
        VStack(spacing: 14) {
            Text("Settings").font(style.heading(17)).padding(.top, 18)
            Block(style: style) { Line(style: style, caption: "Export all data", link: true); Line(style: style, caption: "Import data", link: true) }
            Block(style: style) { Line(style: style, caption: "Diagnostics", chevron: true) }
            Block(style: style) { Line(style: style, caption: rows.about.en, chevron: true) }
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(.orange, lineWidth: 2))
        }
        .padding(.bottom, 20).frame(width: 375)
        .foregroundStyle(style.ink).background(style.ground).environment(\.colorScheme, style.dark ? .dark : .light)
        .clipShape(RoundedRectangle(cornerRadius: 24)).overlay(RoundedRectangle(cornerRadius: 24).stroke(Game.rule, lineWidth: 2))
    }
}

private struct Sheet: View {
    private let looks: [(caption: String, size: CGSize, dark: Bool)] = [
        ("375 points, game's look", CGSize(width: 375, height: 667), true), ("375 points, system, light", CGSize(width: 375, height: 667), false),
        ("440 points, game's look", CGSize(width: 440, height: 956), true), ("440 points, system, light", CGSize(width: 440, height: 956), false)]

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            ForEach(Variant.allCases, id: \.self) { variant in
                Text(variant.rawValue).font(.system(size: 28, weight: .bold))
                HStack(alignment: .top, spacing: 28) {
                    ForEach(looks, id: \.caption) { look in
                        Captioned(caption: look.caption, width: look.size.width) { About(variant: variant, style: Style(dark: look.dark), size: look.size) }
                    }
                }
            }
            Text("The row: last behind the gear, in a section of its own. The orange line on a phone is where its screen ends.")
                .font(.system(size: 22, weight: .bold))
            HStack(alignment: .top, spacing: 28) { Gear(style: Style(dark: true)); Gear(style: Style(dark: false)) }
        }
    }
}

@main struct AboutMock {
    @MainActor static func main() {
        draw("about_mock") {
            for (en, sv) in [rows.about, rows.code, rows.docs, rows.version, rows.sources, short, sifts, credit] { print("en: \(en)\nsv: \(sv)\n") }
            return Sheet()
        }
    }
}
