// What a mock of a page is drawn from: the game's look, a phone, its rows and the writing of the picture. Built with the
// mock that uses it, such as tools/notice_mock.swift; not run by itself. A sketch to choose from, not the app's code.

import AppKit
import SwiftUI

// The colours and fonts of App/Theme.swift.
enum Game {
    static let bar = Color(red: 0x1a / 255, green: 0x15 / 255, blue: 0x12 / 255)
    static let rule = Color(red: 0x74 / 255, green: 0x6c / 255, blue: 0x65 / 255)
    static let tint = Color(red: 0x8a / 255, green: 0x80 / 255, blue: 0x78 / 255)
    static func text(_ size: CGFloat) -> Font { .custom("MerriweatherSansRoman-Light", size: size) }
    static func heading(_ size: CGFloat) -> Font { .custom("CinzelDecorative-Bold", size: size) }
}

/// A heading of a section.
struct Head: View {
    let title: String
    var body: some View {
        Text(title).font(Game.heading(16)).frame(maxWidth: .infinity).padding(.vertical, 8).background(Game.bar)
            .overlay(alignment: .top) { Game.rule.frame(height: 1) }.overlay(alignment: .bottom) { Game.rule.frame(height: 1) }
    }
}

/// A row: a caption, an explanation under it, and at the trailing edge a switch, a value or a way on.
struct Row: View {
    enum End { case on, off, value(String), link(String), picker(String), nothing }
    let caption: String
    var detail: String?
    let end: End
    init(_ caption: String, _ end: End = .nothing, _ detail: String? = nil) { (self.caption, self.end, self.detail) = (caption, end, detail) }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(caption)
                Spacer(minLength: 8)
                switch end {
                case .on: knob(true)
                case .off: knob(false)
                case .value(let value): Text(value).foregroundStyle(.secondary)
                case .link(let value):
                    Text(value).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.system(size: 13)).foregroundStyle(.secondary)
                case .picker(let value):
                    Text(value).foregroundStyle(Game.tint)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 12)).foregroundStyle(Game.tint)
                case .nothing: EmptyView()
                }
            }
            if let detail { Text(detail).font(Game.text(12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.horizontal, 16).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Color.white.opacity(0.12).frame(height: 0.5).padding(.leading, 16) }
    }

    private func knob(_ on: Bool) -> some View {
        Capsule().fill(on ? Game.tint : Color.white.opacity(0.18)).frame(width: 51, height: 31)
            .overlay(alignment: on ? .trailing : .leading) { Circle().fill(.white).padding(2) }
    }
}

/// A section's footer.
struct Foot: View {
    let words: String
    init(_ words: String) { self.words = words }
    var body: some View {
        Text(words).font(Game.text(12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 12)
    }
}

/// A page on a phone. One that is longer than the screen is drawn whole, with a line where the screen ends.
struct Phone<Content: View>: View {
    let title: String
    var back = false
    var size = CGSize(width: 402, height: 874)
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "chevron.left").foregroundStyle(Game.tint).opacity(back ? 1 : 0).frame(width: 24)
                Text(title).font(Game.heading(17)).frame(maxWidth: .infinity)
                Spacer().frame(width: 24)
            }
            .padding(.horizontal, 16).padding(.top, 40).padding(.bottom, 14)
            content
            Spacer(minLength: 20)
        }
        .font(Game.text(16)).frame(width: size.width).frame(minHeight: size.height, alignment: .top).background(.black)
        .overlay(alignment: .top) {
            GeometryReader { page in
                if page.size.height > size.height + 1 {
                    VStack(alignment: .trailing, spacing: 0) {
                        Color.orange.frame(height: 2)
                        Text("the screen ends here").font(.system(size: 12)).foregroundStyle(.orange).padding(.trailing, 8)
                    }
                    .offset(y: size.height)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 40)).overlay(RoundedRectangle(cornerRadius: 40).stroke(Game.rule, lineWidth: 2))
    }
}

struct Captioned<Content: View>: View {
    let caption: String
    var width: CGFloat = 402
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(caption).font(.system(size: 17, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                .frame(width: width, alignment: .bottomLeading).frame(minHeight: 66, alignment: .bottomLeading)
            content
        }
    }
}

/// Reads the one argument, draws the sheet and writes it. `name` is the mock's, for the usage line.
@MainActor func draw(_ name: String, _ sheet: () -> some View) {
    let arguments = Array(CommandLine.arguments.dropFirst())
    let usage = "usage: \(name) PICTURE.png    (run from the repository root)"
    if arguments.contains("-h") || arguments.contains("--help") {
        print(usage)
        exit(0)
    }
    guard arguments.count == 1, !arguments[0].hasPrefix("-") else {
        print(usage)
        exit(2)
    }
    write(arguments[0], sheet)
}

/// Once a run: registering a font a second time fails.
@MainActor private let fontsRegistered = ["CinzelDecorative-Bold", "MerriweatherSans"].allSatisfy {
    CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: "App/Fonts/\($0).ttf") as CFURL, .process, nil)
}

/// Draws the sheet with the app's fonts and writes it; ends the run when that fails.
@MainActor func write(_ path: String, _ sheet: () -> some View) {
    guard fontsRegistered else {
        print("font not found in App/Fonts/")
        exit(1)
    }
    let renderer = ImageRenderer(content: sheet().foregroundStyle(.white).padding(34).background(Color(white: 0.32))
        .environment(\.colorScheme, .dark))
    renderer.scale = 1.5
    guard let image = renderer.cgImage, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        print("the picture could not be drawn")
        exit(1)
    }
    do { try png.write(to: URL(fileURLWithPath: path)) } catch {
        print("not written: \(error.localizedDescription)")
        exit(1)
    }
}
