/// Rules of the keyboard that need no screen, kept apart so that they can be tested.
/// The keyboard extension does not link this package; it builds this file itself (see project.yml).
public enum Typing {
    /// Whether a key types as the finger lands. Unsaved, it stays on for a player who used the app while that was the default.
    public static func typesOnTouch(stored: String?, usedBefore: Bool) -> Bool { stored.map { $0 != "off" } ?? usedBefore }

    /// What a sentence ends with, before the next one starts.
    public static let sentenceEnds = [". ", "! ", "? ", "\n"]

    /// The word before the cursor, if autocorrection may touch it. Left alone are single letters, words in
    /// capitals, names (a capital inside a sentence), words the game uses (`known`, in lower case) and the
    /// tail of something longer: the "ve" of "you've", the "nd" of "2nd", a part of a web address.
    public static func wordToCorrect(before: String, known: Set<String> = []) -> String? {
        let word = String(before.reversed().prefix { $0.isLetter }.reversed())
        let earlier = before.dropLast(word.count)
        guard earlier.last.map({ $0.isWhitespace || "(\"“".contains($0) }) ?? true else { return nil }
        let startsSentence = earlier.isEmpty || sentenceEnds.contains { earlier.hasSuffix($0) }
        guard word.count > 1, let first = word.first, first.isLowercase || startsSentence,
              word != word.uppercased(), !known.contains(word.lowercased()) else { return nil }
        return word
    }

    /// Whether a finger resting on a held key has moved far enough to be choosing another letter.
    public static func hasSlid(from: Double, to: Double) -> Bool { abs(to - from) >= 10 }

    /// One round of emptying a field, of which the app shows only the text near the cursor: move to the end
    /// of what shows after it, or else delete what shows before it. With neither, step over a line break.
    public static func clearStep(before: String?, after: String?) -> (move: Int, delete: Int) {
        if let after, !after.isEmpty { return (after.count, 0) }
        let count = before?.count ?? 0
        return count == 0 ? (1, 1) : (0, count)
    }

    /// Where the row of a key's other letters goes, and which place in it lies under the finger. The key's own
    /// letter is put in that place, so that a finger that does not move types the letter it pressed.
    public static func row(overKeyAt keyMidX: Double, places: Int, placeWidth: Double, within width: Double) -> (minX: Double, own: Int) {
        let minX = min(max(keyMidX - placeWidth / 2, 2), width - Double(places) * placeWidth - 2)
        return (minX, min(max(Int((keyMidX - minX) / placeWidth), 0), places - 1))
    }
}
