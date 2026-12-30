import Darwin
import Foundation
import HoldfastCore

/// `status.json` in the user's Library: what Brave's extension last said about itself. Written by the helper, read by the command
/// and the menu bar app. It has one row for normal windows and one for private windows.
public struct BrowserRow: Codable, Equatable, Sendable {
    public static let brave = "Brave", bravePrivate = "Brave private"
    public var browser: String, on: Bool
    /// Domains the extension may reach, such as x.com and twitter.com.
    public var sites: [String]
    public var seen: Double
    public init(browser: String, on: Bool, sites: [String], seen: Double) { self.browser = browser; self.on = on; self.sites = sites; self.seen = seen }
}

/// How well a browser is covered, and what is missing.
public enum Cover: Equatable, Sendable { case full, notOpen, off, needsOK([Site]) }

public struct BraveStatus: Equatable, Sendable {
    public var normal: Cover, privateWindows: Bool

    /// - Parameters:
    ///   - sites: the sites in the block, or the saved list when nothing is blocked.
    ///   - isOpen: whether Brave is running.
    public init(rows: [BrowserRow], sites: [Site], isOpen: Bool, isBlocking: Bool, now: Double) {
        // The helper writes every 5 seconds in a block, and once a minute otherwise. A row from the future is as useless as an old one.
        let limit = isBlocking ? 10.0 : 90.0
        func row(_ name: String) -> BrowserRow? { rows.first { $0.browser == name && abs(now - $0.seen) <= limit && $0.on } }
        privateWindows = row(BrowserRow.bravePrivate) != nil
        guard isOpen else { normal = .notOpen; return }
        guard let main = row(BrowserRow.brave) else { normal = .off; return }
        let missing = sites.filter { !Set($0.roots).isSubset(of: main.sites) }
        normal = missing.isEmpty ? .full : .needsOK(missing)
    }

    public static func read(_ path: String) -> [BrowserRow] {
        FileManager.default.contents(atPath: path).flatMap { try? JSONDecoder().decode([BrowserRow].self, from: $0) } ?? []
    }

    /// Whether this user has Brave open. Looks only at program names, like Activity Monitor.
    public static func isBraveOpen() -> Bool {
        var query: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: getuid())], size = 0
        guard sysctl(&query, 4, nil, &size, nil, 0) == 0 else { return false }
        var processes = [kinfo_proc](repeating: kinfo_proc(), count: size / MemoryLayout<kinfo_proc>.stride + 50)
        size = processes.count * MemoryLayout<kinfo_proc>.stride
        guard sysctl(&query, 4, &processes, &size, nil, 0) == 0 else { return false }
        return processes.prefix(size / MemoryLayout<kinfo_proc>.stride).contains { process in
            withUnsafeBytes(of: process.kp_proc.p_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) } == "Brave Browser"
        }
    }
}
