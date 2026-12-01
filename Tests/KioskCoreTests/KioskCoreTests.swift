import Testing
@testable import KioskCore
import Foundation

struct KioskCoreTests {
    @Test func allowlistMatchesHostBoundaries() throws {
        let policy = try NavigationPolicy(domains: "AAMC.org\nuworld.com, aamc.org", restricted: true)
        #expect(policy.domains == ["aamc.org", "uworld.com"])
        for address in ["https://aamc.org", "https://login.aamc.org/path", "https://MCAT.UWORLD.COM", "https://aamc.org./"] {
            #expect(policy.allows(try #require(URL(string: address))))
        }
        for address in ["https://evilaamc.org", "https://aamc.org.evil.com", "https://aamc.org@evil.com", "https://evil.com/aamc.org", "http://aamc.org", "file:///tmp/aamc.org", "javascript:alert(1)", "https://user@aamc.org"] {
            #expect(!policy.allows(try #require(URL(string: address))))
        }
    }

    @Test func rejectsMalformedConfiguration() {
        for domain in ["https://aamc.org", "*.aamc.org", "aamc.org/login", "aamc.org:443", ".aamc.org", "aamc..org", "-aamc.org", "aamc-.org", "aamc.org..", "localhost"] {
            #expect(throws: SettingsError.self) { try NavigationPolicy(domains: domain, restricted: true) }
        }
        #expect(throws: SettingsError.self) { try NavigationPolicy(domains: " \n", restricted: true) }
    }

    @Test func unrestrictedModeStillRequiresHTTPS() throws {
        let policy = try NavigationPolicy(domains: "", restricted: false)
        #expect(policy.allows(try #require(URL(string: "https://example.com"))))
        #expect(!policy.allows(try #require(URL(string: "mailto:user@example.com"))))
        #expect(!policy.allows(try #require(URL(string: "http://example.com"))))
    }

    @Test func sessionSettingsValidationAndRoundTrip() throws {
        var settings = KioskSettings()
        _ = try settings.validated()
        settings.startAddress = "https://outside.example"
        #expect(try settings.validated().url.host == "aamc.org")
        settings.restrictNavigation = false
        _ = try settings.validated()
        settings.durationMinutes = -1
        #expect(throws: SettingsError.self) { try settings.validated() }
        settings.durationMinutes = 1441
        #expect(throws: SettingsError.self) { try settings.validated() }
        settings.durationMinutes = 95
        settings.zoom = 1.4
        settings.preventAppSwitching = true
        let restored = try JSONDecoder().decode(KioskSettings.self, from: JSONEncoder().encode(settings))
        #expect(settings == restored)
        settings.startAddress = "http://aamc.org"
        settings.allowedDomains = ""
        #expect(throws: SettingsError.self) { try settings.validated() }
    }

    @Test func firstAllowlistedDomainIsAlwaysTheStartPage() throws {
        var settings = KioskSettings()
        settings.allowedDomains = " \nMCAT.UWORLD.COM\naamc.org\nuworld.com"
        #expect(try settings.validated().url.absoluteString == "https://mcat.uworld.com")
        settings.allowedDomains = "aamc.org\nuworld.com"
        #expect(try settings.validated().url.host == "aamc.org")
        settings.restrictNavigation = false
        #expect(try settings.validated().url.host == "aamc.org")
        settings.allowedDomains = ""
        settings.startAddress = "https://example.com"
        #expect(try settings.validated().url.host == "example.com")
        settings.restrictNavigation = true
        #expect(throws: SettingsError.self) { try settings.validated() }
    }

    @Test func deadlineSurvivesSleepAndClockProgress() {
        let start = Date(timeIntervalSince1970: 1_000)
        let deadline = SessionDeadline(minutes: 2, now: start)
        #expect(deadline.remainingSeconds(at: start) == 120)
        #expect(deadline.remainingSeconds(at: start.addingTimeInterval(59.5)) == 61)
        #expect(!deadline.hasExpired(at: start.addingTimeInterval(119.9)))
        #expect(deadline.hasExpired(at: start.addingTimeInterval(120)))
        #expect(deadline.hasExpired(at: start.addingTimeInterval(3600)))
        #expect(deadline.remainingSeconds(at: start.addingTimeInterval(3600)) == 0)
        let untimed = SessionDeadline(minutes: 0, now: start)
        #expect(untimed.remainingSeconds(at: start) == nil)
        #expect(!untimed.hasExpired(at: start.addingTimeInterval(1_000_000)))
    }
}
