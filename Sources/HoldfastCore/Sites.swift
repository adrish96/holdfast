import Foundation

/// Why a name cannot go on the list.
public enum Refusal: String, Error, Codable, Sendable { case ipAddress, wildcard, bareEnding, protected, pageAddress, malformed }

/// A ready-made group of hostnames, from `Resources/sitepacks.json`. The first host is the name that gets stored.
public struct Pack: Decodable, Sendable { public let name: String; public let hosts: [String] }

/// One site on the list. The only way to make one is to pass every rule in `init`.
public struct Site: Hashable, Sendable {
    public let domain: String

    public static let packs = try! JSONDecoder().decode([Pack].self, from: Data(PackageResources.sitepacks_json))
    public static let defaults = packs.map { try! Site($0.hosts[0]) }

    /// Names the Mac itself relies on. Everything under them is protected too.
    static let protected = ["apple.com", "icloud.com", "cdn-apple.com", "mzstatic.com", "icloud-content.com", "apple-cloudkit.com",
                            "aaplimg.com", "me.com", "mac.com", "localhost", "local", "broadcasthost", "arpa"]
    /// With a two-letter country ending, these make endings such as `co.uk`, not sites.
    static let secondLevel: Set = ["ac", "co", "com", "edu", "go", "gob", "gouv", "gov", "mil", "ne", "net", "nom", "or", "org", "sch"]

    /// Checks bytes, not characters: Swift treats some look-alike letters and line endings as equal.
    public init(_ typed: String) throws(Refusal) {
        var bytes = Array(typed.utf8)
        guard !bytes.isEmpty, bytes.count <= 1000, bytes.allSatisfy({ $0 > 0x20 && $0 < 0x7F }) else { throw .malformed }
        func has(_ characters: String) -> Bool { bytes.contains(where: characters.utf8.contains) }
        if has("*") { throw .wildcard }
        if has("/?#\\") { throw .pageAddress }
        if bytes[0] == UInt8(ascii: "[") || bytes.count(where: { $0 == UInt8(ascii: ":") }) > 1 { throw .ipAddress }
        if has(":@") { throw .malformed }

        bytes = Self.lowercase(bytes)
        var labels = bytes.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
        if labels.allSatisfy(Self.isNumber) || labels.last.map(Self.isNumber) == true { throw .ipAddress }
        if labels.count == 2, labels[0].isEmpty, !labels[1].isEmpty { throw .bareEnding }
        if labels.contains(where: \.isEmpty) { throw .malformed }
        while labels.count > 1, labels[0] == "www" { labels.removeFirst() }

        let name = labels.joined(separator: ".")
        if Self.protected.contains(where: { Self.isUnder(name, $0) }) { throw .protected }
        if Self.isEnding(labels) { throw .bareEnding }
        guard name.utf8.count <= 249, labels.allSatisfy(Self.isLabel), let last = labels.last, last.utf8.count >= 2,
              last.hasPrefix("xn--") || last.utf8.allSatisfy({ (97...122).contains($0) }) else { throw .malformed }
        domain = Self.packs.first { $0.hosts.contains(name) }?.hosts[0] ?? name
    }

    public var pack: Pack? { Self.packs.first { $0.hosts[0] == domain } }
    public var displayName: String { pack?.name ?? domain }

    /// The names that go in the hosts file, which has no wildcards.
    public var hosts: [String] { pack?.hosts ?? [domain, "www." + domain] }

    /// The shortest names that cover every host: `x.com` and `twitter.com` for X.
    public var roots: [String] { hosts.filter { host in !hosts.contains { $0 != host && Self.isUnder(host, $0) } } }

    /// Whether a hostname belongs to this site, by whole labels: `netflix.com` is not under `x.com`.
    public func covers(_ host: String) -> Bool {
        let name = String(decoding: Self.lowercase(Array(host.utf8)), as: UTF8.self)
        return roots.contains { Self.isUnder(name, $0) }
    }

    /// Lower case, without a final dot. ASCII only.
    private static func lowercase(_ bytes: [UInt8]) -> [UInt8] {
        let lower = bytes.map { (65...90).contains($0) ? $0 + 32 : $0 }
        return lower.last == UInt8(ascii: ".") ? lower.dropLast() : lower
    }
    private static func isUnder(_ name: String, _ root: String) -> Bool { name == root || name.hasSuffix("." + root) }
    private static func isNumber(_ label: String) -> Bool {
        if label.hasPrefix("0x") { return label.dropFirst(2).allSatisfy(\.isHexDigit) }
        return !label.isEmpty && label.utf8.allSatisfy { (48...57).contains($0) }
    }
    private static func isEnding(_ labels: [String]) -> Bool {
        labels.count == 1 || (labels.count == 2 && labels[1].utf8.count == 2 && secondLevel.contains(labels[0]))
    }
    private static func isLabel(_ label: String) -> Bool {
        (1...63).contains(label.utf8.count) && label.first != "-" && label.last != "-"
            && label.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == UInt8(ascii: "-") }
    }
}
