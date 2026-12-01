import Foundation
import Security
import CommonCrypto
import SQLite3

public struct ImportedCookie: Sendable {
    public let domain: String
    public let name: String
    public let value: String
    public let path: String
    public let expires: Date?
    public let secure: Bool
    public let httpOnly: Bool
    public let sameSite: String?

    public func httpCookie() -> HTTPCookie? {
        var properties: [HTTPCookiePropertyKey: Any] = [
            .domain: domain, .name: name, .value: value, .path: path
        ]
        if secure { properties[.secure] = "TRUE" }
        if httpOnly { properties[.init(rawValue: "HttpOnly")] = "TRUE" }
        if let expires { properties[.expires] = expires }
        else { properties[.discard] = "TRUE" }
        if let sameSite { properties[.sameSitePolicy] = sameSite }
        return HTTPCookie(properties: properties)
    }
}

public struct CookieImportBatch: Sendable {
    public var cookies: [ImportedCookie] = []
    public var skipped = 0
}

public enum ChromeImportError: LocalizedError {
    case noCookies, database, unsupported, keychain, decryption, domains
    public var errorDescription: String? {
        switch self {
        case .noCookies: "No Chrome cookies found. Choose a profile folder such as Default or Profile 1."
        case .database: "Chrome’s cookie database couldn’t be read. Quit Chrome and try again, or choose the profile folder again."
        case .unsupported: "This Chrome cookie format isn’t supported. You can skip import and sign in inside Kiosk Browser."
        case .keychain: "Chrome Keychain access wasn’t available or was declined. Retry to allow access, or skip import."
        case .decryption: "Some Chrome cookies couldn’t be decrypted or verified."
        case .domains: "Choose between 1 and 128 website domains before importing."
        }
    }
}

/// Reads the chosen profile without modifying it. Only allowlisted rows are selected.
public enum ChromeSessionImport {
    public static func read(profile: URL, domains: [String]) throws -> CookieImportBatch {
        try read(profile: profile, domains: domains, password: chromeStoragePassword)
    }

    // Injectable only inside the module/tests; production always uses the system Keychain.
    static func read(profile: URL, domains: [String], now: Date = Date(), password: () throws -> Data) throws -> CookieImportBatch {
        guard !domains.isEmpty, domains.count <= 128 else { throw ChromeImportError.domains }
        let policy = try NavigationPolicy(domains: domains.joined(separator: "\n"), restricted: true)
        let candidates = [profile.appendingPathComponent("Network/Cookies"), profile.appendingPathComponent("Cookies")]
        guard let url = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            throw ChromeImportError.noCookies
        }
        var database: OpaquePointer?
        guard sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK, let db = database else {
            if let database { sqlite3_close(database) }
            throw ChromeImportError.database
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 5000)
        guard sqlite3_exec(db, "BEGIN", nil, nil, nil) == SQLITE_OK else { throw ChromeImportError.database }
        defer { sqlite3_exec(db, "ROLLBACK", nil, nil, nil) }
        let versionQuery = try statement("SELECT value FROM meta WHERE key='version'", db: db)
        defer { sqlite3_finalize(versionQuery) }
        guard sqlite3_step(versionQuery) == SQLITE_ROW else { throw ChromeImportError.unsupported }
        let version = sqlite3_column_int(versionQuery, 0)
        guard (23...24).contains(version) else { throw ChromeImportError.unsupported }

        let columnsQuery = try statement("PRAGMA table_info(cookies)", db: db)
        defer { sqlite3_finalize(columnsQuery) }
        var columns = Set<String>()
        while sqlite3_step(columnsQuery) == SQLITE_ROW { columns.insert(string(columnsQuery, 1)) }
        let required = ["host_key", "name", "value", "encrypted_value", "path", "expires_utc", "is_secure", "is_httponly", "samesite", "is_persistent"]
        guard required.allSatisfy(columns.contains) else { throw ChromeImportError.unsupported }
        let partition = columns.contains("top_frame_site_key") ? "top_frame_site_key" : "''"
        let conditions = policy.domains.map { _ in "(host_key = ? OR host_key = ? OR host_key LIKE ?)" }.joined(separator: " OR ")
        let query = try statement("SELECT host_key, name, value, encrypted_value, path, expires_utc, is_secure, is_httponly, samesite, is_persistent, \(partition) FROM cookies WHERE \(conditions)", db: db)
        defer { sqlite3_finalize(query) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (index, domain) in policy.domains.enumerated() {
            for (offset, value) in [domain, "." + domain, "%." + domain].enumerated() {
                guard sqlite3_bind_text(query, Int32(index * 3 + offset + 1), value, -1, transient) == SQLITE_OK else {
                    throw ChromeImportError.database
                }
            }
        }
        var result = CookieImportBatch()
        var key: Data?
        var status = sqlite3_step(query)
        while status == SQLITE_ROW {
            defer { status = sqlite3_step(query) }
            let host = string(query, 0)
            let canonicalHost = host.hasPrefix(".") ? String(host.dropFirst()) : host
            guard let origin = URL(string: "https://" + canonicalHost), policy.allows(origin), string(query, 10).isEmpty else {
                result.skipped += 1
                continue
            }
            let persistent = sqlite3_column_int(query, 9) != 0
            let expires = persistent ? Date(timeIntervalSince1970: Double(sqlite3_column_int64(query, 5)) / 1_000_000 - 11_644_473_600) : nil
            guard expires.map({ $0 > now }) ?? true else { result.skipped += 1; continue }
            let encryptedSize = Int(sqlite3_column_bytes(query, 3))
            let value: String
            if encryptedSize > 0, let bytes = sqlite3_column_blob(query, 3) {
                let encrypted = Data(bytes: bytes, count: encryptedSize)
                guard encrypted.starts(with: Data("v10".utf8)) else { result.skipped += 1; continue }
                if key == nil { key = try CookieCrypto.deriveKey(password: password()) }
                do {
                    value = try CookieCrypto.decrypt(encrypted, host: host, version: Int(version), key: key!)
                } catch {
                    result.skipped += 1
                    continue
                }
            } else {
                value = string(query, 2)
            }
            let sameSite = [0: "None", 1: "Lax", 2: "Strict"][Int(sqlite3_column_int(query, 8))]
            let cookie = ImportedCookie(domain: host, name: string(query, 1), value: value, path: string(query, 4),
                                        expires: expires, secure: sqlite3_column_int(query, 6) != 0,
                                        httpOnly: sqlite3_column_int(query, 7) != 0, sameSite: sameSite)
            if cookie.httpCookie() != nil { result.cookies.append(cookie) }
            else { result.skipped += 1 }
        }
        guard status == SQLITE_DONE else { throw ChromeImportError.database }
        return result
    }

    private static func statement(_ sql: String, db: OpaquePointer) throws -> OpaquePointer {
        var query: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &query, nil) == SQLITE_OK, let query else {
            throw ChromeImportError.database
        }
        return query
    }

    private static func string(_ query: OpaquePointer, _ column: Int32) -> String {
        sqlite3_column_text(query, column).map { String(cString: $0) } ?? ""
    }

    private static func chromeStoragePassword() throws -> Data {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "Chrome Safe Storage",
            kSecAttrAccount: "Chrome",
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data, !data.isEmpty else { throw ChromeImportError.keychain }
        return data
    }
}

enum CookieCrypto {
    static func deriveKey(password: Data) throws -> Data {
        let salt = Array("saltysalt".utf8)
        var key = Data(count: 16)
        let status = key.withUnsafeMutableBytes { output in
            password.withUnsafeBytes { secret in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), secret.baseAddress?.assumingMemoryBound(to: Int8.self), password.count,
                                    salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1), 1003,
                                    output.baseAddress!.assumingMemoryBound(to: UInt8.self), 16)
            }
        }
        guard status == kCCSuccess else { throw ChromeImportError.decryption }
        return key
    }

    static func decrypt(_ encrypted: Data, host: String, version: Int, key: Data) throws -> String {
        guard encrypted.starts(with: Data("v10".utf8)), key.count == 16 else { throw ChromeImportError.decryption }
        let ciphertext = Data(encrypted.dropFirst(3))
        let iv = [UInt8](repeating: 32, count: 16)
        var output = Data(count: ciphertext.count + 16)
        let capacity = output.count
        var written = 0
        let status = output.withUnsafeMutableBytes { destination in
            key.withUnsafeBytes { keyBytes in
                ciphertext.withUnsafeBytes { source in
                    CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                            keyBytes.baseAddress, 16, iv, source.baseAddress, ciphertext.count,
                            destination.baseAddress, capacity, &written)
                }
            }
        }
        guard status == kCCSuccess else { throw ChromeImportError.decryption }
        output.count = written
        if version >= 24 {
            let domain = Data(host.utf8)
            var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
            domain.withUnsafeBytes { _ = CC_SHA256($0.baseAddress, CC_LONG(domain.count), &digest) }
            guard output.count >= digest.count, output.prefix(digest.count) == Data(digest) else { throw ChromeImportError.decryption }
            output.removeFirst(digest.count)
        }
        guard let value = String(data: output, encoding: .utf8) else { throw ChromeImportError.decryption }
        return value
    }
}
