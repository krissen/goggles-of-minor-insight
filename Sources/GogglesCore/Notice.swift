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
}
