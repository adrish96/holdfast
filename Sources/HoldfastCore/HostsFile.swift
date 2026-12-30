import Darwin
import Foundation

/// What Holdfast writes in the hosts file, and how it takes it out again. Works on bytes, so everything else survives
/// exactly. The same cleaning rules are in `scripts/rescue.sh`, and tests compare the two.
public enum HostsText {
    static let begin = "# BEGIN HOLDFAST", end = "# END HOLDFAST", tag = "# holdfast"

    static func section(_ sites: [Site]) -> Data {
        let lines = sites.flatMap(\.hosts).map { "0.0.0.0 \($0) \(tag)\n:: \($0) \(tag)\n" }
        return Data("\(begin)\n\(lines.joined())\(end)\n".utf8)
    }

    /// The file as it should be: Holdfast's section on top, then everything that is not Holdfast's.
    public static func apply(_ sites: [Site], to data: Data) -> Data { sites.isEmpty ? clean(data) : section(sites) + clean(data) }

    /// The file without Holdfast's lines. Everything else stays byte for byte.
    public static func clean(_ data: Data) -> Data {
        var kept = Data(), from = data.startIndex
        for line in ours(data) { kept += data[from..<line.lowerBound]; from = line.upperBound }
        return kept + data[from...]
    }

    /// Where Holdfast's lines are: everything between the markers, stray markers, and lines that end in the tag.
    static func ours(_ data: Data) -> [Range<Int>] {
        let newline = UInt8(ascii: "\n"), blanks: Set<UInt8> = [9, 13, 32]
        var found: [Range<Int>] = [], pending: [(line: Range<Int>, isTagged: Bool)] = [], inside = false
        var start = data.startIndex
        while start < data.endIndex {
            let stop = data[start...].firstIndex(of: newline).map { $0 + 1 } ?? data.endIndex, line = start..<stop
            var text = data[line]
            if text.last == newline { text.removeLast() }
            while let last = text.last, blanks.contains(last) { text.removeLast() }
            let isTagged = text.suffix(tag.utf8.count).elementsEqual(tag.utf8)
            if text.elementsEqual(begin.utf8) { found += pending.filter(\.isTagged).map(\.line) + [line]; pending = []; inside = true }
            else if text.elementsEqual(end.utf8) { found += pending.map(\.line) + [line]; pending = []; inside = false }
            else if inside { pending.append((line, isTagged)) }
            else if isTagged { found.append(line) }
            start = stop
        }
        return found + pending.filter(\.isTagged).map(\.line)
    }
}

public enum HostsError: Error, Equatable { case notOrdinaryFile, missing, cannotWrite(Int32), keepsChanging }

/// Changes the hosts file in one step, so it is always the complete old or the complete new version.
public struct HostsEditor {
    public enum Step: CaseIterable, Sendable { case create, write, permissions, check, swap, compare }
    let path: String, temporary: String
    #if DEBUG
    var hook: (Step) throws -> Void = { _ in }
    #endif

    public init(path: String) { self.path = path; temporary = path + ".holdfast-tmp" }

    /// Puts the section in, or takes it out when `sites` is empty. Returns whether the file changed.
    @discardableResult
    public func update(_ sites: [Site], createIfMissing: Bool = false) throws(HostsError) -> Bool {
        var holdsTheirFile = false
        defer { if !holdsTheirFile { unlink(temporary) } }
        for _ in 0..<5 {
            guard let old = try open(path) else {
                guard createIfMissing, !sites.isEmpty else { throw .missing }
                try write(HostsText.section(sites), like: nil)
                if renamex_np(temporary, path, UInt32(RENAME_EXCL | RENAME_NOFOLLOW_ANY)) == 0 { return true }
                continue
            }
            defer { close(old.file) }
            let wanted = HostsText.apply(sites, to: old.bytes)
            if wanted == old.bytes { return false }
            do { try write(wanted, like: old.file) } catch {
                // On a full disk there is no room for a copy, but sites must not stay blocked. The caller keeps trying.
                if error == .cannotWrite(ENOSPC), sites.isEmpty { try switchOff(old.bytes) }
                throw error
            }
            try step(.swap)
            try check(renamex_np(temporary, path, UInt32(RENAME_SWAP | RENAME_NOFOLLOW_ANY)))
            // The temporary name now holds what was really there. If someone changed it meanwhile, put it back and start again.
            holdsTheirFile = true
            var failure: HostsError?
            do {
                try step(.compare)
                let replaced = try open(temporary)
                if let replaced { close(replaced.file) }
                if replaced?.bytes == old.bytes { holdsTheirFile = false; return true }
            } catch { failure = error }
            try check(renamex_np(temporary, path, UInt32(RENAME_SWAP | RENAME_NOFOLLOW_ANY)))
            holdsTheirFile = false
            if let failure { throw failure }
        }
        throw .keepsChanging
    }

    /// Opens an ordinary file without following links. Nil when nothing is there.
    private func open(_ path: String) throws(HostsError) -> (file: Int32, bytes: Data)? {
        let file = Darwin.open(path, O_RDONLY | O_NOFOLLOW_ANY | O_NONBLOCK | O_CLOEXEC)
        if file < 0 { if errno == ENOENT { return nil }; throw errno == ELOOP ? .notOrdinaryFile : .cannotWrite(errno) }
        var info = stat()
        guard fstat(file, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size <= 50_000_000 else { close(file); throw .notOrdinaryFile }
        guard let bytes = readAll(file) else { close(file); throw .cannotWrite(EIO) }
        return (file, bytes)
    }

    private func readAll(_ file: Int32) -> Data? {
        var bytes = Data(), buffer = [UInt8](repeating: 0, count: 65_536)
        guard lseek(file, 0, SEEK_SET) == 0 else { return nil }
        while true {
            let count = read(file, &buffer, buffer.count)
            if count == 0 { return bytes }
            if count < 0 { if errno == EINTR { continue }; return nil }
            bytes.append(contentsOf: buffer[..<count])
            if bytes.count > 100_000_000 { return nil }
        }
    }

    /// Turns each of Holdfast's lines into a comment by changing its first byte. The file keeps its size, and no other line is
    /// written. The tags stay, so the lines can be taken out once there is room.
    private func switchOff(_ bytes: Data) throws(HostsError) {
        let file = Darwin.open(path, O_RDWR | O_NOFOLLOW_ANY | O_CLOEXEC)
        try check(file)
        defer { close(file) }
        guard readAll(file) == bytes else { throw .cannotWrite(EIO) }
        for line in HostsText.ours(bytes) where ![10, 13, 35].contains(bytes[line.lowerBound]) {  // Not an empty line, or already off.
            try check(Int32(pwrite(file, "#", 1, off_t(line.lowerBound))))
        }
        try check(fsync(file))
    }

    private func send(_ bytes: Data, to file: Int32) throws(HostsError) {
        var sent = 0
        while sent < bytes.count {
            let count = bytes.withUnsafeBytes { Darwin.write(file, $0.baseAddress! + sent, bytes.count - sent) }
            if count < 0 && errno == EINTR { continue }
            try check(Int32(clamping: count))
            sent += count
        }
    }

    /// Writes the temporary copy with the same owner, permissions and attributes, then reads it back.
    private func write(_ bytes: Data, like original: Int32?) throws(HostsError) {
        try step(.create)
        unlink(temporary); rmdir(temporary)
        let file = Darwin.open(temporary, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW_ANY | O_CLOEXEC, 0o600)
        try check(file)
        defer { close(file) }
        try step(.write)
        try send(bytes, to: file)
        try step(.permissions)
        if let original {
            var info = stat()
            try check(fstat(original, &info))
            try check(fchown(file, info.st_uid, info.st_gid))
            try check(fchmod(file, info.st_mode & 0o7777))
            try check(fcopyfile(original, file, nil, copyfile_flags_t(COPYFILE_ACL | COPYFILE_XATTR)))
        } else { try check(fchmod(file, 0o644)) }
        try check(fsync(file))
        try step(.check)
        if readAll(file) != bytes { throw .cannotWrite(EIO) }
    }

    private func check(_ result: Int32) throws(HostsError) { if result < 0 { throw .cannotWrite(errno) } }

    private func step(_ step: Step) throws(HostsError) {
        #if DEBUG
        do { try hook(step) } catch { throw .cannotWrite(EIO) }
        #endif
    }
}
