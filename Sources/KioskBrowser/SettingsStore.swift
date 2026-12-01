import Foundation
import Combine
import KioskCore

@MainActor
final class SettingsStore: ObservableObject {
    @Published var settings: KioskSettings
    @Published var shortcuts: ShortcutBindings
    private let key = "kiosk.settings.v1"
    private let shortcutsKey = "kiosk.shortcuts.v1"
    private let onboardingKey = "kiosk.onboarding.complete.v1"
    var hasCompletedOnboarding: Bool { UserDefaults.standard.bool(forKey: onboardingKey) }

    func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: onboardingKey)
        save()
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: shortcutsKey),
           let stored = try? JSONDecoder().decode(ShortcutBindings.self, from: data),
           (try? stored.validated()) != nil {
            shortcuts = stored
        } else {
            shortcuts = ShortcutBindings()
        }
        if let data = UserDefaults.standard.data(forKey: key),
           var stored = try? JSONDecoder().decode(KioskSettings.self, from: data) {
            stored.zoom = stored.zoom.isFinite ? min(3, max(0.5, stored.zoom)) : 1
            settings = stored
        } else {
            settings = KioskSettings()
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(shortcuts) {
            UserDefaults.standard.set(data, forKey: shortcutsKey)
        }
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
