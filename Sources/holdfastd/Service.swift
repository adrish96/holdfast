import Darwin
import Foundation
import HoldfastCore

/// Holds one block in place and lets go on time. Everything here runs on one queue.
/// One rule covers every half-finished case: the record is never deleted while Holdfast's lines are still in the hosts file.
final class Service {
    private let clock: Clock, store: Store, hosts: HostsEditor, hostsPath: String, clearCache: () -> Void
    private var block: (record: BlockRecord, sites: [Site])?
    /// The block is over, or its record cannot be trusted, and the hosts file still has to be cleaned.
    private var ending = false
    /// Tries at reading a record that is there but cannot be read. After a minute it counts as untrusted.
    private var unreadable: Int?
    private var notSaved = false, notClean = false, notBlocking = false
    private var hostsMark: HostsMark?
    /// What can still be undone, on the continuous clock. Only in memory, so a restart of the service ends it.
    private var startUndoable: Double?, addUndoable: (site: Site, wasSaved: Bool, until: Double)?
    private var lastRequest: Double

    /// Changes whenever anyone changes the hosts file.
    private struct HostsMark: Equatable { let inode: UInt64, size: Int64, seconds: Int, nanoseconds: Int }

    init(clock: Clock, store: Store, hosts: HostsEditor, hostsPath: String, clearCache: @escaping () -> Void) {
        self.clock = clock; self.store = store; self.hosts = hosts; self.hostsPath = hostsPath; self.clearCache = clearCache
        lastRequest = clock.continuous()
    }

    /// True after 20 quiet seconds without a block. launchd starts the service again when someone calls. The wait has to be
    /// longer than launchd's 10 seconds between starts, or a start right after an exit would be slow.
    var canStop: Bool { block == nil && !busy && clock.continuous() - lastRequest > 20 }

    // MARK: At launch

    /// Picks up a block after a crash or a restart, or clears what is left of one.
    func resume() {
        let now = clock.continuous(), boot = clock.boot()
        let data: Data?
        do { data = try store.read(.state); unreadable = nil } catch {
            unreadable = (unreadable ?? 0) + 1
            if unreadable! < 60 { return }
            unreadable = nil; data = nil
        }
        guard let data, let saved = BlockRecord.read(data, continuous: now, boot: boot) else { return finish() }
        var record = saved.record
        if record.checkpoint.boot != boot {
            // Real time passed while the Mac was off. A clock that went back gives no credit, and never adds time.
            let wall = clock.wall(), left = record.end - max(wall, record.checkpoint.wall), shift = wall + left - record.end
            record.start += shift; record.end += shift
            record.checkpoint = Checkpoint(wall: wall, continuous: now, boot: boot)
        }
        block = (record, saved.sites)
        if record.remaining(now) <= 0 { return finish() }
        save()
        writeCurrent()
        repairHosts()
    }

    // MARK: Once a second

    func tick() {
        if ending { return finish() }
        if unreadable != nil { return resume() }
        guard let record = block?.record else { return }
        let now = clock.continuous(), expected = record.checkpoint.wall + now - record.checkpoint.continuous
        if record.remaining(now) <= 0 { return finish() }
        let jump = clock.wall() - expected
        if abs(jump) > 1 || now - record.checkpoint.continuous >= 30 || notSaved { checkpoint(now, expected, jump) }
        if hostsMark == nil || hostsMark != markHosts() { repairHosts() }
    }

    /// Saves how far the block has come. When the Mac's clock was changed, the shown times move with it and the time left does not.
    private func checkpoint(_ now: Double, _ expected: Double, _ jump: Double) {
        guard var record = block?.record else { return }
        let shift = abs(jump) > 1 ? jump.rounded() : 0
        record.start += shift; record.end += shift
        record.checkpoint = Checkpoint(wall: expected + shift, continuous: now, boot: record.checkpoint.boot)
        block?.record = record
        save()
        if shift != 0 { writeCurrent() }
        hostsMark = nil  // Read the hosts file again at every checkpoint, even if it looks unchanged.
    }

    private func save() {
        guard let record = block?.record else { return }
        notSaved = (try? store.write(.state, record)) == nil
    }

    private func writeCurrent() {
        guard let record = block?.record else { return }
        try? store.write(.current, CurrentBlock(sites: record.sites, end: record.end))
    }

    private func repairHosts() {
        guard let sites = block?.sites else { return }
        hostsMark = nil
        // The mark is taken before the contents are found to be right, so no change can slip in between unnoticed.
        for _ in 0..<3 {
            let mark = markHosts()
            guard let changed = try? hosts.update(sites, createIfMissing: true) else { notBlocking = true; return }
            notBlocking = false
            if !changed { hostsMark = mark; return }
            clearCache()
        }
    }

    private func markHosts() -> HostsMark? {
        var info = stat()
        guard lstat(hostsPath, &info) == 0 else { return nil }
        return HostsMark(inode: info.st_ino, size: info.st_size, seconds: info.st_ctimespec.tv_sec, nanoseconds: info.st_ctimespec.tv_nsec)
    }

    /// Ends the block: hosts file first, record last. Runs again every second until all of it worked.
    private func finish() {
        ending = true
        do { if try hosts.update([]) { clearCache() } }
        catch .missing {}
        // With no block on record, a hosts file that is not an ordinary file was never Holdfast's to clean.
        catch .notOrdinaryFile where block == nil && !hasRecord {}
        catch { if !notClean { clearCache() }; notClean = true; return }
        notClean = false
        do { try store.delete(.current); try store.delete(.state) } catch { notSaved = true; return }
        startUndoable = nil; addUndoable = nil
        block = nil; ending = false; notSaved = false; notBlocking = false; hostsMark = nil
    }

    // MARK: Requests. A refusal returns at once and changes nothing.

    func start(seconds: Int) -> Answer {
        if busy { return answer(.hostsFile) }
        if block != nil { return answer(.alreadyBlocking) }
        guard blockLength.contains(seconds) else { return answer(.badLength) }
        guard let sites = try? list() else { return answer(.cannotSave) }
        guard !sites.isEmpty else { return answer(.emptyList) }
        let wall = clock.wall(), start = wall.rounded(.up)
        let record = BlockRecord(sites: sites.map(\.domain), start: start, end: start + Double(seconds),
                                 checkpoint: Checkpoint(wall: wall, continuous: clock.continuous(), boot: clock.boot()))
        if let problem = commit(record, sites) { return answer(problem) }
        startUndoable = clock.continuous() + undoTime; addUndoable = nil
        return answer(.ok)
    }

    func extend(seconds: Int) -> Answer {
        guard let (old, sites) = running else { return answer(.notBlocking) }
        guard seconds >= 60 else { return answer(.badLength) }
        guard seconds <= room else { return answer(.tooLong) }
        var record = old
        record.end += Double(seconds)
        if let problem = commit(record, sites) { return answer(problem) }
        return answer(.ok)
    }

    func add(_ typed: String) -> Answer {
        let site: Site
        do { site = try Site(typed) } catch { var refused = answer(.badSite); refused.refusal = error; return refused }
        guard var saved = try? list() else { return answer(.cannotSave) }
        let isSaved = saved.contains(site), isBlocked = running.map { $0.sites.contains(site) } ?? true
        if isSaved && isBlocked { return answer(.alreadyListed) }
        guard saved.count < mostSites || isSaved else { return answer(.listFull) }
        // During a block the site joins the block and the list together, or neither.
        if !isBlocked, var (record, sites) = running {
            guard sites.count < mostSites else { return answer(.listFull) }
            sites.append(site); record.sites.append(site.domain)
            if let problem = commit(record, sites, list: isSaved ? nil : saved + [site]) { return answer(problem) }
        } else {
            saved.append(site)
            guard (try? store.write(.list, saved.map(\.domain))) != nil else { return answer(.cannotSave) }
        }
        addUndoable = (site, isSaved, clock.continuous() + undoTime)
        return answer(.ok)
    }

    func remove(_ typed: String) -> Answer {
        if block != nil || busy { return answer(.blocking) }
        guard let saved = try? list() else { return answer(.cannotSave) }
        guard let site = try? Site(typed), saved.contains(site) else { return answer(.notListed) }
        guard (try? store.write(.list, saved.filter { $0 != site }.map(\.domain))) != nil else { return answer(.cannotSave) }
        addUndoable = nil
        return answer(.ok)
    }

    /// Ends a block that was started by mistake. Nothing done during the block gives more time for this.
    func undoStart() -> Answer {
        guard running != nil else { return answer(.notBlocking) }
        guard let until = startUndoable, clock.continuous() <= until else { return answer(.undoTooLate) }
        finish()
        return answer(ending ? .hostsFile : .ok)
    }

    /// Takes back the last added site, from the list and from the block.
    func undoAdd() -> Answer {
        guard let (site, wasSaved, until) = addUndoable, clock.continuous() <= until, !busy else { return answer(.undoTooLate) }
        guard let saved = try? list() else { return answer(.cannotSave) }
        let list = wasSaved ? saved : saved.filter { $0 != site }
        if var (record, sites) = running {
            sites.removeAll { $0 == site }; record.sites = sites.map(\.domain)
            guard !sites.isEmpty else { return answer(.undoTooLate) }
            if let problem = commit(record, sites, list: list) { return answer(problem) }
        } else if (try? store.write(.list, list.map(\.domain))) == nil { return answer(.cannotSave) }
        addUndoable = nil
        return answer(.ok)
    }

    // The emergency exit: a request, 10 minutes, then a typed sentence. Blocking goes on until the very end.

    func requestExit() -> Answer { setExit(running?.record.exitWait ?? clock.continuous() + exitTime) }
    func cancelExit() -> Answer { setExit(nil) }

    private func setExit(_ ready: Double?) -> Answer {
        guard let (old, sites) = running else { return answer(.notBlocking) }
        var record = old
        record.exitWait = ready
        // Saved at once. On a full disk it counts from memory and is saved when there is room: the way out must never depend on that.
        block = (record, sites)
        save()
        return answer(.ok)
    }

    func confirmExit(_ sentence: String) -> Answer {
        guard let record = running?.record else { return answer(.notBlocking) }
        guard let ready = record.exitWait, clock.continuous() >= ready else { return answer(.exitNotReady) }
        guard sentence.utf8.count < 200, sentence.trimmingCharacters(in: .whitespaces) == exitSentence else { return answer(.wrongSentence) }
        finish()
        return answer(ending ? .hostsFile : .ok)
    }

    func erase() -> Answer {
        if block != nil || busy { return answer(.blocking) }
        addUndoable = nil
        return (try? store.delete(.list)) == nil ? answer(.cannotSave) : answer(.ok)
    }

    func status() -> Answer { answer(.ok) }

    // MARK: Helpers

    /// Also true when there is one that cannot be read.
    private var hasRecord: Bool { do { return try store.read(.state) != nil } catch { return true } }
    /// Still clearing up the last block, or not yet sure whether there is one.
    private var busy: Bool { ending || unreadable != nil }
    private var running: (record: BlockRecord, sites: [Site])? { ending ? nil : block }
    private var room: Int { running.map { max(0, blockLength.upperBound - Int(($0.record.end - $0.record.start).rounded())) } ?? 0 }

    /// The saved list, or the default one if there is none. An entry that no longer passes the rules is left out.
    /// Throws when it cannot be read just now, so that the default never replaces the user's own list.
    private func list() throws -> [Site] {
        guard let data = try store.read(.list), let names = try? JSONDecoder().decode([String].self, from: data) else { return Site.defaults }
        return names.prefix(mostSites).compactMap { try? Site($0) }
    }

    /// Makes a new or changed block real, in this order: record, hosts file, current block, list. If a step fails, all of it goes back.
    private func commit(_ record: BlockRecord, _ sites: [Site], list: [Site]? = nil) -> Answer.Result? {
        let old = block
        var problem = Answer.Result.cannotSave
        do {
            try store.write(.state, record)
            problem = .hostsFile
            if try hosts.update(sites, createIfMissing: old != nil) { clearCache() }
            problem = .cannotSave
            try store.write(.current, CurrentBlock(sites: record.sites, end: record.end))
            if let list { try store.write(.list, list.map(\.domain)) }
            block = (record, sites); hostsMark = nil
            return nil
        } catch {
            if old != nil { save(); writeCurrent(); repairHosts() }
            // A link or a folder was never changed, so there is only the record to take back.
            else if error as? HostsError != .notOrdinaryFile || (try? store.delete(.state)) == nil { finish() }
            return problem
        }
    }

    private func answer(_ result: Answer.Result) -> Answer {
        let now = clock.continuous()
        lastRequest = now
        var answer = Answer(result)
        answer.state = busy ? .ending : block == nil ? .idle : .blocking
        answer.sites = block?.record.sites ?? []; answer.end = block?.record.end; answer.room = room
        answer.health = notClean ? .hostsNotClean : notBlocking ? .hostsNotBlocking : notSaved || unreadable != nil ? .cannotSave : .ok
        // Rounded up, so nothing is offered after its time or shown as ready before it.
        func left(_ until: Double?) -> Int? { until.map { Int(max(0, min($0 - now, 100_000)).rounded(.up)) } }
        if let until = startUndoable, now <= until, running != nil { answer.undoStart = left(until) }
        if let (site, _, until) = addUndoable, now <= until, !busy { answer.undoSite = site.domain; answer.undoSiteLeft = left(until) }
        answer.exitLeft = left(running?.record.exitWait)
        return answer
    }
}
