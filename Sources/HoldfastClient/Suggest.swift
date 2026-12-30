import Foundation
import HoldfastCore

/// Turns a pasted address into the whole site it belongs to: www.linkedin.com/messaging becomes linkedin.com.
public enum Suggest {
    /// Places where every address belongs to somebody else. There one more part of the name is kept.
    static let shared: Set = ["github.io", "gitlab.io", "blogspot.com", "wordpress.com", "substack.com", "tumblr.com", "pages.dev", "netlify.app", "vercel.app", "web.app"]

    public static func site(from typed: String) throws(Refusal) -> Site {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.count <= 5000 else { throw .malformed }
        // A plain number address would otherwise lose its first parts below.
        if let host = URLComponents(string: "https://" + text)?.host, isNumberAddress(host) { throw .ipAddress }
        let hasScheme = text.range(of: "^[A-Za-z][A-Za-z0-9+.-]*://", options: .regularExpression) != nil
        guard let parts = URLComponents(string: hasScheme ? text : "https://" + text), ["http", "https"].contains(parts.scheme?.lowercased()),
              let host = parts.host, !host.isEmpty else { throw .malformed }
        if isNumberAddress(host) { throw .ipAddress }
        let whole = try Site(host)  // Refuses protected names before anything is cut off.
        var labels = whole.domain.split(separator: ".").map(String.init)
        if whole.pack != nil { return whole }
        let lastTwo = labels.suffix(2).joined(separator: ".")
        let keep = isEnding(lastTwo) || shared.contains(lastTwo) ? 3 : 2
        labels = labels.suffix(keep)
        return try Site(labels.joined(separator: "."))
    }

    private static func isEnding(_ name: String) -> Bool { do { _ = try Site(name); return false } catch { return error == .bareEnding } }
    private static func isNumberAddress(_ host: String) -> Bool { do { _ = try Site(host); return false } catch { return error == .ipAddress } }
}
