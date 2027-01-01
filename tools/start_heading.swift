// Draws the heading of Start with the three ways to set the rest of the app's full name under or beside Goggles, on a
// narrow and a wide phone in the game's look, and the recommended one with the longest status text in Swedish. Prints
// how wide the one-line variant is against the room beside the logo. Without a simulator:
//
//   swiftc -parse-as-library -o local/start_heading tools/mock_kit.swift tools/start_heading.swift
//   local/start_heading local/start-heading.png                             (run from the repository root)
//
// The margins are this tool's: 16 points on each side of a plain list's row on the narrow phone, 20 on the wide one.

import AppKit
import SwiftUI

private let phones: [(name: String, width: CGFloat, margin: CGFloat)] = [("iPhone SE", 375, 16), ("iPhone 17 Pro Max", 440, 20)]
private let rest = "of Minor Insight"
/// The longest fixed status there is; what was read from screenshots can be longer still.
private let longest = "Det här bygget saknar föremålskatalog. Se Building i README."
private let recommended = Variant.c

private enum Variant: String, CaseIterable {
    case a = "A. Own line, heading typeface 11 pt. Goggles 22 pt, status 13 pt."
    case b = "B. Same line and baseline, heading typeface 13 pt. Goggles 22 pt, status 13 pt."
    case c = "C. Own line, body typeface 11 pt, dimmed. Goggles 22 pt, status 13 pt."
}

private struct Heading: View {
    let variant: Variant
    var status = "Idle"
    let width, margin: CGFloat

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSImage(contentsOfFile: "App/Assets.xcassets/Logo.imageset/logo-dark.png") ?? NSImage())
                .interpolation(.none).resizable().frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading) {
                switch variant {
                case .a: name; Text(rest).font(Game.heading(11))
                case .b: HStack(alignment: .firstTextBaseline, spacing: 6) { name; Text(rest).font(Game.heading(13)) }.lineLimit(1)
                case .c: name; Text(rest).font(Game.text(11)).foregroundStyle(.secondary)
                }
                Text(status).font(Game.text(13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, margin).padding(.vertical, 12).frame(width: width).background(.black)
    }

    private var name: some View { Text("Goggles").font(Game.heading(22)) }
}

private struct Sheet: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Variant.allCases, id: \.self) { variant in
                Text(variant.rawValue).font(.system(size: 15, weight: .semibold)).padding(.top, 10)
                row(variant)
            }
            Text("\(String(recommended.rawValue.prefix(1))), recommended, with the longest status in Swedish").font(.system(size: 15, weight: .semibold)).padding(.top, 10)
            row(recommended, status: longest)
        }
    }

    private func row(_ variant: Variant, status: String = "Idle") -> some View {
        HStack(alignment: .top, spacing: 16) {
            ForEach(phones, id: \.name) { phone in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(phone.name), \(Int(phone.width)) points").font(.system(size: 13))
                    Heading(variant: variant, status: status, width: phone.width, margin: phone.margin)
                }
            }
        }
    }
}

@main struct StartHeading {
    @MainActor static func main() {
        draw("start_heading") {
            func wide(_ text: String, _ size: CGFloat) -> CGFloat {
                (text as NSString).size(withAttributes: [.font: NSFont(name: "CinzelDecorative-Bold", size: size)!]).width
            }
            for phone in phones {
                let line = wide("Goggles", 22) + 6 + wide(rest, 13)
                let room = phone.width - 2 * phone.margin - 56 - 12
                print("\(phone.name): B: \(Int(line.rounded(.up))) of \(Int(room)) points, \(line <= room ? "fits" : "does not fit")")
            }
            return Sheet()
        }
    }
}
