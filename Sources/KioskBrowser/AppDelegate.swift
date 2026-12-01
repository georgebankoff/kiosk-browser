import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store = SettingsStore()
    private var setupWindow: NSWindow!
    private var browser: BrowserController!
    private var shortcutSettings: ShortcutSettingsController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMenu()
        shortcutSettings = ShortcutSettingsController(store: store)
        browser = BrowserController(store: store, onEnd: { [weak self] in self?.showSetup() },
                                    onShowShortcuts: { [weak self] in self?.showShortcuts() })
        setupWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 400),
                               styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        setupWindow.title = "Kiosk Browser"
        setupWindow.titlebarAppearsTransparent = true
        setupWindow.appearance = NSAppearance(named: .darkAqua)
        setupWindow.minSize = NSSize(width: 520, height: 420)
        setupWindow.isReleasedWhenClosed = false
        setupWindow.delegate = self
        setupWindow.contentView = NSHostingView(rootView: SetupView(store: store) { [weak self] in self?.beginSession() })
        setupWindow.center()
        showSetup()
    }

    func showSetup() {
        setupWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func beginSession() {
        do {
            let (url, policy) = try store.settings.validated()
            store.save()
            setupWindow.orderOut(nil)
            browser.start(url: url, policy: policy, screen: setupWindow.screen ?? NSScreen.main)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Check your session settings"
            alert.informativeText = error.localizedDescription
            alert.beginSheetModal(for: setupWindow)
        }
    }

    @objc private func showShortcuts() {
        guard let parent = browser?.presentationWindow ?? setupWindow else { return }
        shortcutSettings.show(for: parent)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if browser?.isRunning == true {
            browser.confirmExit()
            return .terminateCancel
        }
        store.save()
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        browser?.restorePresentation()
        store.save()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if browser?.isRunning != true { showSetup() }
        return true
    }

    func windowWillClose(_ notification: Notification) {
        if browser?.isRunning != true { NSApp.terminate(nil) }
    }

    private func installMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        let settingsItem = appMenu.addItem(withTitle: "Keyboard Shortcuts…", action: #selector(showShortcuts), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Kiosk Browser", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        menu.addItem(appItem)
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        for (name, action, key) in [
            ("Undo", "undo:", "z"), ("Redo", "redo:", "Z"),
            ("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
            ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")
        ] {
            editMenu.addItem(withTitle: name, action: Selector(action), keyEquivalent: key)
        }
        editItem.submenu = editMenu
        menu.addItem(editItem)
        NSApp.mainMenu = menu
    }
}
