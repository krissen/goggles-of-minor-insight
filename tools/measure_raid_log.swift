// Measures what a long raid count costs: reading and writing raids.json for one raid more, and what the Raids page
// adds up, with invented raids spread over the three years up to now (issue #119). A Mac's time; a phone is slower.
//
//   swiftc -O -parse-as-library -o local/measure_raid_log Sources/GogglesCore/*.swift tools/measure_raid_log.swift
//   local/measure_raid_log [raids]                                  (50000 raids without a number)
//
// Each time is the median of five runs. The file is written to a temporary folder and removed.

import Foundation

// The package's catalog looks for its bundle, which this build has none of; nothing here reads the catalog.
extension Bundle { static var module: Bundle { .main } }

@main struct MeasureRaidLog {
    /// Names and costs of raids the app has counted; every fifth raid is a Duo.
    static let kinds = [("DRACON", 650), ("FOMOR", 650), ("SCRUUG", 1300), ("ARISEN EBON SCRUUG", 5300), ("ARISEN MORRIGAN", 10300)]

    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        let usage = "usage: measure_raid_log [raids]"
        if arguments.contains("-h") || arguments.contains("--help") { return print(usage) }
        let count = arguments.first.map { Int($0) ?? 0 } ?? 50_000
        guard arguments.count <= 1, count > 0 else {
            print(usage)
            exit(2)
        }

        let calendar = Calendar.current, now = Date()
        var log = RaidLog()
        let step = 3 * 365 * 86400 / Double(count)
        for i in 0..<count {
            let (raid, cost) = kinds[(i * 7 + i / 11) % kinds.count]
            _ = log.add(.init(date: now.addingTimeInterval(-Double(count - 1 - i) * step), raid: raid, cost: cost, duo: i % 5 == 0), calendar: calendar)
        }
        log.reset(at: now.addingTimeInterval(-30 * 86400))

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("measure_raid_log-\(ProcessInfo.processInfo.processIdentifier)")
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("raids.json")

        try! JSONEncoder().encode(log).write(to: file, options: .atomic)
        let data = try! Data(contentsOf: file)
        print("\(count) raids over three years, raids.json \(String(format: "%.1f", Double(data.count) / 1e6)) MB")
        var read = RaidLog()
        let before = footprint()
        time("read the file (at the app's start)") { read = try! JSONDecoder().decode(RaidLog.self, from: Data(contentsOf: file)) }
        print("memory for the log as read, about \(String(format: "%.0f", max(0, footprint() - before))) MB")
        time("save one raid more, as RaidStore.update") {
            var changed = try! JSONDecoder().decode(RaidLog.self, from: Data(contentsOf: file))
            let old = changed
            _ = changed.add(.init(date: now, raid: "DRACON", cost: 650), calendar: calendar)
            if changed != old { try! JSONEncoder().encode(changed).write(to: folder.appendingPathComponent("next.json"), options: .atomic) }
        }
        time("of which: writing") { try! JSONEncoder().encode(read).write(to: folder.appendingPathComponent("next.json"), options: .atomic) }
        // A week and a month that are over, so that each is whole.
        let past = now.addingTimeInterval(-45 * 86400)
        time("days of a whole week") { _ = read.days(.week, of: past, calendar: calendar) }
        time("days of a whole month") { _ = read.days(.month, of: past, calendar: calendar) }
        time("days of every raid") { _ = Dictionary(grouping: read.entries) { calendar.startOfDay(for: $0.date) } }
        time("spans (period and earlier periods)") { _ = read.spans }
        time("sum of every raid") { _ = RaidLog.orns(read.entries) }
        time("Total: its sum and rows, once each time the log changes") {
            let counted = read.counted
            _ = (RaidLog.orns(counted), RaidLog.kinds(counted, keeping: 10))
        }
        time("rows of one day, at each drawing") {
            for (_, entries) in read.days(.day, of: past, calendar: calendar) { _ = RaidLog.kinds(entries.reversed()) }
        }
        time("rows of one month, at each drawing") { _ = RaidLog.kinds(read.days(.month, of: past, calendar: calendar).flatMap(\.entries)) }
        time("Start's row (lastRead)") { _ = read.lastRead }
        // The same log as a binary property list, to say whether another format would do.
        let binary = PropertyListEncoder()
        binary.outputFormat = .binary
        let packed = try! binary.encode(read)
        print("as a binary property list \(String(format: "%.1f", Double(packed.count) / 1e6)) MB")
        time("read it") { _ = try! PropertyListDecoder().decode(RaidLog.self, from: packed) }
        time("write it") { try! binary.encode(read).write(to: folder.appendingPathComponent("next.plist"), options: .atomic) }
    }

    static func time(_ what: String, _ run: () -> Void) {
        let runs = (0..<5).map { _ in
            let start = DispatchTime.now().uptimeNanoseconds
            run()
            return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
        }.sorted()
        print("\(what): \(String(format: "%.1f", runs[2])) ms")
    }

    /// The process's memory as iOS counts it, in MB.
    static func footprint() -> Double {
        var info = task_vm_info_data_t()
        var size = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &size) }
        }
        return Double(info.phys_footprint) / 1e6
    }
}
