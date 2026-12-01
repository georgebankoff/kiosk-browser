import Foundation

public struct ShortcutModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let command = Self(rawValue: 1)
    public static let option = Self(rawValue: 2)
    public static let shift = Self(rawValue: 4)
    public static let control = Self(rawValue: 8)
}

public struct KeyboardShortcut: Codable, Equatable, Sendable {
    public let keyCode: UInt16
    public let modifiers: ShortcutModifiers
    public let key: String

    public init(keyCode: UInt16, modifiers: ShortcutModifiers, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key
    }

    public func matches(keyCode: UInt16, modifiers: ShortcutModifiers) -> Bool {
        self.keyCode == keyCode && self.modifiers == modifiers
    }

    public var display: String {
        (modifiers.contains(.control) ? "⌃" : "") +
        (modifiers.contains(.option) ? "⌥" : "") +
        (modifiers.contains(.shift) ? "⇧" : "") +
        (modifiers.contains(.command) ? "⌘" : "") + key.uppercased()
    }

    public static let settings = Self(keyCode: 43, modifiers: .command, key: ",")
    public static let emergencyExit = Self(keyCode: 14, modifiers: [.command, .option, .shift], key: "E")
}

public enum BrowserCommand: String, CaseIterable, Sendable {
    case openAddress, back, forward, reload, home, zoomIn, zoomOut, resetZoom, timeRemaining, closePopup, endSession

    public var title: String {
        switch self {
        case .openAddress: "Open Website"
        case .back: "Back"
        case .forward: "Forward"
        case .reload: "Reload"
        case .home: "Start page"
        case .zoomIn: "Zoom in"
        case .zoomOut: "Zoom out"
        case .resetZoom: "Reset zoom"
        case .timeRemaining: "Time remaining"
        case .closePopup: "Close popup"
        case .endSession: "End session"
        }
    }

    public var defaultShortcut: KeyboardShortcut {
        switch self {
        case .openAddress: .init(keyCode: 37, modifiers: .command, key: "L")
        case .back: .init(keyCode: 33, modifiers: .command, key: "[")
        case .forward: .init(keyCode: 30, modifiers: .command, key: "]")
        case .reload: .init(keyCode: 15, modifiers: .command, key: "R")
        case .home: .init(keyCode: 4, modifiers: [.command, .shift], key: "H")
        case .zoomIn: .init(keyCode: 24, modifiers: .command, key: "=")
        case .zoomOut: .init(keyCode: 27, modifiers: .command, key: "−")
        case .resetZoom: .init(keyCode: 29, modifiers: .command, key: "0")
        case .timeRemaining: .init(keyCode: 17, modifiers: [.command, .option], key: "T")
        case .closePopup: .init(keyCode: 13, modifiers: .command, key: "W")
        case .endSession: .init(keyCode: 14, modifiers: [.command, .shift], key: "E")
        }
    }
}

public struct ShortcutBindings: Codable, Equatable, Sendable {
    private var overrides: [String: KeyboardShortcut] = [:]
    public init() {}

    private enum CodingKeys: String, CodingKey { case overrides }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        overrides = try values.decodeIfPresent([String: KeyboardShortcut].self, forKey: .overrides) ?? [:]
        let newDefault = BrowserCommand.endSession.defaultShortcut
        // Preserve older custom bindings if another action already uses the new default.
        if overrides[BrowserCommand.endSession.rawValue] == nil,
           BrowserCommand.allCases.contains(where: { command in
               command != .endSession && overrides[command.rawValue]?.matches(keyCode: newDefault.keyCode, modifiers: newDefault.modifiers) == true
           }) {
            overrides[BrowserCommand.endSession.rawValue] = .emergencyExit
        }
    }

    public subscript(_ command: BrowserCommand) -> KeyboardShortcut {
        overrides[command.rawValue] ?? command.defaultShortcut
    }

    public func command(keyCode: UInt16, modifiers: ShortcutModifiers) -> BrowserCommand? {
        if let command = BrowserCommand.allCases.first(where: { self[$0].matches(keyCode: keyCode, modifiers: modifiers) }) {
            return command
        }
        // Accept the shifted plus key as well as Command-= until zoom-in is customized.
        if self[.zoomIn] == BrowserCommand.zoomIn.defaultShortcut,
           keyCode == 24, modifiers == [.command, .shift] { return .zoomIn }
        return nil
    }

    public mutating func set(_ shortcut: KeyboardShortcut, for command: BrowserCommand) throws {
        guard shortcut.modifiers.contains(.command), shortcut.keyCode < 128,
              !shortcut.key.isEmpty, ![36, 48, 49, 51, 53, 71, 76, 117].contains(shortcut.keyCode),
              shortcut.modifiers.rawValue & ~15 == 0 else {
            throw ShortcutError.invalid
        }
        if shortcut.matches(keyCode: KeyboardShortcut.settings.keyCode, modifiers: KeyboardShortcut.settings.modifiers) {
            throw ShortcutError.reserved("Settings")
        }
        if shortcut.matches(keyCode: KeyboardShortcut.emergencyExit.keyCode, modifiers: KeyboardShortcut.emergencyExit.modifiers), command != .endSession {
            throw ShortcutError.reserved("Emergency exit")
        }
        // Keep editing, quitting, hiding, and system fullscreen shortcuts predictable.
        let editingKeys: [UInt16] = [0, 6, 7, 8, 9, 12, 4, 46]
        if (shortcut.modifiers == .command && editingKeys.contains(shortcut.keyCode)) ||
            (shortcut.modifiers == [.command, .shift] && shortcut.keyCode == 6) ||
            (shortcut.modifiers == [.command, .control] && [3, 12].contains(shortcut.keyCode)) {
            throw ShortcutError.reserved("macOS")
        }
        if let other = BrowserCommand.allCases.first(where: {
            $0 != command && self[$0].matches(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
        }) {
            throw ShortcutError.conflict(other.title)
        }
        overrides[command.rawValue] = shortcut
    }

    public func validated() throws {
        var clean = Self()
        // Validate the final set, so swapping two existing bindings remains valid.
        clean.overrides = overrides
        for command in BrowserCommand.allCases { try clean.set(self[command], for: command) }
    }
}

public enum ShortcutError: LocalizedError {
    case invalid, reserved(String), conflict(String)
    public var errorDescription: String? {
        switch self {
        case .invalid: "Use Command with a letter, number, punctuation, or arrow key."
        case .reserved(let name): "This shortcut is reserved for \(name)."
        case .conflict(let name): "Already used for \(name)."
        }
    }
}

public enum AddressInput {
    public static func url(from input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return nil }
        let address = URL(string: text)?.scheme == nil ? "https://" + text : text
        guard let url = URL(string: address), url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else { return nil }
        return url
    }
}
