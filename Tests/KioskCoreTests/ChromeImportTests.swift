import Foundation
import Testing
import SQLite3
@testable import KioskCore

struct ChromeImportTests {
    private let password = Data("synthetic-test-password".utf8)
    private let encrypted = Data(base64Encoded: "djEw/GMJF3BwfO9p3Ik8LANmuEqGp/dK/YpEyQFBgb6zkyDD8Pig15Kc4Qxod2GKATjDgFPjA01KdrPFd+UFjuJTOg==")!
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func decryptsIndependentFixtureAndVerifiesHostBinding() throws {
        let key = try CookieCrypto.deriveKey(password: password)
        #expect(key.map { String(format: "%02x", $0) }.joined() == "0204f21df1b8359406575b7e1ccaf16f")
        #expect(try CookieCrypto.decrypt(encrypted, host: ".aamc.org", version: 24, key: key) == "synthetic-session")
        #expect(throws: ChromeImportError.self) { try CookieCrypto.decrypt(encrypted, host: ".uworld.com", version: 24, key: key) }
        #expect(throws: ChromeImportError.self) { try CookieCrypto.decrypt(Data("v20".utf8) + encrypted.dropFirst(3), host: ".aamc.org", version: 24, key: key) }
        var corrupt = encrypted
        corrupt[corrupt.count - 1] ^= 0xff
        #expect(throws: ChromeImportError.self) { try CookieCrypto.decrypt(corrupt, host: ".aamc.org", version: 24, key: key) }
    }

    @Test func importsOnlyMatchingValidCookiesAndPreservesAttributes() throws {
        try fixture { db, profile in
            try insert(db, host: ".aamc.org", name: "auth", encrypted: encrypted, persistent: true, secure: true, httpOnly: true, sameSite: 2)
            try insert(db, host: "learn.aamc.org", name: "plain", value: "safe")
            try insert(db, host: "not-aamc.org", name: "outside", encrypted: encrypted)
            try insert(db, host: ".aamc.org.example.com", name: "lookalike", encrypted: encrypted)
            try insert(db, host: ".aamc.org", name: "expired", encrypted: encrypted, persistent: true, expired: true)
            try insert(db, host: ".aamc.org", name: "partitioned", value: "skip", partition: "https://other.example")
            try insert(db, host: ".uworld.com", name: "wrong-host", encrypted: encrypted)
            var requests = 0
            let before = try Data(contentsOf: profile.appendingPathComponent("Cookies"))
            let batch = try ChromeSessionImport.read(profile: profile, domains: ["aamc.org", "uworld.com"], now: now) {
                requests += 1
                return password
            }
            #expect(requests == 1)
            #expect(batch.cookies.count == 2)
            #expect(batch.skipped == 3)
            let auth = try #require(batch.cookies.first(where: { $0.name == "auth" }))
            #expect(auth.value == "synthetic-session")
            #expect(auth.secure && auth.httpOnly && auth.sameSite == "Strict")
            let cookie = try #require(auth.httpCookie())
            #expect(cookie.isSecure && cookie.isHTTPOnly)
            #expect(cookie.sameSitePolicy?.rawValue.lowercased() == "strict")
            #expect(cookie.expiresDate == now.addingTimeInterval(3600))
            let plain = try #require(batch.cookies.first(where: { $0.name == "plain" })?.httpCookie())
            #expect(!plain.isSecure && !plain.isHTTPOnly)
            #expect(plain.domain == "learn.aamc.org")
            #expect(plain.isSessionOnly)
            #expect(try Data(contentsOf: profile.appendingPathComponent("Cookies")) == before)
        }
    }

    @Test func neverRequestsKeyForUnrelatedExpiredOrUnsupportedCookies() throws {
        try fixture { db, profile in
            try insert(db, host: ".elsewhere.example", name: "outside", encrypted: encrypted)
            try insert(db, host: ".aamc.org", name: "expired", encrypted: encrypted, persistent: true, expired: true)
            try insert(db, host: ".aamc.org", name: "unsupported", encrypted: Data("v20unsupported".utf8))
            let batch = try ChromeSessionImport.read(profile: profile, domains: ["aamc.org"], now: now) {
                Issue.record("No Keychain access should be needed")
                return password
            }
            #expect(batch.cookies.isEmpty)
            #expect(batch.skipped == 2)
        }
    }

    @Test func propagatesDeclinedKeychainAndRejectsFutureDatabaseFormats() throws {
        try fixture { db, profile in
            try insert(db, host: ".aamc.org", name: "auth", encrypted: encrypted)
            #expect(throws: ChromeImportError.self) {
                try ChromeSessionImport.read(profile: profile, domains: ["aamc.org"], now: now) { throw ChromeImportError.keychain }
            }
            try execute("UPDATE meta SET value='25'", db)
            #expect(throws: ChromeImportError.self) {
                try ChromeSessionImport.read(profile: profile, domains: ["aamc.org"], now: now) {
                    Issue.record("Future formats must be rejected before Keychain access")
                    return password
                }
            }
        }
    }

    private func fixture(_ body: (OpaquePointer, URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("kiosk-cookie-tests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        var database: OpaquePointer?
        #expect(sqlite3_open(directory.appendingPathComponent("Cookies").path, &database) == SQLITE_OK)
        let db = try #require(database)
        defer { sqlite3_close(db) }
        try execute("CREATE TABLE meta (key TEXT, value TEXT); INSERT INTO meta VALUES ('version', '24'); CREATE TABLE cookies (host_key TEXT, name TEXT, value TEXT, encrypted_value BLOB, path TEXT, expires_utc INTEGER, is_secure INTEGER, is_httponly INTEGER, samesite INTEGER, is_persistent INTEGER, top_frame_site_key TEXT);", db)
        try body(db, directory)
    }

    private func insert(_ db: OpaquePointer, host: String, name: String, value: String = "", encrypted: Data = Data(), persistent: Bool = false,
                        expired: Bool = false, secure: Bool = false, httpOnly: Bool = false, sameSite: Int = -1, partition: String = "") throws {
        let expiry = Int64((now.timeIntervalSince1970 + 11_644_473_600 + (expired ? -3600 : 3600)) * 1_000_000)
        let hex = encrypted.map { String(format: "%02x", $0) }.joined()
        try execute("INSERT INTO cookies VALUES ('\(host)', '\(name)', '\(value)', X'\(hex)', '/', \(expiry), \(secure ? 1 : 0), \(httpOnly ? 1 : 0), \(sameSite), \(persistent ? 1 : 0), '\(partition)')", db)
    }

    private func execute(_ sql: String, _ db: OpaquePointer) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw ChromeImportError.database }
    }
}
