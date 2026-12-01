import Testing
@testable import KioskCore

struct PinkModeSequenceTests {
    @Test func unlocksOnlyAfterTheCompleteSequence() {
        var sequence = PinkModeSequence()
        #expect(sequence.consume("d", modifiers: []) == .pending)
        #expect(sequence.consume("i", modifiers: []) == .pending)
        #expect(sequence.consume("h", modifiers: []) == .unlocked)
        #expect(sequence.consume("h", modifiers: []) == .unmatched)
    }

    @Test func shortcutModifiersCannotUnlockPinkMode() {
        var sequence = PinkModeSequence()
        #expect(sequence.consume("d", modifiers: []) == .pending)
        #expect(sequence.consume("i", modifiers: .command) == .unmatched)
        #expect(sequence.consume("h", modifiers: []) == .unmatched)
        #expect(sequence.consume("dih", modifiers: []) == .unmatched)
    }

    @Test func interruptionsAndCancellationClearThePrefix() {
        var sequence = PinkModeSequence()
        #expect(sequence.consume("d", modifiers: []) == .pending)
        #expect(sequence.consume("x", modifiers: []) == .unmatched)
        #expect(sequence.consume("i", modifiers: []) == .unmatched)
        #expect(sequence.consume("d", modifiers: []) == .pending)
        sequence.reset()
        #expect(sequence.consume("i", modifiers: []) == .unmatched)
        #expect(sequence.consume("h", modifiers: []) == .unmatched)
    }

    @Test func canRestartAndUnlockAgain() {
        var sequence = PinkModeSequence()
        for _ in 0..<2 {
            #expect(sequence.consume("d", modifiers: []) == .pending)
            #expect(sequence.consume("d", modifiers: []) == .pending)
            #expect(sequence.consume("i", modifiers: []) == .pending)
            #expect(sequence.consume("h", modifiers: []) == .unlocked)
        }
    }
}
