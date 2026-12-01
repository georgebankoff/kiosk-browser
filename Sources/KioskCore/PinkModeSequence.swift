import Foundation

public struct PinkModeSequence {
    public enum Result: Equatable { case unmatched, pending, unlocked }
    private var prefix = ""

    public init() {}

    public mutating func reset() { prefix = "" }

    public mutating func consume(_ characters: String, modifiers: ShortcutModifiers) -> Result {
        guard modifiers.isEmpty, characters.count == 1 else {
            reset()
            return .unmatched
        }
        let character = characters.lowercased()
        let candidate = prefix + character
        prefix = "dih".hasPrefix(candidate) ? candidate : character == "d" ? "d" : ""
        if prefix == "dih" {
            reset()
            return .unlocked
        }
        return prefix.isEmpty ? .unmatched : .pending
    }
}
