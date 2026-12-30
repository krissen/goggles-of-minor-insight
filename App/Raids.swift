import Foundation
import GogglesCore

/// The kingdom raids the player has started, kept in a file like the wars.
enum RaidStore {
    private static let lock = NSLock()
    private static let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("raids.json")

    static func load() -> RaidLog {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(RaidLog.self, from: $0) } ?? RaidLog()
    }

    /// Frames are read on one queue and files are imported on another, so a change reads and writes the file in one go.
    @discardableResult
    static func update(_ change: (inout RaidLog) -> Void) -> RaidLog {
        lock.lock()
        defer { lock.unlock() }
        var log = load()
        let before = log
        change(&log)
        do {
            if log != before { try JSONEncoder().encode(log).write(to: file, options: .atomic) }
        } catch {
            FrameSink.note("raid: the count was not saved: \(FrameSink.code(error))")
        }
        return log
    }
}
