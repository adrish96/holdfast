import Darwin
import Foundation
import HoldfastCore
import HoldfastStatus

/// Sits between Brave and two files. It passes the current block and the saved list to the extension, and notes what the extension says about itself.
/// It has no way to reach Holdfast's service: it does not know its name, and the service would refuse it.
final class Bridge: @unchecked Sendable {
    static let origin = "chrome-extension://kkkjagjdbocejdkpanhimpnefdhoangi/"
    static let mostBytes = 65_536

    private let data: String, user: String
    private let queue = DispatchQueue(label: "local.holdfast.bridge")
    private var watch: DispatchSourceFileSystemObject?, timer: DispatchSourceTimer?
    private var lastSent: Data?, block: [Site] = [], rows: [BrowserRow] = [], lastWrite = 0.0

    init(data: String, user: String) { self.data = data; self.user = user }

    /// Runs until Brave closes the connection.
    func run() -> Never {
        signal(SIGPIPE, SIG_IGN)
        queue.sync { check(); watchFolder() }
        while let message = readMessage() { queue.sync { take(message) } }
        // Brave has closed, or the extension was turned off or removed.
        queue.sync { if !rows.isEmpty { rows = rows.map { BrowserRow(browser: $0.browser, on: false, sites: $0.sites, seen: $0.seen) }; writeStatus() } }
        exit(0)
    }

    // MARK: To the extension

    private struct Outgoing: Encodable {
        struct Entry: Encodable { let name: String, domains: [String]; init(_ site: Site) { name = site.displayName; domains = site.roots } }
        let sites: [Entry], end: Double
        /// The saved list. Left out when it is not known. Older helpers never sent it, which means the same.
        let list: [Entry]?
    }

    private func check() {
        var current: CurrentBlock?
        if let bytes = readFile(data + "/current.json") { current = try? JSONDecoder().decode(CurrentBlock.self, from: bytes) }
        let sites = (current?.sites ?? []).compactMap { try? Site($0) }
        // Anything odd means no block, never half a block.
        if let found = current, sites.count == found.sites.count, sites.count <= mostSites, found.end.isFinite { block = sites } else { block = []; current = nil }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let message = try! encoder.encode(Outgoing(sites: block.map(Outgoing.Entry.init), end: current?.end ?? 0, list: savedList()?.map(Outgoing.Entry.init)))
        if message != lastSent { lastSent = message; send(message); writeStatus() }
    }

    /// The saved list by the service's rules, or nil when it cannot be known for sure. Never half a list.
    private func savedList() -> [Site]? {
        guard let bytes = readFile(data + "/list.json") else { return hasNoList ? Site.defaults : nil }
        guard let names = try? JSONDecoder().decode([String].self, from: bytes), names.count <= mostSites else { return nil }
        let sites = names.compactMap { try? Site($0) }
        return sites.count == names.count ? sites : nil
    }

    /// There is no such file, in a folder that can be read. A folder that is gone or closed says nothing about the list.
    private var hasNoList: Bool {
        let folder = open(data, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard folder >= 0 else { return false }
        defer { close(folder) }
        var info = stat()
        return fstatat(folder, "list.json", &info, AT_SYMLINK_NOFOLLOW) != 0 && errno == ENOENT
    }

    private func send(_ message: Data) {
        var length = UInt32(message.count)
        let bytes = Data(bytes: &length, count: 4) + message
        if (try? FileHandle.standardOutput.write(contentsOf: bytes)) == nil { exit(0) }
    }

    /// Watches the folder, because the files are replaced each time and not edited. Looks every 3 seconds as well.
    private func watchFolder() {
        let folder = open(data, O_EVTONLY | O_CLOEXEC)
        if folder >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: folder, eventMask: .write, queue: queue)
            source.setEventHandler { [self] in check() }
            source.resume(); watch = source
        }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 3, repeating: 3, leeway: .milliseconds(500))
        timer.setEventHandler { [self] in
            check()
            if !block.isEmpty || now - lastWrite >= 55 { writeStatus() }
        }
        timer.resume(); self.timer = timer
    }

    private func readFile(_ path: String) -> Data? {
        let file = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard file >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: file, closeOnDealloc: true)
        guard let bytes = try? handle.read(upToCount: 1_000_001), bytes.count <= 1_000_000 else { return nil }
        return bytes
    }

    // MARK: From the extension

    private func readMessage() -> Data? {
        func read(_ count: Int) -> Data? {
            var bytes = Data()
            while bytes.count < count {
                guard let more = try? FileHandle.standardInput.read(upToCount: count - bytes.count), !more.isEmpty else { return nil }
                bytes += more
            }
            return bytes
        }
        guard let head = read(4) else { return nil }
        let length = Int(head.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
        return length <= Self.mostBytes ? read(length) : nil
    }

    private struct Incoming: Decodable { let type: String, on: Bool, sites: [String], `private`: Bool }
    private struct Visit: Decodable { let visit: String }

    /// The extension can say two things: how it is, and that a blocked site was visited. Anything else is ignored.
    private func take(_ message: Data) {
        if let visit = try? JSONDecoder().decode(Visit.self, from: message) {
            // Written down under Holdfast's own name for the site, never the text that came in, and only for a site in the block.
            if let site = block.first(where: { $0.roots.contains(visit.visit) }) { VisitCounts(folder: user).add(site) }
            return
        }
        guard let status = try? JSONDecoder().decode(Incoming.self, from: message), status.type == "status", status.sites.count <= 1000 else { return }
        // Only plain site names are written down, and during a block only names from that block.
        let wanted = Set(block.flatMap(\.roots))
        var sites: [String] = []
        for name in status.sites where (try? Site(name)) != nil && name == name.lowercased() && !sites.contains(name) && sites.count < 2 * mostSites {
            if wanted.isEmpty || wanted.contains(name) { sites.append(name) }
        }
        rows = [BrowserRow(browser: BrowserRow.brave, on: status.on, sites: sites, seen: now),
                BrowserRow(browser: BrowserRow.bravePrivate, on: status.on && status.private, sites: sites, seen: now)]
        writeStatus()
    }

    private var now: Double { Date().timeIntervalSince1970 }

    private func writeStatus() {
        guard !rows.isEmpty else { return }
        lastWrite = now
        for index in rows.indices { rows[index].seen = now }
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        try? FileManager.default.createDirectory(atPath: user, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard let bytes = try? encoder.encode(rows) else { return }
        try? bytes.write(to: URL(filePath: user + "/status.json"), options: .atomic)
    }
}
