// Draws the variants of the page that counts kingdom raids, and of its notice, side by side in one picture:
//
//   swift tools/raid_mock.swift local/raid-mock.png
//   swift tools/raid_mock.swift --notice local/raid-notice.png    the notice held down, with its two buttons
//
// A sketch to choose from, in the game's look with the app's own fonts. It is not the app's code: the pages are drawn
// by the app itself with tools/preview_pages.sh once they are built. The raids and the sums are invented.

import AppKit
import SwiftUI

var arguments = Array(CommandLine.arguments.dropFirst())
let usage = "usage: swift tools/raid_mock.swift [--notice] PICTURE.png"
if arguments.contains("-h") || arguments.contains("--help") {
    print(usage)
    exit(0)
}
let onlyNotice = arguments.first == "--notice"
if onlyNotice { arguments.removeFirst() }
guard arguments.count == 1, !arguments[0].hasPrefix("-") else {
    print(usage)
    exit(2)
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
for name in ["CinzelDecorative-Bold", "MerriweatherSans"] {
    guard CTFontManagerRegisterFontsForURL(root.appendingPathComponent("App/Fonts/\(name).ttf") as CFURL, .process, nil) else {
        print("font not found: \(name)")
        exit(1)
    }
}

// The colours and fonts of App/Theme.swift.
let bar = Color(red: 0x1a / 255, green: 0x15 / 255, blue: 0x12 / 255)
let rule = Color(red: 0x74 / 255, green: 0x6c / 255, blue: 0x65 / 255)
let accent = Color(red: 0x8a / 255, green: 0x80 / 255, blue: 0x78 / 255)
func text(_ size: CGFloat) -> Font { .custom("MerriweatherSansRoman-Light", size: size) }
func heading(_ size: CGFloat) -> Font { .custom("CinzelDecorative-Bold", size: size) }

struct Raid {
    let name, when: String
    let cost: Int
    var two = false, berserk = false
}
let raids = [Raid(name: "Dracon", when: "10:41", cost: 650, berserk: true), Raid(name: "Fomor", when: "10:32", cost: 650, two: true),
             Raid(name: "Scruug", when: "09:58", cost: 1300)]
let before = [Raid(name: "Arisen Morrigan", when: "20:15", cost: 10300, two: true), Raid(name: "Dracon", when: "19:50", cost: 650)]

func number(_ value: Int) -> String {
    let format = NumberFormatter()
    (format.numberStyle, format.groupingSeparator) = (.decimal, " ")
    return format.string(from: value as NSNumber)!
}

struct Head: View {
    let title: String
    var body: some View {
        Text(title).font(heading(17)).frame(maxWidth: .infinity).padding(.vertical, 10).background(bar)
            .overlay(alignment: .top) { rule.frame(height: 1) }.overlay(alignment: .bottom) { rule.frame(height: 1) }
    }
}

struct Line: View {
    let name, value: String
    var detail: String?
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                if let detail { Text(detail).font(text(13)).foregroundStyle(.secondary) }
            }
            Spacer()
            Text(value).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .overlay(alignment: .bottom) { Color.white.opacity(0.12).frame(height: 0.5).padding(.leading, 16) }
    }

    init(_ name: String, _ value: String, detail: String? = nil) { (self.name, self.value, self.detail) = (name, value, detail) }
    init(_ raid: Raid, day: String? = nil) {
        let marks = [day, raid.when, raid.berserk ? "berserk" : nil, raid.two ? "by two, \(number(raid.cost)) in all" : nil]
        self.init(raid.name, number(raid.two ? raid.cost / 2 : raid.cost), detail: marks.compactMap { $0 }.joined(separator: " · "))
    }
}

struct Segments: View {
    let names: [String], chosen: Int
    var body: some View {
        HStack(spacing: 0) {
            ForEach(names.indices, id: \.self) { at in
                Text(names[at]).font(text(13)).frame(maxWidth: .infinity).padding(.vertical, 7)
                    .background(at == chosen ? Color.white.opacity(0.28) : .clear, in: Capsule())
            }
        }
        .padding(2).background(Color.white.opacity(0.12), in: Capsule()).padding(.horizontal, 16).padding(.vertical, 10)
    }
}

struct Outlined: View {
    let title: String
    var body: some View {
        Text(title).foregroundStyle(accent).frame(maxWidth: .infinity).padding(.vertical, 12)
            .background(Capsule().strokeBorder(accent)).padding(.horizontal, 16).padding(.vertical, 8)
    }
}

struct Phone<Content: View>: View {
    let title: String, tabs: [(name: String, symbol: String)], open: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer().frame(width: 24)
                Text(title).font(heading(17)).frame(maxWidth: .infinity)
                Image(systemName: "gearshape").foregroundStyle(accent).frame(width: 24)
            }
            .padding(.horizontal, 16).padding(.top, 40).padding(.bottom, 14)
            content
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                ForEach(tabs, id: \.name) { tab in
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol).font(.system(size: 19)).frame(height: 22)
                        Text(tab.name).font(.system(size: 10))
                    }
                    .foregroundStyle(tab.name == open ? accent : .white).frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 10).background(Color.white.opacity(0.09), in: Capsule()).padding(.horizontal, 16).padding(.bottom, 20)
        }
        .font(text(17)).frame(width: 402, height: 874).background(.black)
        .clipShape(RoundedRectangle(cornerRadius: 40)).overlay(RoundedRectangle(cornerRadius: 40).stroke(rule, lineWidth: 2))
    }
}

struct Banner: View {
    let title, detail: String
    var actions: [String] = []
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "eyeglasses").font(.system(size: 20)).frame(width: 38, height: 38)
                    .background(bar, in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .semibold))
                    Text(detail).font(.system(size: 15))
                }
                Spacer(minLength: 0)
            }
            .padding(14).background(Color(white: 0.2), in: RoundedRectangle(cornerRadius: 24))
            if !actions.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(actions, id: \.self) { action in
                        if action != actions[0] { Color.white.opacity(0.15).frame(height: 0.5) }
                        Text(action).font(.system(size: 17)).padding(14)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).background(Color(white: 0.2), in: RoundedRectangle(cornerRadius: 24))
            }
        }
        .frame(width: 380)
    }
}

struct Captioned<Content: View>: View {
    let caption: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(caption).font(.system(size: 17, weight: .semibold)).frame(width: 402, height: 66, alignment: .bottomLeading)
            content
        }
    }
}

struct Sheet: View {
    private let four = [("Start", "eyeglasses"), ("Inventory", "backpack"), ("Record", "chart.line.uptrend.xyaxis"), ("Kingdom", "shield.lefthalf.filled")]
    private var five: [(String, String)] { four + [("Raids", "flame")] }

    var body: some View {
        VStack(alignment: .leading, spacing: 34) {
            HStack(alignment: .top, spacing: 34) {
                Captioned(caption: "A. A tab of its own. The count runs until the player starts a new period; earlier periods are kept.") {
                    Phone(title: "Raids", tabs: five, open: "Raids") {
                        Head(title: "This period")
                        VStack(spacing: 4) {
                            Text("8 075 orns").font(text(34))
                            Text("5 raids since 22 December").font(text(13)).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 14)
                        Outlined(title: "Start a new period")
                        Head(title: "Raids")
                        ForEach(raids.indices, id: \.self) { Line(raids[$0], day: "Today") }
                        ForEach(before.indices, id: \.self) { Line(before[$0], day: "Yesterday") }
                        Head(title: "Earlier periods")
                        Line("8–21 December", "11 200", detail: "14 raids")
                    }
                }
                Captioned(caption: "B. Under Kingdom, beside the war. Own switch in the settings; with one of the two on, no choice at the top.") {
                    Phone(title: "Kingdom", tabs: four, open: "Kingdom") {
                        Segments(names: ["War", "Raids"], chosen: 1)
                        Head(title: "Orns")
                        Line("Today", "2 275", detail: "3 raids")
                        Line("This week", "8 075", detail: "5 raids")
                        Line("This month", "18 625", detail: "19 raids")
                        Head(title: "Raids")
                        ForEach(raids.indices, id: \.self) { Line(raids[$0], day: "Today") }
                        ForEach(before.indices, id: \.self) { Line(before[$0], day: "Yesterday") }
                    }
                }
                Captioned(caption: "C. A tab of its own, by the calendar: day, week or month, each day with its sum. Nothing to start or end.") {
                    Phone(title: "Raids", tabs: five, open: "Raids") {
                        Segments(names: ["Day", "Week", "Month"], chosen: 1)
                        HStack {
                            Image(systemName: "chevron.left").foregroundStyle(accent)
                            VStack(spacing: 4) {
                                Text("8 075 orns").font(text(28))
                                Text("28 December – 3 January · 5 raids").font(text(13)).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            Image(systemName: "chevron.right").foregroundStyle(accent.opacity(0.35))
                        }
                        .padding(16)
                        Head(title: "Today")
                        Line("3 raids", "2 275").bold()
                        ForEach(raids.indices, id: \.self) { Line(raids[$0]) }
                        Head(title: "Yesterday")
                        Line("2 raids", "5 800").bold()
                        ForEach(before.indices, id: \.self) { Line(before[$0]) }
                    }
                }
            }
            HStack(alignment: .top, spacing: 34) {
                Captioned(caption: "Notice 1. As it comes over the game, then held down: iOS shows the button only then.") {
                    Banner(title: "Raid counted: Dracon", detail: "650 orns. 2 275 today.")
                    Banner(title: "Raid counted: Dracon", detail: "650 orns. 2 275 today.", actions: ["Started by two"])
                }
                Captioned(caption: "Notice 2. Says how to mark it, for a player who does not know that a notice can be held.") {
                    Banner(title: "Raid counted: Dracon, 650 orns", detail: "Hold this notice if two started it.")
                    Banner(title: "Raid counted: Dracon, 650 orns", detail: "Hold this notice if two started it.", actions: ["Started by two"])
                }
                Captioned(caption: "Notice 3. When the page is set to take new raids as started by two, the button is the other way round.") {
                    Banner(title: "Raid counted: Dracon", detail: "325 of 650 orns, by two. 1 950 today.")
                    Banner(title: "Raid counted: Dracon", detail: "325 of 650 orns, by two. 1 950 today.", actions: ["Started alone"])
                }
            }
        }
        .foregroundStyle(.white).padding(34).background(Color(white: 0.32)).environment(\.colorScheme, .dark)
    }
}

/// The notice held down: the first button marks this raid only, the second changes what new raids are taken to be.
struct NoticeSheet: View {
    private let variants: [(caption: String, alone: [String], two: [String])] = [
        ("1. Both start with what changes, and end with how far it goes.", ["By two, this raid", "By two, from now on"], ["Alone, this raid", "Alone, from now on"]),
        ("2. Whole sentences.", ["Two started this raid", "Two start every raid"], ["I started this raid alone", "I start every raid alone"]),
        ("3. The second names the setting.", ["Started by two", "Count new raids as by two"], ["Started alone", "Count new raids as alone"]),
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 34) {
            ForEach(variants, id: \.caption) { variant in
                Captioned(caption: variant.caption) {
                    Text("New raids are taken as started alone").font(.system(size: 13)).foregroundStyle(.secondary)
                    Banner(title: "Raid started: Dracon", detail: "650 orns. 2 275 today.", actions: variant.alone)
                    Text("New raids are taken as started by two").font(.system(size: 13)).foregroundStyle(.secondary).padding(.top, 14)
                    Banner(title: "Raid started: Dracon", detail: "325 of 650 orns, by two. 1 950 today.", actions: variant.two)
                }
            }
        }
        .foregroundStyle(.white).padding(34).background(Color(white: 0.32)).environment(\.colorScheme, .dark)
    }
}

MainActor.assumeIsolated {
    let renderer = ImageRenderer(content: onlyNotice ? AnyView(NoticeSheet()) : AnyView(Sheet()))
    renderer.scale = 1.5
    guard let image = renderer.cgImage, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        print("the picture could not be drawn")
        exit(1)
    }
    do { try png.write(to: URL(fileURLWithPath: arguments[0])) } catch {
        print("not written: \(error.localizedDescription)")
        exit(1)
    }
}
