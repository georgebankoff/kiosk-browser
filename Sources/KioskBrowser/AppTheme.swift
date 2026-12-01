import AppKit
import SwiftUI
import Combine

@MainActor
final class AppTheme: NSObject, ObservableObject {
    static let shared = AppTheme()
    @Published private(set) var isPink: Bool
    @Published private(set) var iconPersistenceWarning: String?
    private let pinkKey = "tab.theme.pink.v1"
    private let confetti = ConfettiController()

    private override init() {
        isPink = UserDefaults.standard.bool(forKey: pinkKey)
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(selectionChanged),
                                               name: NSTextView.didChangeSelectionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(selectionChanged),
                                               name: NSText.didBeginEditingNotification, object: nil)
    }

    static let pinkAccent = NSColor(srgbRed: 224.0 / 255, green: 31.0 / 255, blue: 173.0 / 255, alpha: 1)
    static let lightPink = NSColor(srgbRed: 247.0 / 255, green: 184.0 / 255, blue: 231.0 / 255, alpha: 1)
    var accentNSColor: NSColor { isPink ? Self.pinkAccent : .systemBlue }
    var accent: Color { Color(nsColor: accentNSColor) }

    func togglePinkMode() {
        if isPink { resetPinkMode() } else { enablePinkMode() }
    }

    func enablePinkMode() {
        isPink = true
        UserDefaults.standard.set(true, forKey: pinkKey)
        applyIcon()
        updateTextSelections()
        confetti.celebrate()
    }

    func resetPinkMode() {
        confetti.stop()
        isPink = false
        UserDefaults.standard.set(false, forKey: pinkKey)
        applyIcon()
        updateTextSelections()
    }

    func applyTextSelection(to textView: NSTextView) {
        let background: NSColor = isPink ? Self.lightPink : .selectedTextBackgroundColor
        let foreground: NSColor = isPink ? .black : .selectedTextColor
        if (textView.selectedTextAttributes[.backgroundColor] as? NSColor) != background ||
            (textView.selectedTextAttributes[.foregroundColor] as? NSColor) != foreground {
            var attributes = textView.selectedTextAttributes
            attributes[.backgroundColor] = background
            attributes[.foregroundColor] = foreground
            textView.selectedTextAttributes = attributes
        }
        textView.insertionPointColor = isPink ? Self.pinkAccent : .controlAccentColor
    }

    @objc private func selectionChanged(_ notification: Notification) {
        if let textView = notification.object as? NSTextView { applyTextSelection(to: textView) }
    }

    private func updateTextSelections() {
        func update(_ view: NSView) {
            if let textView = view as? NSTextView { applyTextSelection(to: textView) }
            view.subviews.forEach(update)
        }
        NSApp.windows.compactMap(\.contentView).forEach(update)
    }

    func applyIcon() {
        let name = isPink ? "AppIconPink" : "AppIcon"
        if let url = Bundle.main.url(forResource: name, withExtension: "icns"),
           let image = NSImage(contentsOf: url) {
            NSApp.applicationIconImage = image
            if Bundle.main.bundleURL.pathExtension == "app" {
                let saved = NSWorkspace.shared.setIcon(isPink ? image : nil, forFile: Bundle.main.bundlePath, options: [])
                iconPersistenceWarning = isPink && !saved ? "The icon can’t be saved here. Move Tab to a writable folder, such as Applications, and try again." : nil
            }
            notifyDockIconChanged()
        }
    }

    func prepareIconForTermination() {
        // A newly loaded Dock plug-in must see the latest choice before the
        // app exits, even when the user switches the icon and quits immediately.
        UserDefaults.standard.synchronize()
        notifyDockIconChanged()
    }

    private func notifyDockIconChanged() {
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("com.kioskbrowser.mac.iconChanged"),
            object: "com.kioskbrowser.mac", userInfo: ["isPink": isPink], deliverImmediately: true)
    }

    static let windowBackground = NSColor(srgbRed: 16.0 / 255, green: 16.0 / 255, blue: 16.0 / 255, alpha: 1)
    static let surfaceBackground = NSColor(srgbRed: 24.0 / 255, green: 24.0 / 255, blue: 24.0 / 255, alpha: 1)
    static let inputBackground = NSColor(srgbRed: 12.0 / 255, green: 12.0 / 255, blue: 12.0 / 255, alpha: 1)
    static let borderColor = NSColor(srgbRed: 46.0 / 255, green: 46.0 / 255, blue: 46.0 / 255, alpha: 1)

    static let background = Color(nsColor: windowBackground)
    static let surface = Color(nsColor: surfaceBackground)
    static let input = Color(nsColor: inputBackground)
    static let border = Color(nsColor: borderColor)
}
