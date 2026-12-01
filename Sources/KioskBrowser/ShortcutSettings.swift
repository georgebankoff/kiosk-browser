import AppKit
import SwiftUI
import Combine
import KioskCore

extension NSEvent {
    var shortcutModifiers: ShortcutModifiers {
        var result: ShortcutModifiers = []
        if modifierFlags.contains(.command) { result.insert(.command) }
        if modifierFlags.contains(.option) { result.insert(.option) }
        if modifierFlags.contains(.shift) { result.insert(.shift) }
        if modifierFlags.contains(.control) { result.insert(.control) }
        return result
    }

    var recordedShortcut: KioskCore.KeyboardShortcut {
        let arrows: [UInt16: String] = [123: "←", 124: "→", 125: "↓", 126: "↑"]
        return KioskCore.KeyboardShortcut(keyCode: keyCode, modifiers: shortcutModifiers,
                                key: arrows[keyCode] ?? charactersIgnoringModifiers?.uppercased() ?? "")
    }
}

@MainActor
final class ShortcutSettingsController {
    private let store: SettingsStore
    private var panel: NSPanel?
    var isPresented: Bool { panel != nil }

    init(store: SettingsStore) { self.store = store }

    func show(for parent: NSWindow) {
        guard panel == nil, parent.attachedSheet == nil else { return }
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 488, height: 600),
                            styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = "Keyboard Shortcuts"
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.backgroundColor = AppTheme.windowBackground
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        let view = ShortcutsView(draft: ShortcutDraft(bindings: store.shortcuts)) { [weak self, weak parent] bindings in
            guard let self else { return }
            if let bindings {
                self.store.shortcuts = bindings
                self.store.save()
            }
            if let panel = self.panel { parent?.endSheet(panel) }
        }
        let hosting = NSHostingView(rootView: view)
        panel.contentView = hosting
        panel.setContentSize(hosting.fittingSize)
        self.panel = panel
        parent.beginSheet(panel) { [weak self, weak panel] _ in
            panel?.contentView = nil
            self?.panel = nil
        }
    }
}

@MainActor
private final class ShortcutDraft: ObservableObject {
    @Published var bindings: ShortcutBindings
    @Published var error: String?
    init(bindings: ShortcutBindings) { self.bindings = bindings }
}

private struct ShortcutsView: View {
    @ObservedObject var draft: ShortcutDraft
    @ObservedObject private var theme = AppTheme.shared
    var finish: (ShortcutBindings?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Shortcuts").font(.title2.weight(.semibold))
            VStack(spacing: 10) {
                ForEach(BrowserCommand.allCases, id: \.rawValue) { command in
                    HStack {
                        Text(command.title)
                        Spacer()
                        if command == .endSession && theme.isPink {
                            Button("Reset") { theme.resetPinkMode(); draft.error = nil }
                                .accessibilityLabel("Reset pink mode")
                                .help("Restore the blue accent and normal cat icon.")
                        }
                        ShortcutRecorder(shortcut: draft.bindings[command],
                                         unlockPinkMode: command == .endSession ? {
                                             draft.error = nil
                                             theme.togglePinkMode()
                                         } : nil) { shortcut in
                            do {
                                try draft.bindings.set(shortcut, for: command)
                                draft.error = nil
                                return true
                            } catch {
                                draft.error = error.localizedDescription
                                return false
                            }
                        }
                        .frame(width: 116, height: 25)
                        .accessibilityLabel("Shortcut for \(command.title)")
                    }
                }
                Divider()
                HStack {
                    Text("Settings").foregroundStyle(.secondary)
                    Spacer()
                    Text(KioskCore.KeyboardShortcut.settings.display)
                        .font(.system(.body, design: .monospaced)).frame(width: 116)
                }
            }
            if let error = draft.error { Text(error).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            if let warning = theme.iconPersistenceWarning {
                Text(warning).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Reset to Defaults") { draft.bindings = ShortcutBindings(); draft.error = nil }
                    .help("Restore all default keyboard shortcuts. Choose Done to save.")
                Spacer()
                Button("Cancel") { finish(nil) }.keyboardShortcut(.cancelAction)
                Button("Done") { finish(draft.bindings) }.keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(24).frame(width: 488)
        .background(AppTheme.background)
        .tint(theme.accent).preferredColorScheme(.dark)
    }
}

private struct ShortcutRecorder: NSViewRepresentable {
    let shortcut: KioskCore.KeyboardShortcut
    var unlockPinkMode: (() -> Void)?
    var record: (KioskCore.KeyboardShortcut) -> Bool

    func makeNSView(context: Context) -> ShortcutRecordButton { ShortcutRecordButton() }
    func updateNSView(_ view: ShortcutRecordButton, context: Context) {
        view.shortcut = shortcut
        view.record = record
        view.unlockPinkMode = unlockPinkMode
        if !view.isRecording { view.title = shortcut.display }
    }
    static func dismantleNSView(_ view: ShortcutRecordButton, coordinator: ()) { view.stopRecording() }
}

final class ShortcutRecordButton: NSButton {
    var shortcut = BrowserCommand.openAddress.defaultShortcut
    var record: ((KioskCore.KeyboardShortcut) -> Bool)?
    var unlockPinkMode: (() -> Void)?
    private var pinkSequence = PinkModeSequence()
    private var monitor: Any?
    private(set) var isRecording = false

    override var acceptsFirstResponder: Bool { true }

    init() {
        super.init(frame: .zero)
        bezelStyle = .rounded
        font = .monospacedSystemFont(ofSize: 12, weight: .medium)
        target = self
        action = #selector(beginRecording)
        toolTip = "Click, then press a shortcut. Escape cancels."
    }
    required init?(coder: NSCoder) { nil }

    @objc private func beginRecording() {
        guard !isRecording else { stopRecording(); return }
        isRecording = true
        title = "Press keys…"
        window?.makeFirstResponder(self)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] event in
            let consumed = MainActor.assumeIsolated {
                guard let self else { return false }
                guard event.type == .keyDown else { self.stopRecording(); return false }
                if event.keyCode == 53 {
                    self.stopRecording()
                    return true
                }
                if let unlock = self.unlockPinkMode {
                    switch self.pinkSequence.consume(event.charactersIgnoringModifiers ?? "", modifiers: event.shortcutModifiers) {
                    case .pending: return true
                    case .unlocked:
                        self.stopRecording()
                        unlock()
                        return true
                    case .unmatched: break
                    }
                }
                if self.record?(event.recordedShortcut) == true {
                    self.shortcut = event.recordedShortcut
                    self.stopRecording()
                }
                return true
            }
            return consumed ? nil : event
        }
    }

    func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
        pinkSequence.reset()
        title = shortcut.display
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { stopRecording() }
        super.viewWillMove(toWindow: newWindow)
    }
}
