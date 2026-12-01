import Foundation
import Testing
@testable import KioskCore

struct ShortcutTests {
    @Test func endSessionDefaultsToCommandShiftE() throws {
        let bindings = ShortcutBindings()
        #expect(bindings[.endSession].matches(keyCode: 14, modifiers: [.command, .shift]))
        #expect(bindings.command(keyCode: 14, modifiers: [.command, .shift]) == .endSession)
        #expect(bindings.command(keyCode: 14, modifiers: .command) == nil)
        try bindings.validated()
        #expect(KeyboardShortcut.emergencyExit.matches(keyCode: 14, modifiers: [.command, .option, .shift]))
    }

    @Test func preservesCustomExitShortcutAcrossLaunches() throws {
        var bindings = ShortcutBindings()
        let custom = KeyboardShortcut(keyCode: 7, modifiers: [.command, .option], key: "X")
        try bindings.set(custom, for: .endSession)
        let restored = try JSONDecoder().decode(ShortcutBindings.self, from: JSONEncoder().encode(bindings))
        try restored.validated()
        #expect(restored == bindings)
        #expect(restored.command(keyCode: 7, modifiers: [.command, .option]) == .endSession)
    }

    @Test func preservesOlderBindingsThatUseCommandShiftEForAnotherAction() throws {
        let shortcut = try JSONSerialization.jsonObject(with: JSONEncoder().encode(BrowserCommand.endSession.defaultShortcut))
        let data = try JSONSerialization.data(withJSONObject: ["overrides": ["reload": shortcut]])
        let restored = try JSONDecoder().decode(ShortcutBindings.self, from: data)
        try restored.validated()
        #expect(restored.command(keyCode: 14, modifiers: [.command, .shift]) == .reload)
        #expect(restored[.endSession] == .emergencyExit)
    }

    @Test func defaultsAndCustomBindingsRouteByKeyAndModifiers() throws {
        var bindings = ShortcutBindings()
        try bindings.validated()
        #expect(bindings.command(keyCode: 37, modifiers: .command) == .openAddress)
        #expect(bindings.command(keyCode: 24, modifiers: [.command, .shift]) == .zoomIn)
        try bindings.set(.init(keyCode: 40, modifiers: [.command, .option], key: "K"), for: .openAddress)
        #expect(bindings.command(keyCode: 40, modifiers: [.command, .option]) == .openAddress)
        #expect(bindings.command(keyCode: 40, modifiers: .command) == nil)
        #expect(bindings.command(keyCode: 37, modifiers: .command) == nil)
        let restored = try JSONDecoder().decode(ShortcutBindings.self, from: JSONEncoder().encode(bindings))
        try restored.validated()
        #expect(restored == bindings)
    }

    @Test func rejectsConflictsReservedAndUnmodifiedKeys() {
        var bindings = ShortcutBindings()
        #expect(throws: ShortcutError.self) { try bindings.set(BrowserCommand.reload.defaultShortcut, for: .openAddress) }
        #expect(throws: ShortcutError.self) { try bindings.set(.settings, for: .openAddress) }
        #expect(throws: ShortcutError.self) { try bindings.set(.emergencyExit, for: .openAddress) }
        #expect(throws: ShortcutError.self) { try bindings.set(.init(keyCode: 40, modifiers: [], key: "K"), for: .openAddress) }
        #expect(throws: ShortcutError.self) { try bindings.set(.init(keyCode: 8, modifiers: .command, key: "C"), for: .openAddress) }
        #expect(throws: ShortcutError.self) { try bindings.set(.init(keyCode: 49, modifiers: .command, key: "Space"), for: .openAddress) }
        #expect(bindings == ShortcutBindings())
    }

    @Test func explicitBindingsTakePrecedenceOverPlusAlias() throws {
        var bindings = ShortcutBindings()
        try bindings.set(.init(keyCode: 24, modifiers: [.command, .shift], key: "+"), for: .openAddress)
        #expect(bindings.command(keyCode: 24, modifiers: [.command, .shift]) == .openAddress)
        try bindings.set(.init(keyCode: 24, modifiers: [.command, .option], key: "="), for: .zoomIn)
        #expect(bindings.command(keyCode: 24, modifiers: .command) == nil)
        #expect(bindings.command(keyCode: 24, modifiers: [.command, .option]) == .zoomIn)
    }

    @Test func addressInputAddsHTTPSAndRejectsUnsafeSchemes() {
        #expect(AddressInput.url(from: " aamc.org/practice ")?.absoluteString == "https://aamc.org/practice")
        #expect(AddressInput.url(from: "https://login.aamc.org/path?q=1")?.host == "login.aamc.org")
        for address in ["", "two words", "http://aamc.org", "javascript:alert(1)", "file:///tmp/page.html", "https://user@aamc.org", "https://"] {
            #expect(AddressInput.url(from: address) == nil)
        }
    }
}
