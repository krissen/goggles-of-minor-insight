// A file of what the player has. Nothing of it is ever lost by being written over.

import Foundation

public final class KeptFile<Value: Codable>: @unchecked Sendable {
    public let url: URL
    private let empty: Value
    private let note: @Sendable (String) -> Void
    /// Held while the file is read, moved or written, so that a file just written is never the one moved.
    private let lock = NSLock()
    /// Only under the lock.
    private var told = false

    public init(_ url: URL, empty: Value, note: @escaping @Sendable (String) -> Void) { (self.url, self.empty, self.note) = (url, empty, note) }

    /// The empty value when there is no file. A file whose bytes are read and not understood is moved aside, and is then
    /// no file. Nil when it cannot be read or moved: nothing may then be written.
    public func read() -> Value? {
        lock.lock()
        defer { lock.unlock() }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return empty
        } catch {
            return leave()
        }
        if let value = try? JSONDecoder().decode(Value.self, from: data) { return value }
        let stem = url.deletingPathExtension().lastPathComponent + "-unreadable-\(Int(Date().timeIntervalSince1970))"
        var aside = url.deletingLastPathComponent().appendingPathComponent(stem + ".json"), number = 1
        while FileManager.default.fileExists(atPath: aside.path) {
            number += 1
            aside = url.deletingLastPathComponent().appendingPathComponent("\(stem)-\(number).json")
        }
        // A move never replaces a file.
        do { try FileManager.default.moveItem(at: url, to: aside) } catch { return leave() }
        note("\(url.lastPathComponent): the file could not be understood and is moved to \(aside.lastPathComponent)")
        return empty
    }

    private func leave() -> Value? {
        if !told { note("\(url.lastPathComponent): the file cannot be read and is left as it is") }
        told = true
        return nil
    }

    /// For showing. A change starts from `read`.
    public func load() -> Value { read() ?? empty }

    public func write(_ value: Value) throws {
        lock.lock()
        defer { lock.unlock() }
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
}
