// The name template as blocks that can be moved, added and removed. The stored template stays a string.

import Foundation

public struct NameBlocks: Equatable {
    public struct Block: Identifiable, Equatable {
        /// Set when the block is made, so that a text being typed does not turn into another kind of block.
        public enum Kind { case variable, space, text }
        public let id: Int
        public let kind: Kind
        public var text: String
    }

    public var blocks: [Block] = []
    private var nextID = 0

    public init(_ template: String) {
        // Spaces are blocks of their own, so that the words around them can be moved apart.
        for match in template.matches(of: #/\{[^{} ]*\}| +|[^{ ]+|\{/#) {
            let token = String(match.output)
            // An unknown variable is text, and so is kept as written.
            if Self.kind(of: token) == .text, blocks.last?.kind == .text {
                blocks[blocks.count - 1].text += token
            } else {
                add(token, as: Self.kind(of: token))
            }
        }
    }

    private static func kind(of token: String) -> Block.Kind {
        if token.hasPrefix(" ") { return .space }
        return NameTemplate.variables.contains { "{\($0.name)}" == token } ? .variable : .text
    }

    public var template: String { blocks.map(\.text).joined() }

    public mutating func add(_ text: String, as kind: Block.Kind) {
        blocks.append(Block(id: nextID, kind: kind, text: text))
        nextID += 1
    }

    public mutating func remove(atOffsets offsets: IndexSet) {
        for index in offsets.reversed() { blocks.remove(at: index) }
    }

    /// The offsets and destination as SwiftUI's `onMove` gives them: the destination counts the blocks before the move.
    public mutating func move(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        let moved = offsets.map { blocks[$0] }
        remove(atOffsets: offsets)
        blocks.insert(contentsOf: moved, at: destination - offsets.count { $0 < destination })
    }
}
