import Foundation

public struct KioskSettings: Codable, Equatable, Sendable {
    public var startAddress = "https://www.aamc.org"
    public var allowedDomains = "aamc.org\nuworld.com"
    public var restrictNavigation = true
    public var preventAppSwitching = false
    public var expandFullscreenPastNotch = false
    public var durationMinutes = 0
    public var zoom = 1.0

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case startAddress, allowedDomains, restrictNavigation, preventAppSwitching, expandFullscreenPastNotch, durationMinutes, zoom
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        startAddress = try values.decodeIfPresent(String.self, forKey: .startAddress) ?? startAddress
        allowedDomains = try values.decodeIfPresent(String.self, forKey: .allowedDomains) ?? allowedDomains
        restrictNavigation = try values.decodeIfPresent(Bool.self, forKey: .restrictNavigation) ?? restrictNavigation
        preventAppSwitching = try values.decodeIfPresent(Bool.self, forKey: .preventAppSwitching) ?? preventAppSwitching
        expandFullscreenPastNotch = try values.decodeIfPresent(Bool.self, forKey: .expandFullscreenPastNotch) ?? expandFullscreenPastNotch
        durationMinutes = try values.decodeIfPresent(Int.self, forKey: .durationMinutes) ?? durationMinutes
        zoom = try values.decodeIfPresent(Double.self, forKey: .zoom) ?? zoom
    }

    public func validated() throws -> (url: URL, policy: NavigationPolicy) {
        let policy = try NavigationPolicy(domains: allowedDomains, restricted: restrictNavigation)
        let address = policy.domains.first.map { "https://" + $0 } ?? startAddress
        guard let url = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https", url.host != nil,
              url.user == nil, url.password == nil else {
            throw SettingsError.invalidStartAddress
        }
        guard (0...1440).contains(durationMinutes) else { throw SettingsError.invalidDuration }
        guard policy.allows(url) else { throw SettingsError.startAddressNotAllowed }
        return (url, policy)
    }
}

public enum SettingsError: LocalizedError {
    case invalidStartAddress, invalidDomain(String), emptyDomains, startAddressNotAllowed, invalidDuration

    public var errorDescription: String? {
        switch self {
        case .invalidStartAddress: "Enter a complete HTTPS start address, such as https://www.aamc.org."
        case .invalidDomain(let domain): "Invalid domain: \(domain). Enter host names only, such as aamc.org (no URLs, paths, ports, or wildcards)."
        case .emptyDomains: "Add at least one permitted domain, or turn off site restrictions."
        case .startAddressNotAllowed: "The start address is outside your permitted domains. Add its domain to the list."
        case .invalidDuration: "Session length must be between 0 and 1,440 minutes. Use 0 for an untimed session."
        }
    }
}

public struct NavigationPolicy: Sendable {
    public let domains: [String]
    public let restricted: Bool

    public init(domains text: String, restricted: Bool) throws {
        self.restricted = restricted
        let entries = text.components(separatedBy: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",")))
            .filter { !$0.isEmpty }
        var parsed: [String] = []
        for entry in entries {
            let domain = entry.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            let labels = domain.split(separator: ".", omittingEmptySubsequences: false)
            guard domain.count <= 253, labels.count >= 2,
                  labels.allSatisfy({ label in
                      !label.isEmpty && label.count <= 63 && label.first != "-" && label.last != "-" &&
                      label.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }
                  }), !entry.hasPrefix("."), !entry.hasSuffix("..") else {
                throw SettingsError.invalidDomain(entry)
            }
            if !parsed.contains(domain) { parsed.append(domain) }
        }
        if restricted && parsed.isEmpty { throw SettingsError.emptyDomains }
        self.domains = parsed
    }

    public func allows(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let rawHost = url.host,
              url.user == nil, url.password == nil else { return false }
        let host = rawHost.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return !restricted || domains.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}

/// An absolute deadline keeps the timer accurate across sleep and inactive run loops.
public struct SessionDeadline: Sendable {
    public let end: Date?
    public init(minutes: Int, now: Date = Date()) {
        end = minutes > 0 ? now.addingTimeInterval(Double(minutes) * 60) : nil
    }
    public func remainingSeconds(at now: Date = Date()) -> Int? {
        end.map { max(0, Int(ceil($0.timeIntervalSince(now)))) }
    }
    public func hasExpired(at now: Date = Date()) -> Bool {
        end.map { now >= $0 } ?? false
    }
}
