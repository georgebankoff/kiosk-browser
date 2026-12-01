import AppKit
import WebKit
import SwiftUI
import KioskCore

private final class KioskWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class ExitConfirmationPanel: NSPanel {
    override func cancelOperation(_ sender: Any?) {
        sheetParent?.endSheet(self, returnCode: .alertFirstButtonReturn)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.keyCode == 53, event.shortcutModifiers.isEmpty {
            cancelOperation(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private final class KioskWebView: WKWebView {
    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        // Keep navigation keyboard-only and prevent WebKit's external-browser actions.
        menu.removeAllItems()
    }
}

@MainActor
final class BrowserController: NSObject, WKNavigationDelegate, WKUIDelegate {
    private let store: SettingsStore
    private let onEnd: () -> Void
    private let onShowShortcuts: () -> Void
    private let addressBar = AddressBarController()
    private let sitePicker = SitePickerController()
    private var window: KioskWindow?
    private var covers: [NSWindow] = []
    private var pages: [WKWebView] = []
    private var policy: NavigationPolicy?
    private var homeURL: URL?
    private var deadline = SessionDeadline(minutes: 0)
    private var timer: Timer?
    private var keyMonitor: Any?
    private var previousPresentation: NSApplication.PresentationOptions?
    private var exitPanel: NSPanel?
    private var screenNumber: NSNumber?
    private(set) var isRunning = false
    private var currentPage: WKWebView? { pages.last }
    var presentationWindow: NSWindow? { isRunning ? window : nil }

    init(store: SettingsStore, onEnd: @escaping () -> Void, onShowShortcuts: @escaping () -> Void) {
        self.store = store
        self.onEnd = onEnd
        self.onShowShortcuts = onShowShortcuts
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(becameActive), name: NSApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(resignedActive), name: NSApplication.didResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(displaysChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(checkDeadline), name: NSWorkspace.didWakeNotification, object: nil)
    }

    func start(url: URL, policy: NavigationPolicy, screen: NSScreen?) {
        guard !isRunning else { return }
        self.policy = policy
        homeURL = url
        deadline = SessionDeadline(minutes: store.settings.durationMinutes)
        screenNumber = (screen ?? NSScreen.main)?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        previousPresentation = NSApp.presentationOptions
        isRunning = true
        if pages.isEmpty {
            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = .default()
            configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
            pages = [makePage(configuration: configuration)]
        }
        window = KioskWindow(contentRect: screen?.frame ?? NSScreen.main?.frame ?? .zero,
                             styleMask: [.borderless], backing: .buffered, defer: false)
        window?.isReleasedWhenClosed = false
        window?.backgroundColor = .black
        window?.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        window?.hasShadow = false
        displaysChanged()
        showCurrentPage()
        applyPresentation()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        currentPage?.load(URLRequest(url: url))
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let consumed = MainActor.assumeIsolated {
                guard let self else { return false }
                return self.handleKey(event) == nil
            }
            return consumed ? nil : event
        }
        let timer = Timer(timeInterval: 1, target: self, selector: #selector(checkDeadline), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func makePage(configuration: WKWebViewConfiguration) -> WKWebView {
        let page = KioskWebView(frame: .zero, configuration: configuration)
        page.navigationDelegate = self
        page.uiDelegate = self
        page.pageZoom = store.settings.zoom
        page.allowsBackForwardNavigationGestures = false
        page.isInspectable = false
        return page
    }

    private func showCurrentPage() {
        guard let window, let page = currentPage else { return }
        window.contentView = page
        page.frame = NSRect(origin: .zero, size: window.frame.size)
        page.autoresizingMask = [.width, .height]
        window.makeFirstResponder(page)
    }

    private func applyPresentation() {
        guard isRunning else { return }
        var options: NSApplication.PresentationOptions = [.hideMenuBar, .hideDock]
        if store.settings.preventAppSwitching {
            options.formUnion([.disableProcessSwitching, .disableHideApplication])
        }
        NSApp.presentationOptions = options
    }

    func restorePresentation() {
        if let previousPresentation { NSApp.presentationOptions = previousPresentation }
    }

    @objc private func becameActive() {
        guard isRunning else { return }
        checkDeadline()
        guard isRunning else { return }
        applyPresentation()
        covers.forEach { $0.orderFront(nil) }
        window?.makeKeyAndOrderFront(nil)
    }

    @objc private func resignedActive() {
        guard isRunning else { return }
        addressBar.dismiss()
        sitePicker.dismiss()
        restorePresentation()
        window?.orderOut(nil)
        covers.forEach { $0.orderOut(nil) }
    }

    @objc private func displaysChanged() {
        guard isRunning else { return }
        let screens = NSScreen.screens
        guard let selected = screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber) == screenNumber
        }) ?? screens.first else { return }
        screenNumber = selected.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        let frame = KioskLayout.browserFrame(screenFrame: selected.frame, safeAreaTop: selected.safeAreaInsets.top,
                                            keepBelowNotch: !store.settings.expandFullscreenPastNotch)
        window?.setFrame(frame, display: true)
        if let window {
            addressBar.reposition(in: window)
            sitePicker.reposition(in: window)
        }
        covers.forEach { $0.close() }
        // A black backdrop on the selected screen hides the desktop in the excluded notch band.
        covers = screens.filter { $0 !== selected || frame != selected.frame }.map { screen in
            let cover = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            cover.isReleasedWhenClosed = false
            cover.backgroundColor = .black
            cover.hasShadow = false
            cover.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
            if NSApp.isActive { cover.orderFront(nil) }
            return cover
        }
        if NSApp.isActive { window?.makeKeyAndOrderFront(nil) }
    }

    func confirmExit() {
        guard isRunning, let window else { return }
        addressBar.dismiss()
        sitePicker.dismiss()
        if let sheet = window.attachedSheet {
            window.endSheet(sheet, returnCode: .abort)
            DispatchQueue.main.async { [weak self] in self?.confirmExit() }
            return
        }
        let panel = ExitConfirmationPanel(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = "End this session?"
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.backgroundColor = AppTheme.windowBackground
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: ExitConfirmationView { [weak window, weak panel] shouldEnd in
            guard let window, let panel, window.attachedSheet === panel else { return }
            window.endSheet(panel, returnCode: shouldEnd ? .alertSecondButtonReturn : .alertFirstButtonReturn)
        })
        panel.contentView = hosting
        panel.setContentSize(hosting.fittingSize)
        exitPanel = panel
        window.beginSheet(panel) { [weak self, weak panel] response in
            panel?.contentView = nil
            if self?.exitPanel === panel { self?.exitPanel = nil }
            if response == .alertSecondButtonReturn { self?.end() }
        }
    }

    private func end(expired: Bool = false) {
        guard isRunning else { return }
        isRunning = false
        addressBar.dismiss()
        sitePicker.dismiss()
        timer?.invalidate()
        timer = nil
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if let sheet = window?.attachedSheet { window?.endSheet(sheet, returnCode: .abort) }
        pages.forEach { $0.stopLoading() }
        // Retain the root web view and its persistent data store between sessions.
        while pages.count > 1 { pages.removeLast().removeFromSuperview() }
        currentPage?.removeFromSuperview()
        window?.contentView = nil
        window?.close()
        window = nil
        covers.forEach { $0.close() }
        covers = []
        restorePresentation()
        previousPresentation = nil
        store.save()
        onEnd()
        if expired {
            let alert = NSAlert()
            alert.messageText = "Session complete"
            alert.informativeText = "Your practice time has ended. Your login data and zoom are saved."
            if let setup = NSApp.keyWindow { alert.beginSheetModal(for: setup) }
        }
    }

    @objc private func checkDeadline() {
        if isRunning && deadline.hasExpired() { end(expired: true) }
    }

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        guard isRunning else { return event }
        if let recorder = window?.attachedSheet?.firstResponder as? ShortcutRecordButton, recorder.isRecording {
            return event
        }
        let modifiers = event.shortcutModifiers
        let command = store.shortcuts.command(keyCode: event.keyCode, modifiers: modifiers)
        if KeyboardShortcut.emergencyExit.matches(keyCode: event.keyCode, modifiers: modifiers) || command == .endSession {
            confirmExit()
            return nil
        }
        if KeyboardShortcut.settings.matches(keyCode: event.keyCode, modifiers: modifiers) {
            addressBar.dismiss()
            sitePicker.dismiss()
            onShowShortcuts()
            return nil
        }
        guard window?.attachedSheet == nil else { return event }
        checkDeadline()
        guard isRunning else { return nil }
        if addressBar.isVisible || sitePicker.isVisible {
            if command == .openAddress { openAddress(); return nil }
            // URL entry keeps normal editing keys, including custom browser bindings.
            return event
        }
        if let command {
            perform(command)
            return nil
        }
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if modifiers.contains(.command) && ["q", "h", "m", "n", "t", "p", "f", "w"].contains(key) {
            return nil
        }
        return event
    }

    private func perform(_ command: BrowserCommand) {
        switch command {
        case .openAddress: openAddress()
        case .back: currentPage?.goBack()
        case .forward: currentPage?.goForward()
        case .reload: currentPage?.reload()
        case .home:
            if let homeURL { currentPage?.load(URLRequest(url: homeURL)) }
        case .zoomIn: setZoom(store.settings.zoom + 0.1)
        case .zoomOut: setZoom(store.settings.zoom - 0.1)
        case .resetZoom: setZoom(1)
        case .timeRemaining:
            let remaining = deadline.remainingSeconds().map { "\($0 / 60) min \($0 % 60) sec remaining." } ?? "This session has no time limit."
            message("Session time", remaining)
        case .closePopup: closePopup()
        case .endSession: confirmExit()
        }
    }

    private func setZoom(_ value: Double) {
        store.settings.zoom = min(3, max(0.5, value))
        pages.forEach { $0.pageZoom = store.settings.zoom }
        store.save()
    }

    private func openAddress() {
        guard let window, window.attachedSheet == nil else { return }
        if let policy, policy.restricted {
            addressBar.dismiss()
            let sites = policy.domains.compactMap { URL(string: "https://" + $0) }
            sitePicker.show(in: window, sites: sites, currentURL: currentPage?.url) { [weak self] url in
                guard let self, self.isRunning, self.policy?.allows(url) == true else { return }
                self.currentPage?.load(URLRequest(url: url))
            }
            return
        }
        sitePicker.dismiss()
        addressBar.show(in: window, address: currentPage?.url?.absoluteString ?? homeURL?.absoluteString ?? "") { [weak self] text in
            guard let self, self.isRunning else { return nil }
            guard let url = AddressInput.url(from: text) else { return "Enter an HTTPS URL." }
            guard self.policy?.allows(url) == true else { return "Website not permitted in this session." }
            self.currentPage?.load(URLRequest(url: url))
            return nil
        }
    }

    private func closePopup() {
        guard pages.count > 1 else { return }
        let page = pages.removeLast()
        page.stopLoading()
        page.removeFromSuperview()
        showCurrentPage()
    }

    private func blocked(_ address: String) {
        message("Navigation blocked", "This address is outside this session’s permitted HTTPS websites:\n\n\(address)\n\nEnd the session with \(store.shortcuts[.endSession].display) to edit permitted domains.")
    }

    private func message(_ title: String, _ body: String) {
        guard isRunning, let window, window.attachedSheet == nil else { return }
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = body
        alert.beginSheetModal(for: window)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        guard isRunning, let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        if navigationAction.shouldPerformDownload {
            decisionHandler(.cancel)
            message("Download unavailable", "Download this file outside your practice session.")
            return
        }
        // Embedded frames/resources often use separate identity, payment, or CDN hosts.
        // Restriction applies to every top-level navigation, redirect, and popup.
        if navigationAction.targetFrame?.isMainFrame == false {
            decisionHandler(.allow)
        } else if url.absoluteString == "about:blank" || policy?.allows(url) == true {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
            blocked(url.absoluteString)
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void) {
        guard isRunning else { decisionHandler(.cancel); return }
        if navigationResponse.isForMainFrame, let url = navigationResponse.response.url,
           url.absoluteString != "about:blank", policy?.allows(url) != true {
            decisionHandler(.cancel)
            blocked(url.absoluteString)
            return
        }
        guard navigationResponse.canShowMIMEType else {
            decisionHandler(.cancel)
            message("Download unavailable", "This browser displays web pages only. Download this file outside your practice session.")
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard isRunning else { return nil }
        if let url = navigationAction.request.url, url.absoluteString != "about:blank", policy?.allows(url) != true {
            blocked(url.absoluteString)
            return nil
        }
        guard pages.count < 8 else {
            message("Too many open pages", "Close the current popup with \(store.shortcuts[.closePopup].display) before opening another.")
            return nil
        }
        let popup = makePage(configuration: configuration)
        pages.append(popup)
        showCurrentPage()
        return popup
    }

    func webViewDidClose(_ webView: WKWebView) {
        guard pages.count > 1, let index = pages.firstIndex(where: { $0 === webView }), index > 0 else { return }
        pages.remove(at: index).removeFromSuperview()
        showCurrentPage()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showLoadError(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        showLoadError(error)
    }

    private func showLoadError(_ error: Error) {
        let error = error as NSError
        guard error.code != NSURLErrorCancelled, !(error.domain == "WebKitErrorDomain" && error.code == 102) else { return }
        message("Page couldn’t load", error.localizedDescription + "\n\nPress \(store.shortcuts[.reload].display) to retry or \(store.shortcuts[.openAddress].display) to open another permitted page.")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        message("Page stopped responding", "Press \(store.shortcuts[.reload].display) to reload the page. Any unsaved answers may need to be entered again.")
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage text: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable () -> Void) {
        guard isRunning, let window, window.attachedSheet == nil else { completionHandler(); return }
        let alert = NSAlert()
        alert.messageText = frame.request.url?.host ?? "Website message"
        alert.informativeText = text
        alert.beginSheetModal(for: window) { _ in completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage text: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable (Bool) -> Void) {
        guard isRunning, let window, window.attachedSheet == nil else { completionHandler(false); return }
        let alert = NSAlert()
        alert.messageText = frame.request.url?.host ?? "Website confirmation"
        alert.informativeText = text
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { response in completionHandler(response == .alertFirstButtonReturn) }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable (String?) -> Void) {
        guard isRunning, let window, window.attachedSheet == nil else { completionHandler(nil); return }
        let alert = NSAlert()
        alert.messageText = frame.request.url?.host ?? "Website input"
        alert.informativeText = prompt
        let field = NSTextField(string: defaultText ?? "")
        field.frame = NSRect(x: 0, y: 0, width: 400, height: 24)
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { response in
            completionHandler(response == .alertFirstButtonReturn ? field.stringValue : nil)
        }
    }
}
