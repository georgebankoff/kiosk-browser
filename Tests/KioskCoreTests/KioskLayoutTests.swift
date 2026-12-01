import Foundation
import CoreGraphics
import Testing
@testable import KioskCore

struct KioskLayoutTests {
    @Test func staysBelowNotchByDefaultAndExpandsOnlyWhenEnabled() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        var settings = KioskSettings()
        #expect(!settings.expandFullscreenPastNotch)
        #expect(KioskLayout.browserFrame(screenFrame: screen, safeAreaTop: 32, keepBelowNotch: !settings.expandFullscreenPastNotch).height == 950)
        settings.expandFullscreenPastNotch = true
        #expect(KioskLayout.browserFrame(screenFrame: screen, safeAreaTop: 32, keepBelowNotch: !settings.expandFullscreenPastNotch) == screen)
    }

    @Test func excludesOnlyTheTopNotchBandWhenEnabled() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let frame = KioskLayout.browserFrame(screenFrame: screen, safeAreaTop: 32, keepBelowNotch: true)
        #expect(frame == CGRect(x: 0, y: 0, width: 1512, height: 950))
        #expect(frame.maxY == screen.maxY - 32)
        #expect(frame.minY == screen.minY)
        #expect(KioskLayout.browserFrame(screenFrame: screen, safeAreaTop: 32, keepBelowNotch: false) == screen)
        #expect(KioskLayout.browserFrame(screenFrame: screen, safeAreaTop: 0, keepBelowNotch: true) == screen)
    }

    @Test func supportsDisplaysAtNegativeAndNonzeroOrigins() {
        let screen = CGRect(x: -1800, y: 400, width: 1512, height: 982)
        let frame = KioskLayout.browserFrame(screenFrame: screen, safeAreaTop: 37, keepBelowNotch: true)
        #expect(frame == CGRect(x: -1800, y: 400, width: 1512, height: 945))
        for inset: CGFloat in [-1, .nan, .infinity, 982, 2000] {
            #expect(KioskLayout.browserFrame(screenFrame: screen, safeAreaTop: inset, keepBelowNotch: true) == screen)
        }
    }

    @Test func savesNotchPreferenceAndLoadsOlderSettingsWithoutResettingThem() throws {
        var settings = KioskSettings()
        settings.allowedDomains = "uworld.com\naamc.org"
        settings.preventAppSwitching = true
        settings.durationMinutes = 95
        settings.zoom = 1.4
        settings.expandFullscreenPastNotch = true
        let encoded = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(KioskSettings.self, from: encoded) == settings)

        var legacy = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacy.removeValue(forKey: "expandFullscreenPastNotch")
        let restored = try JSONDecoder().decode(KioskSettings.self, from: JSONSerialization.data(withJSONObject: legacy))
        settings.expandFullscreenPastNotch = false
        #expect(restored == settings)
    }
}
