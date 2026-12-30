// Which of the War page's two tabs, Attack and Defense, is the chosen one? Measures how light the two buttons are
// beside their words, on frames that tools/replay/record.py has cut and read:
//
//   swiftc -O -parse-as-library Sources/GogglesCore/War.swift tools/measure_tabs.swift -o local/replay/measure_tabs
//   local/replay/measure_tabs local/replay/rec/*-10fps
//
// Standard output has a line per War screen: folder, frame, then the grey (0 to 255) of each tab word found, or "-".
// Standard error sums them up by folder.

import CoreImage
import Foundation

private struct Read: Codable { let box: [Double]; let string: String }

@main enum MeasureTabs {
    static func main() throws {
        // -h and --help say how to run it; any other argument with "-" that is not known is refused, before anything is read or written.
        if let flag = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("-") }) {
            let help = !Set(CommandLine.arguments).isDisjoint(with: ["-h", "--help"])
            print("usage: measure_tabs FOLDER...")
            if !help { print("unknown argument \(flag)") }
            exit(help ? 0 : 2)
        }
        let context = CIContext()
        for folder in CommandLine.arguments.dropFirst().map({ URL(fileURLWithPath: $0) }) {
            var screens = 0, counts = [0, 0, 0], told: [Double] = [], others: [Double] = []
            let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".jpg") }.sorted()
            for name in names {
                let frame = folder.appendingPathComponent(name)
                guard let data = try? Data(contentsOf: frame.appendingPathExtension("vision")) else { continue }
                let rows = try JSONDecoder().decode([Read].self, from: data)
                guard rows.contains(where: { $0.string == "KINGDOM WAR" }) || rows.filter({ $0.string == "VS" }).count > 1,
                      let image = CIImage(contentsOf: frame) else { continue }
                let (width, height) = (Int(image.extent.width), Int(image.extent.height))
                var grey = [UInt8](repeating: 0, count: width * height)
                context.render(image, toBitmap: &grey, rowBytes: width, bounds: image.extent, format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())
                let values = ["Attack", "Defense"].map { word -> Int? in
                    guard let row = rows.first(where: { War.same($0.string, word, cut: false) }) else { return nil }
                    return War.tabGrey(x: row.box[0] + row.box[2] / 2, y: 1 - row.box[1] - row.box[3] / 2, in: grey, width: width, height: height)
                }
                screens += 1
                counts[values.compactMap { $0 }.count] += 1
                if let attack = values[0], let defence = values[1] {
                    told.append(Double(max(attack, defence)))
                    others.append(Double(min(attack, defence)))
                }
                print(folder.lastPathComponent, name, values.map { $0.map(String.init) ?? "-" }.joined(separator: " "), separator: "\t")
            }
            let range = { (all: [Double]) in all.isEmpty ? "-" : "\(Int(all.min()!))-\(Int(all.max()!))" }
            let line = "\(folder.lastPathComponent): \(screens) War screens, both tabs \(counts[2]), one \(counts[1]), none \(counts[0]); lighter \(range(told)), darker \(range(others)), least margin \(zip(told, others).map { Int($0 - $1) }.min() ?? 0)\n"
            FileHandle.standardError.write(Data(line.utf8))
        }
    }
}
