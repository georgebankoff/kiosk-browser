import AppKit

private final class AddressPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AddressBarController: NSObject, NSTextFieldDelegate {
    private var panel: AddressPanel?
    private var field: NSTextField?
    private var errorLabel: NSTextField?
    private var mouseMonitor: Any?
    private var submit: ((String) -> String?)?
    var isVisible: Bool { panel != nil }

    func show(in parent: NSWindow, address: String, submit: @escaping (String) -> String?) {
        if let panel, field != nil {
            panel.makeKeyAndOrderFront(nil)
            selectAddress()
            return
        }
        self.submit = submit
        let panel = AddressPanel(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isFloatingPanel = false
        panel.hidesOnDeactivate = false
        panel.level = parent.level
        let content = NSView()
        content.wantsLayer = true
        content.layer?.cornerRadius = 14
        content.layer?.borderWidth = 1
        panel.effectiveAppearance.performAsCurrentDrawingAppearance {
            content.layer?.backgroundColor = AppTheme.surfaceBackground.cgColor
            content.layer?.borderColor = AppTheme.borderColor.cgColor
        }
        panel.contentView = content

        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)
        icon.contentTintColor = .secondaryLabelColor
        let field = NSTextField(string: address)
        field.placeholderString = "Enter URL"
        field.font = .systemFont(ofSize: 20)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.delegate = self
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.setAccessibilityLabel("URL")
        let error = NSTextField(labelWithString: "")
        error.font = .systemFont(ofSize: 11)
        error.textColor = .systemRed
        error.isHidden = true
        for view in [icon, field, error] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            icon.centerYAnchor.constraint(equalTo: content.topAnchor, constant: 34),
            icon.widthAnchor.constraint(equalToConstant: 22), icon.heightAnchor.constraint(equalToConstant: 22),
            field.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 14),
            field.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            field.centerYAnchor.constraint(equalTo: icon.centerYAnchor),
            error.leadingAnchor.constraint(equalTo: field.leadingAnchor),
            error.topAnchor.constraint(equalTo: content.topAnchor, constant: 56),
            error.trailingAnchor.constraint(equalTo: field.trailingAnchor),
            error.heightAnchor.constraint(equalToConstant: 14)
        ])
        self.panel = panel
        self.field = field
        errorLabel = error
        reposition(in: parent)
        parent.addChildWindow(panel, ordered: .above)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        selectAddress()
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated {
                if let self, event.window !== self.panel { self.dismiss() }
            }
            return event
        }
    }

    private func selectAddress() {
        field?.selectText(nil)
        if let editor = field?.currentEditor() as? NSTextView {
            AppTheme.shared.applyTextSelection(to: editor)
        }
    }

    func reposition(in parent: NSWindow) {
        let width = max(240, min(620, parent.frame.width - 48))
        // Keep 20-point padding around a 28-point input row. Only reserve an error row when needed.
        let height: CGFloat = errorLabel?.isHidden == false ? 90 : 68
        panel?.setFrame(NSRect(x: parent.frame.midX - width / 2, y: parent.frame.midY - height / 2,
                              width: width, height: height), display: true)
    }

    func dismiss() {
        guard let panel else { return }
        let parent = panel.parent
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        mouseMonitor = nil
        parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        panel.close()
        self.panel = nil
        field = nil
        errorLabel = nil
        submit = nil
        parent?.makeKeyAndOrderFront(nil)
    }

    func controlTextDidChange(_ notification: Notification) {
        setError(nil)
    }

    private func setError(_ message: String?) {
        errorLabel?.stringValue = message ?? ""
        errorLabel?.isHidden = message == nil
        if let parent = panel?.parent { reposition(in: parent) }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            dismiss()
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            if let text = field?.stringValue, let error = submit?(text) {
                setError(error)
            } else {
                dismiss()
            }
            return true
        }
        return false
    }
}
