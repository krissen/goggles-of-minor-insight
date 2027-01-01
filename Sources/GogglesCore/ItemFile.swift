// The item list on disk. Read once, kept in memory, and written on a queue of its own: a frame is not kept waiting.

import Foundation

public final class ItemFile: @unchecked Sendable {
    /// Posted after every change, on the thread that made it.
    public static let changed = Notification.Name("itemListChanged")
    private let url: URL
    private let note: @Sendable (String) -> Void
    private let lock = NSLock()
    private let writer = DispatchQueue(label: "goggles.items", qos: .utility)
    /// All below only under the lock.
    private var held: ItemLog?
    private var unsaved = false
    private var queued = false
    private var told = false

    public init(url: URL, note: @escaping @Sendable (String) -> Void) { (self.url, self.note) = (url, note) }

    public func load() -> ItemLog {
        lock.lock()
        defer { lock.unlock() }
        return current() ?? ItemLog()
    }

    /// Nil when there is a file that cannot be read: nothing is then written over it.
    private func current() -> ItemLog? {
        if let held { return held }
        do {
            held = try JSONDecoder().decode(ItemLog.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            held = ItemLog()
        } catch {
            if !told { note("item list: the file cannot be read and is left as it is") }
            told = true
        }
        return held
    }

    @discardableResult
    public func update(_ change: (inout ItemLog) -> Void) -> ItemLog {
        var changed = false
        // Posted once the lock is let go: whoever hears it loads the list.
        defer { if changed { NotificationCenter.default.post(name: Self.changed, object: self) } }
        lock.lock()
        defer { lock.unlock() }
        guard var log = current() else { return ItemLog() }
        let before = log
        change(&log)
        if log != before {
            changed = true
            held = log
            // One write that waits takes every change made before it begins.
            unsaved = true
            if !queued {
                queued = true
                writer.async { self.write() }
            }
        }
        return log
    }

    /// Returns when every change is on disk; a write that failed is tried again.
    public func flush() { writer.sync { write() } }

    private func write() {
        lock.lock()
        let log = unsaved ? held : nil
        (unsaved, queued) = (false, false)
        lock.unlock()
        guard let log else { return }
        do {
            try JSONEncoder().encode(log).write(to: url, options: .atomic)
        } catch {
            lock.lock()
            unsaved = true
            lock.unlock()
            note("item list: not saved: \((error as NSError).domain) \((error as NSError).code)")
        }
    }
}
