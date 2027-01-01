// Draws the two variants of the page Licences (issue #125), on a narrow and a wide phone in the game's look, one
// picture each, in the folder given:
//
//   swiftc -parse-as-library -o local/licences_mock tools/mock_kit.swift tools/licences_mock.swift
//   local/licences_mock local/licences                                       (run from the repository root)
//
// A mock to choose from, not the app's code. The licence texts are read from THIRD-PARTY-NOTICES.md.

import SwiftUI

private let sizes = [CGSize(width: 375, height: 667), CGSize(width: 440, height: 956)]

private struct Project {
    let name, uses, licence: String
    var copyright: [String] = []
    let text: String
}

/// The licence texts are the file's two fenced blocks, in the order the projects have here.
private func projects() -> [Project] {
    let file = (try? String(contentsOfFile: "THIRD-PARTY-NOTICES.md", encoding: .utf8)) ?? ""
    let parts = file.components(separatedBy: "```")
    guard parts.count == 5 else {
        print("THIRD-PARTY-NOTICES.md does not hold two licence texts: run from the repository root")
        exit(1)
    }
    // The file breaks its lines at a fixed width; a phone wraps them itself.
    let texts = [parts[1], parts[3]].map { block in
        // Its lines of dashes are left out.
        block.dropFirst("text".count).components(separatedBy: "\n").filter { !$0.hasPrefix("---") }.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n\n")
            .map { $0.replacingOccurrences(of: "\n", with: " ") }.joined(separator: "\n\n")
    }
    return [
        Project(name: "OrnaCodex (YACO)", uses: "How GoMI assesses an item, and each item’s base stats.", licence: "MIT licence",
                text: texts[0]),
        Project(name: "Typefaces", uses: "The lettering of the game’s look: Cinzel Decorative for headings, Merriweather Sans for the rest.",
                licence: "SIL Open Font License 1.1",
                copyright: ["Copyright (c) 2012 Natanael Gama, with Reserved Font Name ‘Cinzel’", "Copyright 2019 The Merriweather Project Authors"],
                text: texts[1]),
    ]
}

private struct About: View {
    let project: Project
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(project.uses)
            Text(project.licence).font(Game.text(13)).foregroundStyle(.secondary)
            ForEach(project.copyright, id: \.self) { Text($0).font(Game.text(13)).foregroundStyle(.secondary) }
        }
        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 10)
    }
}

private struct Licence: View {
    let text: String
    var body: some View {
        Text(text).font(Game.text(11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 8)
    }
}

/// (a): everything on the one page.
private struct OnePage: View {
    let size: CGSize
    var body: some View {
        Phone(title: "Licences", back: true, size: size) {
            ForEach(projects(), id: \.name) { project in
                Head(title: project.name)
                About(project: project)
                Licence(text: project.text)
            }
        }
    }
}

/// (b): a row a project.
private struct Rows: View {
    let size: CGSize
    var body: some View {
        Phone(title: "Licences", back: true, size: size) {
            ForEach(projects(), id: \.name) { project in
                Row(project.name, .link(""), project.uses + "\n" + project.licence)
            }
        }
    }
}

private struct Opened: View {
    let size: CGSize
    var body: some View {
        let project = projects()[0]
        Phone(title: "OrnaCodex", back: true, size: size) {
            About(project: project)
            Licence(text: project.text)
        }
    }
}

@main struct LicencesMock {
    @MainActor static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        let usage = "usage: licences_mock FOLDER    (run from the repository root)"
        if arguments.contains("-h") || arguments.contains("--help") { return print(usage) }
        guard arguments.count == 1, !arguments[0].hasPrefix("-") else {
            print(usage)
            exit(2)
        }
        try? FileManager.default.createDirectory(atPath: arguments[0], withIntermediateDirectories: true)
        write("\(arguments[0])/a-one-page.png") {
            HStack(alignment: .top, spacing: 30) {
                ForEach(sizes, id: \.width) { size in
                    Captioned(caption: "(a) One page, \(Int(size.width)) points", width: size.width) { OnePage(size: size) }
                }
            }
        }
        write("\(arguments[0])/b-rows.png") {
            HStack(alignment: .top, spacing: 30) {
                ForEach(sizes, id: \.width) { size in
                    Captioned(caption: "(b) A row a project, \(Int(size.width)) points", width: size.width) { Rows(size: size) }
                    Captioned(caption: "(b) A row opened, \(Int(size.width)) points", width: size.width) { Opened(size: size) }
                }
            }
        }
    }
}
