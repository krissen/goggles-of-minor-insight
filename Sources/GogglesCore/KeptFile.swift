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

    /// The empty value when there is no file. A file whose bytes are read and cannot be decoded is moved aside, and is then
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
        let stem = asideStem + "\(Int(Date().timeIntervalSince1970))"
        var aside = url.deletingLastPathComponent().appendingPathComponent(stem + ".json"), number = 1
        while FileManager.default.fileExists(atPath: aside.path) {
            number += 1
            aside = url.deletingLastPathComponent().appendingPathComponent("\(stem)-\(number).json")
        }
        // A move never replaces a file.
        do { try FileManager.default.moveItem(at: url, to: aside) } catch { return leave() }
        note("\(url.lastPathComponent): the file cannot be read and is moved to \(aside.lastPathComponent)")
        return empty
    }

    /// What the name of a file set aside begins with; the seconds at which it was set aside follow.
    private var asideStem: String { url.deletingPathExtension().lastPathComponent + "-unreadable-" }

    /// Removes the files set aside 90 days ago or more, by the time in their names. Only names that `read` gives.
    public func removeOld(now: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        let folder = url.deletingLastPathComponent()
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] {
            guard name.hasPrefix(asideStem), name.hasSuffix(".json") else { continue }
            let parts = name.dropFirst(asideStem.count).dropLast(5).split(separator: "-", omittingEmptySubsequences: false)
            guard parts.count <= 2, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { "0123456789".contains($0) } }),
                  let seconds = TimeInterval(String(parts[0])), now.timeIntervalSince1970 - seconds >= 90 * 86400,
                  (try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))) != nil else { continue }
            note("\(url.lastPathComponent): removed \(name), set aside 90 days ago or more")
        }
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
