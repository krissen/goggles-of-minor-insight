// Draws the heading of Start with the app's full name and its short one, on a narrow and a wide phone in the game's
// look, and prints how wide each name is on one line against the room beside the logo. Without a simulator:
//
//   swiftc -parse-as-library -o local/start_heading tools/mock_kit.swift tools/start_heading.swift
//   local/start_heading local/start-heading.png                             (run from the repository root)
//
// The margins are this tool's: 16 points on each side of a plain list's row on the narrow phone, 20 on the wide one.

import AppKit
import SwiftUI

private let phones: [(name: String, width: CGFloat, margin: CGFloat)] = [("iPhone SE", 375, 16), ("iPhone 17 Pro Max", 440, 20)]
private let names = ["Goggles of Minor Insight", "Goggles"]

private struct Heading: View {
    let name: String
    let width, margin: CGFloat

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSImage(contentsOfFile: "App/Assets.xcassets/Logo.imageset/logo.png") ?? NSImage())
                .interpolation(.none).resizable().frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading) {
                Text(name).font(Game.heading(22))
                Text("Idle").font(Game.text(13)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, margin).padding(.vertical, 12).frame(width: width).background(.black)
    }
}

private struct Sheet: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(phones, id: \.name) { phone in
                ForEach(names, id: \.self) { name in
                    Text("\(phone.name), \(Int(phone.width)) points").font(.system(size: 15, weight: .semibold))
                    Heading(name: name, width: phone.width, margin: phone.margin)
                }
            }
        }
    }
}

@main struct StartHeading {
    @MainActor static func main() {
        draw("start_heading") {
            let font = NSFont(name: "CinzelDecorative-Bold", size: 22)!
            for phone in phones {
                for name in names {
                    let wide = (name as NSString).size(withAttributes: [.font: font]).width
                    let room = phone.width - 2 * phone.margin - 56 - 12
                    print("\(phone.name): \(name): \(Int(wide.rounded(.up))) of \(Int(room)) points, \(wide <= room ? "one line" : "wraps")")
                }
            }
            return Sheet()
        }
    }
}
