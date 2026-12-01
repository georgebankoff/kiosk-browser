import AppKit
import SwiftUI
import Combine
import WebKit
import KioskCore

@MainActor
final class OnboardingModel: ObservableObject {
    enum Step { case websites, chrome, complete }
    @Published var step: Step = .websites
    @Published var domains: String
    @Published var profile: URL?
    @Published var error: String?
    @Published var isImporting = false
    @Published var summary = ""
    @Published var detail = ""
    private let store: SettingsStore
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
                detail = count > 0 ? "Some websites may still ask you to sign in again." : "No matching, supported sessions were found. You can sign in inside Kiosk Browser."
                if batch.skipped > 0 { detail += " \(batch.skipped) expired or unsupported cookies were skipped." }
                step = .complete
            } catch { self.error = error.localizedDescription }
        }
    }

    func complete() {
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

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            switch model.step {
            case .websites:
                Text("Your websites").font(.title2.weight(.semibold))
                Text("One domain per line. The first opens when you start.").foregroundStyle(.secondary)
                TextEditor(text: $model.domains)
                    .font(.system(.body, design: .monospaced))
                    .scrollContentBackground(.hidden).padding(10).frame(height: 140)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel("Website domains")
                errorMessage
                Spacer(minLength: 0)
                HStack {
                    Button("Set up later") { model.complete() }
                    Spacer()
                    Button("Continue") { model.next() }.buttonStyle(.borderedProminent)
                }
            case .chrome:
                Text("Bring your Chrome logins").font(.title2.weight(.semibold))
                Text("Import session cookies for your websites from a Chrome profile. Passwords and passkeys aren’t copied.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text(model.profile?.lastPathComponent ?? "No profile selected").foregroundStyle(.secondary)
                    Spacer()
                    Button("Choose profile…") { model.chooseProfile() }
                        .disabled(model.isImporting)
                }
                Text("macOS may ask to allow access to Chrome Safe Storage. Some sites may require a fresh sign-in.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if model.isImporting { ProgressView("Importing…").controlSize(.small) }
                errorMessage
                Spacer(minLength: 0)
                HStack {
                    Button("Back") { model.step = .websites; model.error = nil }
                    Button("Skip import") { model.complete() }
                    Spacer()
                    Button("Import") { model.importSessions() }.buttonStyle(.borderedProminent)
                        .disabled(model.profile == nil)
                }
                .disabled(model.isImporting)
            case .complete:
                Image(systemName: "checkmark.circle").font(.system(size: 32)).foregroundStyle(Color(nsColor: .systemBlue))
                Text(model.summary).font(.title2.weight(.semibold))
                Text(model.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                HStack {
                    Button("Try another profile") { model.step = .chrome }
                    Spacer()
                    Button("Done") { model.complete() }.buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(28).frame(minWidth: 520, minHeight: 380)
        .tint(Color(nsColor: .systemBlue))
        .background(Color(nsColor: .windowBackgroundColor)).preferredColorScheme(.dark)
    }

    @ViewBuilder private var errorMessage: some View {
        if let error = model.error { Text(error).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
    }
}
