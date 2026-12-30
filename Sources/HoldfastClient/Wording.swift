import Foundation
import HoldfastCore
import HoldfastStatus

/// Words shared by the command and the menu bar app.
public enum Wording {
    /// 24-hour time, rounded up to the next minute, so a site is never blocked after the time shown.
    public static func time(_ end: Double, _ zone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let parts = calendar.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: (end / 60).rounded(.up) * 60))
        return String(format: "%02d:%02d", parts.hour!, parts.minute!)
    }

    public static func minutesLeft(_ end: Double, _ now: Double) -> Int { Int(max(1, min(((end - now) / 60).rounded(.up), 100_000))) }

    /// "X", "X and Reddit", "X, Reddit and LinkedIn", then "4 sites".
    public static func names(_ sites: [Site]) -> String {
        let names = sites.map(\.displayName)
        switch names.count {
        case 0: return "nothing"
        case 1: return names[0]
        case 2...3: return names.dropLast().joined(separator: ", ") + " and " + names.last!
        default: return "\(names.count) sites"
        }
    }
    public static func names(_ domains: [String]) -> String { names(domains.compactMap { try? Site($0) }) }

    /// "X (x.com, twitter.com)", or just "example.com".
    public static func full(_ site: Site) -> String { site.pack == nil ? site.domain : "\(site.displayName) (\(site.roots.joined(separator: ", ")))" }

    /// "2 hours", from the longest allowed block.
    public static let longest = "\(blockLength.upperBound / 3600) hours"
    public static let rescue = "sudo /usr/local/libexec/holdfast/rescue.sh"

    /// Something the user typed, made safe to print.
    public static func safe(_ typed: String) -> String {
        String(decoding: typed.unicodeScalars.prefix(60).map { (0x20...0x7E).contains($0.value) ? UInt8($0.value) : UInt8(ascii: "?") }, as: UTF8.self)
    }

    /// One line for each browser, with what is wrong and how to fix it.
    public static func browsers(_ brave: BraveStatus, isBlocking: Bool) -> [String] {
        let still = isBlocking ? " New visits are still blocked." : ""
        var lines: [String] = []
        switch brave.normal {
        case .full: lines.append("Brave: fully covered.")
        case .notOpen: lines.append("Brave: not open. Holdfast checks it when you open it.")
        case .off: lines.append("Brave: needs attention. In brave://extensions, keep Developer mode on and turn on Holdfast. In its details, turn on \"Allow access to file URLs\".\(still)")
        case .needsOK(let sites):
            let name = names(sites)
            lines.append("Brave: needs attention. \(name) \(sites.count == 1 ? "is" : "are") not allowed yet. Click the Holdfast button in Brave, then Allow\(sites.count == 1 ? "" : " for each site").\(still)")
        }
        if !brave.privateWindows, brave.normal != .notOpen, brave.normal != .off {
            lines.append("Brave, private windows: needs attention. In brave://extensions, open Holdfast's details and turn on \"Allow in Private\".\(still)")
        }
        return lines + ["Safari: basic cover only."]
    }

    /// The longer rows of the status window.
    public static func basicCover(_ browser: String) -> String { "\(browser): basic cover only. New visits are blocked. Open tabs may keep working, and a VPN can get around it." }
    public static let tor = "Brave's Tor windows are not covered."

    /// Why a name cannot go on the list, and what to do instead.
    public static func refusal(_ reason: Refusal, _ typed: String) -> String {
        switch reason {
        case .ipAddress: return "Holdfast blocks site names, not number addresses. Use a name like reddit.com."
        case .wildcard: return "Leave out the *. Use the site's name, like reddit.com."
        case .bareEnding: return "\"\(safe(typed))\" is not a full site name. Use the full name, like reddit.com."
        case .protected: return "\(safe(typed)) can't be blocked, because your Mac relies on it."
        case .pageAddress: return "That is the address of a page. Use only the site's name, like linkedin.com."
        case .malformed: return "That is not a site name. Use a name like reddit.com."
        }
    }
}
