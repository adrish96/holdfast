import CryptoKit
import Foundation
import Testing
@testable import HoldfastCore

/// A scratch hosts file. Nothing here ever opens the real one.
struct HostsCopy {
    let folder: URL, path: String
    init(_ bytes: Data) throws {
        folder = try scratchFolder(); path = folder.appending(path: "hosts").path
        try bytes.write(to: URL(filePath: path))
    }
    var bytes: Data { get throws { try Data(contentsOf: URL(filePath: path)) } }
    var names: [String] { get throws { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() } }
}

private let sites = Site.defaults
private func text(_ s: String) -> Data { Data(s.utf8) }

@Suite struct HostsTextRules {
    @Test func R104_cleanFilesRoundTrip() throws {
        for (name, bytes) in Fixtures.clean {
            let copy = try HostsCopy(bytes), editor = HostsEditor(path: copy.path)
            #expect(try editor.update(sites)); #expect(try copy.bytes != bytes)
            #expect(try editor.update([])); #expect(try copy.bytes == bytes, "\(name)")
        }
    }

    @Test func R104_bytesBelowUnchanged() {
        for (name, bytes) in Fixtures.clean {
            let section = HostsText.section(sites)
            #expect(HostsText.apply(sites, to: bytes) == section + bytes, "\(name)")
        }
    }

    @Test func R104_randomFilesRoundTrip() {
        var random = SeededRandom(seed: 104)
        for _ in 0..<500 {
            let bytes = Data((0..<Int.random(in: 0...3000, using: &random)).map { _ in
                Int.random(in: 0..<20, using: &random) == 0 ? 10 : UInt8.random(in: 0...255, using: &random)
            })
            #expect(HostsText.apply([], to: HostsText.apply(sites, to: bytes)) == bytes)
        }
    }

    @Test func R104_damagedFilesClean() {
        for (name, bytes, cleaned) in Fixtures.damaged { #expect(HostsText.clean(bytes) == cleaned, "\(name)") }
    }

    @Test func R104_sectionContent() {
        let lines = String(decoding: HostsText.section(sites), as: UTF8.self).split(separator: "\n")
        #expect(lines.first == "# BEGIN HOLDFAST"); #expect(lines.last == "# END HOLDFAST"); #expect(lines.count == 40)
        let body = lines.dropFirst().dropLast()
        #expect(body.count { $0.hasPrefix("0.0.0.0 ") } == 19); #expect(body.count { $0.hasPrefix(":: ") } == 19)
        #expect(body.allSatisfy { $0.hasSuffix(" # holdfast") }); #expect(body.first == "0.0.0.0 x.com # holdfast")
    }

    @Test func R104_addingTwiceChangesNothing() throws {
        let copy = try HostsCopy(text(Fixtures.macOS)), editor = HostsEditor(path: copy.path)
        #expect(try editor.update(sites)); let first = try copy.bytes
        #expect(try !editor.update(sites)); #expect(try copy.bytes == first)
        #expect(try editor.update(sites + [Site("example.com")]))
        let lines = try String(decoding: copy.bytes, as: UTF8.self).split(separator: "\n")
        #expect(lines.count { $0 == "# BEGIN HOLDFAST" } == 1); #expect(lines.count { $0.hasPrefix("0.0.0.0 ") } == 21)
    }

    @Test func R106_noticesAnyChange() {
        let good = String(decoding: HostsText.apply(sites, to: text(Fixtures.u1)), as: UTF8.self)
        #expect(HostsText.apply(sites, to: text(good)) == text(good))
        let changes = [
            Fixtures.u1, good.replacingOccurrences(of: "0.0.0.0 x.com # holdfast\n", with: ""),
            good.replacingOccurrences(of: "0.0.0.0 x.com #", with: "1.1.1.1 x.com #"),
            good.replacingOccurrences(of: "0.0.0.0 x.com #", with: "# 0.0.0.0 x.com #"),
            good.replacingOccurrences(of: Fixtures.begin, with: ""), good.replacingOccurrences(of: Fixtures.end, with: ""),
            good.replacingOccurrences(of: Fixtures.end, with: "1.1.1.1 x.com\n" + Fixtures.end),
            Fixtures.u1 + good.replacingOccurrences(of: Fixtures.u1, with: ""),
        ]
        for changed in changes { #expect(HostsText.apply(sites, to: text(changed)) != text(changed)) }
    }

    @Test func R106_repairsDamage() {
        for (name, bytes, cleaned) in Fixtures.damaged {
            #expect(HostsText.apply(sites, to: bytes) == HostsText.section(sites) + cleaned, "\(name)")
        }
    }
}

@Suite struct HostsEditing {
    @Test(arguments: [0o644, 0o600, 0o444])
    func R104_keepsOwnerAndMode(_ mode: Int) throws {
        let copy = try HostsCopy(text(Fixtures.macOS)), editor = HostsEditor(path: copy.path)
        try FileManager.default.setAttributes([.posixPermissions: mode, .groupOwnerAccountID: 12], ofItemAtPath: copy.path)
        for list in [sites, []] {
            try editor.update(list)
            let now = try FileManager.default.attributesOfItem(atPath: copy.path)
            #expect(now[.posixPermissions] as? Int == mode); #expect(now[.groupOwnerAccountID] as? Int == 12)
            #expect(now[.ownerAccountID] as? Int == Int(getuid()))
        }
    }

    @Test func R104_keepsAttributes() throws {
        let copy = try HostsCopy(text(Fixtures.macOS)), editor = HostsEditor(path: copy.path)
        try run("/usr/bin/xattr", ["-w", "test.holdfast", "kept", copy.path])
        try run("/bin/chmod", ["+a", "everyone allow read", copy.path])
        for list in [sites, []] {
            try editor.update(list)
            #expect(try run("/usr/bin/xattr", ["-p", "test.holdfast", copy.path]).out == "kept\n")
            #expect(try run("/bin/ls", ["-le", copy.path]).out.contains("everyone allow read"))
        }
    }

    @Test func R104_refusesLinks() throws {
        let copy = try HostsCopy(text(Fixtures.macOS)), link = copy.folder.appending(path: "link").path
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: copy.path)
        #expect(throws: HostsError.notOrdinaryFile) { try HostsEditor(path: link).update(sites, createIfMissing: true) }
        #expect(try copy.bytes == text(Fixtures.macOS)); #expect(try copy.names == ["hosts", "link"])
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link) == copy.path)
    }

    @Test(.timeLimit(.minutes(1))) func R104_refusesNonFiles() throws {
        let folder = try scratchFolder(), clock = ContinuousClock()
        try FileManager.default.createDirectory(at: folder.appending(path: "folder"), withIntermediateDirectories: false)
        #expect(mkfifo(folder.appending(path: "pipe").path, 0o600) == 0)
        let took = clock.measure {
            for name in ["folder", "pipe"] {
                #expect(throws: HostsError.notOrdinaryFile) { try HostsEditor(path: folder.appending(path: name).path).update(sites) }
            }
            #expect(throws: HostsError.missing) { try HostsEditor(path: folder.appending(path: "none").path).update(sites) }
            #expect(throws: HostsError.missing) { try HostsEditor(path: folder.appending(path: "none").path).update([], createIfMissing: true) }
        }
        #expect(took < .seconds(1))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == ["folder", "pipe"])
    }

    @Test func R106_recreatesAMissingFile() throws {
        let copy = try HostsCopy(Data()); try FileManager.default.removeItem(atPath: copy.path)
        #expect(try HostsEditor(path: copy.path).update(sites, createIfMissing: true))
        #expect(try copy.bytes == HostsText.section(sites)); #expect(try copy.names == ["hosts"])
        #expect(try FileManager.default.attributesOfItem(atPath: copy.path)[.posixPermissions] as? Int == 0o644)
    }

    #if DEBUG
    @Test(arguments: HostsEditor.Step.allCases)
    func R104_failureLeavesFileAlone(_ step: HostsEditor.Step) throws {
        struct Forced: Error {}
        let copy = try HostsCopy(text(Fixtures.macOS)); var editor = HostsEditor(path: copy.path)
        editor.hook = { if $0 == step { throw Forced() } }
        #expect(throws: HostsError.self) { try editor.update(sites) }
        #expect(try copy.bytes == text(Fixtures.macOS)); #expect(try copy.names == ["hosts"])
    }

    @Test func R104_keepsAnEditMadeMeanwhile() throws {
        let copy = try HostsCopy(text(Fixtures.u1)); var editor = HostsEditor(path: copy.path)
        nonisolated(unsafe) var edits = 0
        let path = copy.path
        editor.hook = { step in
            guard step == .swap, edits == 0 else { return }
            edits += 1
            let file = try FileHandle(forWritingTo: URL(filePath: path)); try file.seekToEnd()
            try file.write(contentsOf: text(Fixtures.u2)); try file.close()
        }
        #expect(try editor.update(sites))
        #expect(try copy.bytes == HostsText.section(sites) + text(Fixtures.u1 + Fixtures.u2)); #expect(try copy.names == ["hosts"])
    }

    @Test func R104_givesUpWhenItKeepsChanging() throws {
        let copy = try HostsCopy(text(Fixtures.u1)); var editor = HostsEditor(path: copy.path)
        let path = copy.path; nonisolated(unsafe) var edits = 0
        editor.hook = { step in if step == .swap { edits += 1; try text("# edit \(edits)\n").write(to: URL(filePath: path)) } }
        #expect(throws: HostsError.keepsChanging) { try editor.update(sites) }
        #expect(edits == 5); #expect(try copy.bytes == text("# edit 5\n")); #expect(try copy.names == ["hosts"])
    }

    @Test(arguments: ["link", "pipe"])
    func R104_linkSwappedInMidway(_ kind: String) throws {
        let copy = try HostsCopy(text(Fixtures.u1)), target = copy.folder.appending(path: "target")
        try text("target\n").write(to: target)
        var editor = HostsEditor(path: copy.path); let path = copy.path
        editor.hook = { step in
            guard step == .swap else { return }
            try FileManager.default.removeItem(atPath: path)
            if kind == "link" { try FileManager.default.createSymbolicLink(atPath: path, withDestinationPath: target.path) }
            else { #expect(mkfifo(path, 0o600) == 0) }
        }
        #expect(throws: HostsError.notOrdinaryFile) { try editor.update(sites) }
        let type = try FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType
        #expect(type == (kind == "link" ? .typeSymbolicLink : .typeUnknown) || kind == "pipe" && type != .typeRegular)
        #expect(try Data(contentsOf: target) == text("target\n")); #expect(try copy.names == ["hosts", "target"])
    }
    #endif

    @Test func R104_plantedTemporaryFile() throws {
        for plantLink in [true, false] {
            let copy = try HostsCopy(text(Fixtures.u1)), other = copy.folder.appending(path: "other")
            try text("other\n").write(to: other)
            let temporary = copy.path + ".holdfast-tmp"
            if plantLink { try FileManager.default.createSymbolicLink(atPath: temporary, withDestinationPath: other.path) }
            else { try text("left behind").write(to: URL(filePath: temporary)) }
            #expect(try HostsEditor(path: copy.path).update(sites))
            #expect(try Data(contentsOf: other) == text("other\n")); #expect(try copy.names == ["hosts", "other"])
            #expect(try copy.bytes == HostsText.section(sites) + text(Fixtures.u1))
        }
    }

    @Test func R104_realFailuresLeaveFileAlone() throws {
        // A folder where the temporary copy should go, a locked file, and a folder that cannot be written to.
        let blocked = try HostsCopy(text(Fixtures.macOS))
        try FileManager.default.createDirectory(atPath: blocked.path + ".holdfast-tmp/full", withIntermediateDirectories: true)
        #expect(throws: HostsError.self) { try HostsEditor(path: blocked.path).update(sites) }
        #expect(try blocked.bytes == text(Fixtures.macOS))

        let locked = try HostsCopy(text(Fixtures.macOS))
        #expect(chflags(locked.path, UInt32(UF_IMMUTABLE)) == 0); defer { chflags(locked.path, 0) }
        #expect(throws: HostsError.cannotWrite(EPERM)) { try HostsEditor(path: locked.path).update(sites) }
        #expect(try locked.bytes == text(Fixtures.macOS)); #expect(try locked.names == ["hosts"])

        let readOnly = try HostsCopy(text(Fixtures.macOS))
        #expect(chmod(readOnly.folder.path, 0o500) == 0); defer { chmod(readOnly.folder.path, 0o700) }
        #expect(throws: HostsError.cannotWrite(EACCES)) { try HostsEditor(path: readOnly.path).update(sites) }
        #expect(try readOnly.bytes == text(Fixtures.macOS)); #expect(try readOnly.names == ["hosts"])
    }

    /// Review 1, L3: an empty folder in the way is simply removed.
    @Test func R104_emptyFolderInTheWay() throws {
        let copy = try HostsCopy(text(Fixtures.macOS))
        try FileManager.default.createDirectory(atPath: copy.path + ".holdfast-tmp", withIntermediateDirectories: false)
        #expect(try HostsEditor(path: copy.path).update(sites)); #expect(try copy.names == ["hosts"])
    }

    /// The editor in its own process, under a file size limit too small for the new version.
    @Test func R104_fullDiskLeavesFileAlone() throws {
        let copy = try HostsCopy(Fixtures.clean.last!.bytes), loop = Project.programs.appending(path: "EditLoop").path
        let result = try run("/bin/sh", ["-c", "trap '' XFSZ; ulimit -f 100; exec \"$0\" \"$1\"", loop, copy.path])
        #expect(result.status != 0); #expect(try copy.bytes == Fixtures.clean.last!.bytes); #expect(try copy.names == ["hosts"])
    }

    @Test(.timeLimit(.minutes(1))) func R104_killedMidway() throws {
        let old = text(Fixtures.macOS), new = HostsText.section(sites) + old
        let copy = try HostsCopy(old), temporary = copy.path + ".holdfast-tmp"
        var random = SeededRandom(seed: 50), insideAnEdit = 0
        for _ in 0..<50 {
            let process = Process(); process.executableURL = Project.programs.appending(path: "EditLoop"); process.arguments = [copy.path]
            let ended = DispatchSemaphore(value: 0); process.terminationHandler = { _ in ended.signal() }
            try process.run()
            usleep(UInt32.random(in: 40_000...120_000, using: &random))
            Darwin.kill(process.processIdentifier, SIGKILL); ended.wait()
            if FileManager.default.fileExists(atPath: temporary) { insideAnEdit += 1 }
            let found = try copy.bytes
            #expect(found == old || found == new)
            try HostsEditor(path: copy.path).update([])
            #expect(try copy.bytes == old); #expect(try copy.names == ["hosts"])
        }
        print("R104_killedMidway: \(insideAnEdit) of 50 kills landed inside an edit")
        #expect(insideAnEdit >= 10)
    }
}
