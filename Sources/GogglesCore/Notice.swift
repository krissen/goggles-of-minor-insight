import Foundation

/// What an action led to, told inside the app.
public struct Notice: Equatable, Identifiable {
    /// The same words twice are two notices.
    public let id = UUID()
    public let text: String
    /// The whole of it, where one line does not hold it.
    public let detail: String?
    public let failed: Bool

    public init(_ text: String, detail: String? = nil, failed: Bool = false) {
        (self.text, self.detail, self.failed) = (text, detail, failed)
    }

    /// Seconds until it goes away by itself, or nil while it waits to be closed: a failure always does, and
    /// everything does while VoiceOver is on.
    public func lifetime(voiceOver: Bool) -> Double? { failed || voiceOver ? nil : 5 }

    /// Whether it goes when the player leaves the app, having been in sight for `seen` seconds: what the player has just
    /// done and been told would otherwise be told again at the return, in the place of the news.
    public func goesWhenLeft(seen: Double, voiceOver: Bool) -> Bool { lifetime(voiceOver: voiceOver) != nil && seen >= 1 }
}

/// The notice shown and those waiting for it. One that has been seen gives way to the next; one that something
/// lies over keeps its place, or it would go untold.
public struct NoticeQueue: Equatable {
    public private(set) var current: Notice?
    private var waiting: [Notice] = []

    public init() {}

    public mutating func show(_ notice: Notice, covered: Bool) {
        if current != nil, covered { waiting.append(notice) } else { current = notice }
    }

    public mutating func close() { current = waiting.isEmpty ? nil : waiting.removeFirst() }
}
