import Foundation
import HoldfastCore
import HoldfastStatus

/// The files a user's own programs may read, and the ones they keep themselves. Reading these never starts the service.
public struct HoldfastFiles: Sendable {
    public var data = "/Library/Application Support/Holdfast"
    public var service = "/Library/LaunchDaemons/local.holdfast.daemon.plist"
    public var user = NSHomeDirectory() + "/Library/Application Support/Holdfast"
    public var preferences = "local.holdfast.app"
    public init() {}

    public var isInstalled: Bool { FileManager.default.fileExists(atPath: service) }

    /// The running block, or nil when nothing is blocked.
    public var current: CurrentBlock? { read("current.json") }

    /// The saved list, or the default one, by the same rules as the service.
    public var list: [Site] {
        guard let names: [String] = read("list.json") else { return Site.defaults }
        return names.prefix(mostSites).compactMap { try? Site($0) }
    }

    /// How well Brave is covered, for these sites.
    public func brave(for sites: [Site], isBlocking: Bool, isOpen: Bool, now: Double) -> BraveStatus {
        BraveStatus(rows: BraveStatus.read(user + "/status.json"), sites: sites, isOpen: isOpen, isBlocking: isBlocking, now: now)
    }

    /// Whether Brave's extension has ever reported.
    public var hasStatus: Bool { FileManager.default.fileExists(atPath: user + "/status.json") }
    public var counts: VisitCounts { VisitCounts(folder: user) }

    private func read<T: Decodable>(_ name: String) -> T? {
        FileManager.default.contents(atPath: data + "/" + name).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    /// Deletes what Holdfast keeps in the user's own Library. The service deletes its own files.
    public func eraseUserFiles() {
        for name in ["status.json", "counts.json"] { try? FileManager.default.removeItem(atPath: user + "/" + name) }
        rmdir(user)
        // Not the settings file itself: macOS keeps a copy in memory and would write it back.
        UserDefaults.standard.removePersistentDomain(forName: preferences)
    }
}
