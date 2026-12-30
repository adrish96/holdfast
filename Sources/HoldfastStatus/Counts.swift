import Darwin
import Foundation
import HoldfastCore

/// `counts.json` in the user's Library: how often each blocked site was visited each day, for 30 days. Never which page, or when.
/// Brave's helper adds to it. The app shows and deletes it.
public struct VisitCounts: Sendable {
    public struct Row: Codable, Equatable, Sendable {
        public var site: String, day: String, count: Int
        public init(site: String, day: String, count: Int) { self.site = site; self.day = day; self.count = count }
    }
    public static let days = 30
    let folder: String
    private var path: String { folder + "/counts.json" }
    public init(folder: String) { self.folder = folder }

    /// Newest day first.
    public func rows() -> [Row] { read().sorted { ($1.day, $0.site) < ($0.day, $1.site) } }

    /// Counting is off when the file is there and locked against writing. That needs no other setting, and the helper only has
    /// to look at its own file.
    public var isOn: Bool { var info = stat(); return stat(path, &info) != 0 || info.st_mode & 0o200 != 0 }
    public func turn(on: Bool) {
        locked { if !FileManager.default.fileExists(atPath: path) { if on { return }; write([]) }; chmod(path, on ? 0o600 : 0o400) }
    }

    public func add(_ site: Site, now: Date = Date(), zone: TimeZone = .current) {
        locked {
            guard isOn else { return }
            var rows = recent(read(), now, zone); let today = Self.day(now, zone)
            if let index = rows.firstIndex(where: { $0.site == site.domain && $0.day == today }) { rows[index].count += 1 } else { rows.append(Row(site: site.domain, day: today, count: 1)) }
            write(rows)
        }
    }
    /// Drops days older than 30.
    public func prune(now: Date = Date(), zone: TimeZone = .current) {
        locked { let rows = read(), kept = recent(rows, now, zone); if kept != rows { replace(with: kept) } }
    }
    public func deleteAll() { locked { if FileManager.default.fileExists(atPath: path) { replace(with: []) } } }

    // MARK: Helpers

    private func read() -> [Row] {
        var info = stat()
        guard stat(path, &info) == 0, info.st_size < 1_000_000, let data = FileManager.default.contents(atPath: path), let rows = try? JSONDecoder().decode([Row].self, from: data) else { return [] }
        return rows.filter { (try? Site($0.site))?.domain == $0.site && $0.count > 0 && $0.day.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil }.prefix(10_000).map { $0 }
    }
    private func recent(_ rows: [Row], _ now: Date, _ zone: TimeZone) -> [Row] {
        let first = Self.day(now.addingTimeInterval(-Double(Self.days - 1) * 86_400), zone), last = Self.day(now.addingTimeInterval(86_400), zone)
        return rows.filter { $0.day >= first && $0.day <= last }
    }
    /// Keeps the lock that means "off".
    private func replace(with rows: [Row]) { let wasOn = isOn; write(rows); if !wasOn { chmod(path, 0o400) } }
    private func write(_ rows: [Row]) {
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(rows) else { return }
        try? data.write(to: URL(filePath: path), options: .atomic); chmod(path, 0o600)
    }

    static func day(_ date: Date, _ zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    /// Two helpers and the app use this file. The lock is on the folder, because the file is replaced each time.
    private func locked(_ body: () -> Void) {
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let descriptor = open(folder, O_RDONLY | O_CLOEXEC)
        guard descriptor >= 0 else { return }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX) == 0 else { return }
        body()
        flock(descriptor, LOCK_UN)
    }
}
