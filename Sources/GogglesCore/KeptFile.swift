// A file of what the player has. One that is there and cannot be read is never written over.

import Foundation

public final class KeptFile<Value: Codable>: @unchecked Sendable {
    public let url: URL
    private let empty: Value
    private let note: @Sendable (String) -> Void
    private let lock = NSLock()
    /// Only under the lock.
    private var told = false

    public init(_ url: URL, empty: Value, note: @escaping @Sendable (String) -> Void) { (self.url, self.empty, self.note) = (url, empty, note) }

    /// The empty value when there is no file. Nil when there is one that cannot be read or understood: nothing may then be written.
    public func read() -> Value? {
        do {
            return try JSONDecoder().decode(Value.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            return empty
        } catch {
            lock.lock()
            defer { lock.unlock() }
            if !told { note("\(url.lastPathComponent): the file cannot be read and is left as it is") }
            told = true
            return nil
        }
    }

    /// For showing. A change starts from `read`.
    public func load() -> Value { read() ?? empty }
}
