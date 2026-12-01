import AppKit
import SwiftUI
import Combine
import WebKit
import KioskCore

@MainActor
final class OnboardingModel: ObservableObject {
    enum Step { case websites, chrome, complete, shortcuts }
    @Published var step: Step = .websites
    @Published var domains: String
    @Published var profile: URL?
    @Published var error: String?
    @Published var isImporting = false
    @Published var summary = ""
    @Published var detail = ""
    fileprivate let store: SettingsStore
    private var shortcutsBackStep: Step = .websites
    private let finish: () -> Void

    init(store: SettingsStore, finish: @escaping () -> Void) {
        self.store = store
        self.finish = finish
        domains = store.settings.allowedDomains
    }

    func next() {
        do {
            _ = try NavigationPolicy(domains: domains, restricted: true)
            store.settings.allowedDomains = domains
            store.save()
            error = nil
            step = .chrome
        } catch { self.error = error.localizedDescription }
    }

    func chooseProfile() {
        guard let parent = NSApp.keyWindow else { return }
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.allowsMultipleSelection = false
        picker.prompt = "Choose"
        picker.message = "Choose your Chrome profile folder, such as Default or Profile 1."
        picker.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Google/Chrome")
        picker.beginSheetModal(for: parent) { [weak self] response in
            if response == .OK { self?.profile = picker.url; self?.error = nil }
        }
    }

    func importSessions() {
        guard let profile, !isImporting else { return }
        isImporting = true
        error = nil
        Task {
            let scoped = profile.startAccessingSecurityScopedResource()
            defer {
                if scoped { profile.stopAccessingSecurityScopedResource() }
                isImporting = false
            }
            do {
                let domains = try NavigationPolicy(domains: domains, restricted: true).domains
                let batch = try await Task.detached(priority: .userInitiated) {
                    try ChromeSessionImport.read(profile: profile, domains: domains)
                }.value
                let cookieStore = WKWebsiteDataStore.default().httpCookieStore
                for record in batch.cookies {
                    if let cookie = record.httpCookie() {
                        await withCheckedContinuation { continuation in
                            cookieStore.setCookie(cookie) { continuation.resume() }
                        }
                    }
                }
                // Verify acceptance in WebKit rather than reporting attempted writes as imports.
                let expected = Dictionary(batch.cookies.map { (CookieIdentity(domain: $0.domain, path: $0.path, name: $0.name), $0.value) }, uniquingKeysWith: { _, last in last })
                let count = await withCheckedContinuation { continuation in
                    cookieStore.getAllCookies { cookies in
                        let count = cookies.filter {
                            expected[CookieIdentity(domain: $0.domain, path: $0.path, name: $0.name)] == $0.value
                        }.count
                        continuation.resume(returning: count)
                    }
                }
                summary = count > 0 ? "Imported \(count) session cookies." : "No sessions imported."
                detail = count > 0 ? "Some websites may still ask you to sign in again." : "No matching, supported sessions were found. You can sign in inside Tab."
                if batch.skipped > 0 { detail += " \(batch.skipped) expired or unsupported cookies were skipped." }
                step = .complete
            } catch { self.error = error.localizedDescription }
        }
    }

    func showShortcuts() {
        guard !isImporting else { return }
        shortcutsBackStep = step
        error = nil
        step = .shortcuts
    }

    func backFromShortcuts() {
        step = shortcutsBackStep
    }

    func complete() {
        guard step == .shortcuts else { return }
        guard !isImporting else { return }
        store.completeOnboarding()
        finish()
    }
}

private struct CookieIdentity: Hashable, Sendable {
    let domain: String
    let path: String
    let name: String
    init(domain: String, path: String, name: String) {
        self.domain = domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        self.path = path
        self.name = name
    }
}

struct OnboardingView: View {
    @ObservedObject var model: OnboardingModel
    @ObservedObject private var theme = AppTheme.shared

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                TabBrand(isPink: theme.isPink)
                    .padding(.top, 28)
                Text(title)
                    .font(.system(size: 28, weight: .medium))
                    .tracking(-1)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 30)

                stepContent
                    .frame(maxWidth: .infinity, minHeight: 190, alignment: .top)
                    .padding(.top, 24)

                Spacer(minLength: 16)
                if let error = model.error {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                }

                Button(action: advance) {
                    HStack(spacing: 12) {
                        Text(primaryTitle)
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 15, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .contentShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(PrimaryActionButtonStyle(color: theme.accentNSColor))
                .keyboardShortcut(.defaultAction)
                .disabled(model.isImporting || (model.step == .chrome && model.profile == nil))
                .padding(.top, 24)
                .padding(.bottom, 24)
            }
            .padding(.horizontal, 38)

            Divider()
            HStack {
                Button(action: goBack) {
                    HStack(spacing: 6) {
                        if model.step == .chrome || model.step == .shortcuts {
                            Image(systemName: "chevron.left").font(.system(size: 10, weight: .medium))
                        }
                        Text(secondaryTitle)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(QuietActionButtonStyle())
                .disabled(model.isImporting)
                Spacer()
                if model.step == .chrome {
                    Button("Skip import") { model.showShortcuts() }
                        .buttonStyle(QuietActionButtonStyle())
                        .disabled(model.isImporting)
                } else {
                    Text(stepNumber).foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 12))
            .frame(height: 58)
            .padding(.horizontal, 38)
        }
        .frame(width: 560, height: 560)
        .tint(theme.accent)
        .background(AppTheme.background)
        .preferredColorScheme(.dark)
    }

    private var title: String {
        switch model.step {
        case .websites: "Your websites"
        case .chrome: "Bring your Chrome logins"
        case .complete: model.summary
        case .shortcuts: "Keyboard shortcuts"
        }
    }

    private var primaryTitle: String {
        switch model.step {
        case .websites, .complete: "Continue"
        case .chrome: model.isImporting ? "Importing…" : "Import logins"
        case .shortcuts: "Get started"
        }
    }

    private var secondaryTitle: String {
        switch model.step {
        case .websites: "Set up later"
        case .chrome, .shortcuts: "Back"
        case .complete: "Try another profile"
        }
    }

    private var stepNumber: String {
        switch model.step {
        case .websites: "1 of 3"
        case .chrome, .complete: "2 of 3"
        case .shortcuts: "3 of 3"
        }
    }

    private func advance() {
        switch model.step {
        case .websites: model.next()
        case .chrome: model.importSessions()
        case .complete: model.showShortcuts()
        case .shortcuts: model.complete()
        }
    }

    private func goBack() {
        switch model.step {
        case .websites: model.showShortcuts()
        case .chrome: model.step = .websites; model.error = nil
        case .complete: model.step = .chrome; model.error = nil
        case .shortcuts: model.backFromShortcuts()
        }
    }

    @ViewBuilder private var stepContent: some View {
        switch model.step {
        case .websites:
            VStack(alignment: .leading, spacing: 12) {
                TextEditor(text: $model.domains)
                    .font(.system(.body, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .frame(height: 132)
                    .background(AppTheme.input, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.border))
                    .accessibilityLabel("Website domains")
                Text("One domain per line. The first opens on start.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
        case .chrome:
            VStack(alignment: .leading, spacing: 16) {
                Text("Choose your Chrome profile folder, such as Default or Profile 1.")
                    .font(.system(size: 13)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    Divider()
                    Button { model.chooseProfile() } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "person.crop.circle")
                                .font(.system(size: 17)).foregroundStyle(.secondary)
                            Text("Chrome profile").font(.system(size: 14))
                            Spacer(minLength: 8)
                            Text(model.profile?.lastPathComponent ?? "Choose…")
                                .font(.system(size: 13)).foregroundStyle(.secondary)
                                .lineLimit(1).truncationMode(.middle)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                        }
                        .frame(height: 62)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isImporting)
                    .accessibilityLabel(model.profile.map { "Chrome profile, \($0.lastPathComponent)" } ?? "Choose Chrome profile")
                    Divider()
                }
                Text("Copies website sessions. Passwords and passkeys stay in Chrome. Some sites may ask you to sign in again.")
                    .font(.system(size: 13)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("macOS may ask for access to Chrome Safe Storage.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if model.isImporting {
                    ProgressView().controlSize(.small).accessibilityLabel("Importing sessions")
                }
            }
        case .complete:
            VStack(spacing: 24) {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(theme.accent)
                Text(model.detail)
                    .font(.system(size: 13)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 24)
        case .shortcuts:
            ShortcutGuide(store: model.store)
        }
    }
}

private struct ShortcutGuide: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            shortcutRow("End session", detail: "Return to setup.", shortcut: store.shortcuts[.endSession])
            Divider()
            shortcutRow(store.settings.restrictNavigation ? "Choose website" : "Open URL bar",
                        detail: store.settings.restrictNavigation ? "Pick a permitted site. Esc closes the menu." : "Type a website, then Return. Esc closes the bar.",
                        shortcut: store.shortcuts[.openAddress])
            Divider()
            shortcutRow("Customize shortcuts", detail: "Change bindings anytime.", shortcut: .settings)
        }
    }

    private func shortcutRow(_ title: String, detail: String, shortcut: KioskCore.KeyboardShortcut) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 14))
                Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Text(shortcut.display)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .frame(height: 62)
    }
}
