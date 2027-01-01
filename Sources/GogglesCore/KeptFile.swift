// A file of what the player has. Nothing of it is ever lost by being written over.

import Foundation

/// A file that `KeptFile` has set aside because it could not be decoded.
public struct KeptAside: Equatable, Sendable, Identifiable {
    public static let keptFor: TimeInterval = 90 * 86400
    public let url: URL
    public let date: Date
    public var id: URL { url }
    public var removed: Date { date + Self.keptFor }
}

public final class KeptFile<Value: Codable>: @unchecked Sendable {
    public let url: URL
    private let empty: Value
    private let note: @Sendable (String) -> Void
    /// Held while the file is read, moved or written, so that a file just written is never the one moved.
    private let lock = NSLock()
    /// Only under the lock.
    private var told = false
    private var failed = false

    public init(_ url: URL, empty: Value, note: @escaping @Sendable (String) -> Void) { (self.url, self.empty, self.note) = (url, empty, note) }

    /// The empty value when there is no file. A file whose bytes are read and cannot be decoded is moved aside, and is then
    /// no file. Nil when it cannot be read or moved: nothing may then be written.
    public func read() -> Value? {
        lock.lock()
        defer { lock.unlock() }
        failed = false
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

    /// The files set aside, oldest first. Only names that `read` gives.
    public func asides() -> [KeptAside] {
        let folder = url.deletingLastPathComponent()
        return ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).compactMap { name -> KeptAside? in
            guard name.hasPrefix(asideStem), name.hasSuffix(".json") else { return nil }
            let parts = name.dropFirst(asideStem.count).dropLast(5).split(separator: "-", omittingEmptySubsequences: false)
            guard parts.count <= 2, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { "0123456789".contains($0) } }),
                  let seconds = TimeInterval(String(parts[0])) else { return nil }
            return KeptAside(url: folder.appendingPathComponent(name), date: Date(timeIntervalSince1970: seconds))
        }
        .sorted { ($0.date, $0.url.lastPathComponent) < ($1.date, $1.url.lastPathComponent) }
    }

    /// At the player's word, before its time is out.
    public func remove(_ aside: KeptAside) {
        lock.lock()
        defer { lock.unlock() }
        guard asides().contains(aside), (try? FileManager.default.removeItem(at: aside.url)) != nil else { return }
        note("\(url.lastPathComponent): removed \(aside.url.lastPathComponent), as the player asked")
    }

    /// Removes the files set aside 90 days ago or more, by the time in their names.
    public func removeOld(now: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        for aside in asides() where now >= aside.removed && (try? FileManager.default.removeItem(at: aside.url)) != nil {
            note("\(url.lastPathComponent): removed \(aside.url.lastPathComponent), set aside 90 days ago or more")
        }
    }

    /// Whether the last `read` gave nil, so that nothing of a change since was saved.
    public var lastReadFailed: Bool {
        lock.lock()
        defer { lock.unlock() }
        return failed
    }

    private func leave() -> Value? {
        failed = true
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
