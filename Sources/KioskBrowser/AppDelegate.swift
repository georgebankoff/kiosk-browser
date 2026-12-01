import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store = SettingsStore()
    private var setupWindow: NSWindow!
    private var browser: BrowserController!
    private var shortcutSettings: ShortcutSettingsController!
    private var onboarding: OnboardingModel?
    private let titleLabel = NSTextField(labelWithString: "Tab")

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppTheme.shared.applyIcon()
        installMenu()
        shortcutSettings = ShortcutSettingsController(store: store)
        browser = BrowserController(store: store, onEnd: { [weak self] in self?.showSetup() },
                                    onShowShortcuts: { [weak self] in self?.showShortcuts() })
        setupWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 620),
                               styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        setupWindow.title = "Tab"
        setupWindow.titlebarAppearsTransparent = true
        setupWindow.titleVisibility = .hidden
        setupWindow.appearance = NSAppearance(named: .darkAqua)
        setupWindow.backgroundColor = AppTheme.windowBackground
        setupWindow.isReleasedWhenClosed = false
        setupWindow.delegate = self
        installCenteredTitle()
        setupWindow.center()
        showSetup()
    }

    func showSetup() {
        if !store.hasCompletedOnboarding {
            if onboarding == nil { showImportWizard() }
        } else if onboarding == nil {
            setupWindow.title = "Tab"
            titleLabel.isHidden = true
            let hosting = NSHostingView(rootView: SetupView(store: store,
                start: { [weak self] in self?.beginSession() },
                showShortcuts: { [weak self] in self?.showShortcuts() }))
            setupWindow.contentView = hosting
            setupWindow.setContentSize(hosting.fittingSize)
        }
        setupWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func showImportWizard() {
        guard browser?.isRunning != true else { return }
        if onboarding != nil { setupWindow.makeKeyAndOrderFront(nil); return }
        let model = OnboardingModel(store: store) { [weak self] in
            guard let self else { return }
            self.onboarding = nil
            self.showSetup()
        }
        onboarding = model
        setupWindow.title = "Welcome to Tab"
        titleLabel.isHidden = true
        let hosting = NSHostingView(rootView: OnboardingView(model: model))
        setupWindow.contentView = hosting
        setupWindow.setContentSize(hosting.fittingSize)
        setupWindow.makeKeyAndOrderFront(nil)
    }

    private func installCenteredTitle() {
        guard let closeButton = setupWindow.standardWindowButton(.closeButton),
              let titlebar = closeButton.superview else { return }
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titlebar.addSubview(titleLabel)
        NSLayoutConstraint.activate([
            titleLabel.centerXAnchor.constraint(equalTo: titlebar.centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor)
        ])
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
        AppTheme.shared.prepareIconForTermination()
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
        let importItem = appMenu.addItem(withTitle: "Import Chrome Logins…", action: #selector(showImportWizard), keyEquivalent: "")
        importItem.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Tab", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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
