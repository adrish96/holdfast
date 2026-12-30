import Foundation
import Testing
@testable import HoldfastCore
@testable import holdfastd

/// A pretend Mac: a scratch folder, a scratch hosts file and clocks the test controls.
final class FakeMac {
    let folder: URL
    var wall = 1_800_000_000.4, continuous = 5_000.0, boot = "boot-1"
    /// Stops the service from saving during a comparison, by standing still.
    var service: Service!
    var cacheClears = 0
    var onStep: (() -> Void)?

    static let own = Fixtures.macOS + Fixtures.u2

    init(folder: URL? = nil, start: Bool = true) throws {
        if let folder { self.folder = folder } else {
            self.folder = try scratchFolder()
            try FileManager.default.createDirectory(at: self.folder.appending(path: "data"), withIntermediateDirectories: true)
            try Self.own.write(to: self.folder.appending(path: "hosts"), atomically: false, encoding: .utf8)
        }
        if start { launch() }
    }

    var hostsPath: String { folder.appending(path: "hosts").path }
    func path(_ name: String) -> String { folder.appending(path: "data/\(name)").path }
    func bytes(_ name: String) -> Data? { FileManager.default.contents(atPath: name == "hosts" ? hostsPath : path(name)) }
    func write(_ name: String, _ text: String) throws { try Data(text.utf8).write(to: URL(filePath: name == "hosts" ? hostsPath : path(name))) }
    var hosts: String { bytes("hosts").map { String(decoding: $0, as: UTF8.self) } ?? "(missing)" }
    var record: BlockRecord? { bytes("state.json").flatMap { try? JSONDecoder().decode(BlockRecord.self, from: $0) } }
    var current: CurrentBlock? { bytes("current.json").flatMap { try? JSONDecoder().decode(CurrentBlock.self, from: $0) } }
    var list: [String]? { bytes("list.json").flatMap { try? JSONDecoder().decode([String].self, from: $0) } }

    /// Starts the service, as launchd would. Whatever the old one kept in memory is gone.
    func launch() {
        var store = Store(folder: folder.appending(path: "data").path, reader: getuid())
        store.step = { [unowned self] in onStep?() }
        var editor = HostsEditor(path: hostsPath)
        editor.hook = { [unowned self] _ in onStep?() }
        let clock = Clock(wall: { [unowned self] in wall }, continuous: { [unowned self] in continuous }, boot: { [unowned self] in boot })
        service = Service(clock: clock, store: store, hosts: editor, hostsPath: hostsPath, clearCache: { [unowned self] in cacheClears += 1 })
        service.resume()
    }

    /// Lets time pass, with the service's once-a-second look.
    func pass(_ seconds: Int) { for _ in 0..<seconds { wall += 1; continuous += 1; service.tick() } }
    func sleep(_ seconds: Double) { wall += seconds; continuous += seconds; service.tick() }
    /// Restarts the Mac after being off for a while.
    func restart(off: Double, clockMoved: Double = 0) { boot += "x"; continuous = 20; wall += off + clockMoved; launch() }

    var everything: [Data?] { ["hosts", "list.json", "state.json", "current.json"].map(bytes) }
    var isClean: Bool { hosts == Self.own && bytes("state.json") == nil && bytes("current.json") == nil }
    func blocks(_ sites: [Site]) -> Bool { bytes("hosts") == HostsText.section(sites) + Data(Self.own.utf8) }
    var remaining: Double { record!.end - wall }
}

private let sites = Site.defaults

@Suite struct ServiceStart {
    @Test func R101_startBlocks() throws {
        for _ in 0..<5 {
            let mac = try FakeMac(), answer = mac.service.start(seconds: 120)
            #expect(answer.result == .ok); #expect(answer.state == .blocking); #expect(answer.sites == ["x.com", "reddit.com", "linkedin.com"])
            let end = try #require(answer.end)
            #expect(end == end.rounded()); #expect((120...121).contains(end - mac.wall))
            #expect(mac.blocks(sites)); #expect(mac.current == CurrentBlock(sites: answer.sites, end: end)); #expect(mac.cacheClears == 1)
        }
    }

    @Test(arguments: ["state.json.tmp", "hosts", "current.json.tmp", "hosts is a link", "hosts is missing"])
    func R101_failedStartLeavesNothing(_ broken: String) throws {
        let mac = try FakeMac(), manager = FileManager.default
        switch broken {
        case "hosts": #expect(chflags(mac.hostsPath, UInt32(UF_IMMUTABLE)) == 0)
        case "hosts is a link":
            try manager.moveItem(atPath: mac.hostsPath, toPath: mac.hostsPath + "2")
            try manager.createSymbolicLink(atPath: mac.hostsPath, withDestinationPath: mac.hostsPath + "2")
        case "hosts is missing": try manager.removeItem(atPath: mac.hostsPath)
        default: try manager.createDirectory(atPath: mac.path(broken), withIntermediateDirectories: false)
        }
        defer { chflags(mac.hostsPath, 0) }
        let before = mac.everything, answer = mac.service.start(seconds: 120)
        #expect(answer.result == (broken.hasPrefix("hosts") ? .hostsFile : .cannotSave)); #expect(answer.state == .idle); #expect(answer.health == .ok)
        #expect(mac.everything == before)
        mac.pass(25); #expect(mac.service.canStop)
    }

    @Test func R101_emptyListRefused() throws {
        let mac = try FakeMac(); try mac.write("list.json", "[]")
        let before = mac.everything
        #expect(mac.service.start(seconds: 120).result == .emptyList); #expect(mac.everything == before)
    }

    @Test(arguments: [(0, false), (30, false), (59, false), (60, true), (43_200, true), (43_201, false), (46_800, false), (-60, false), (Int.max, false), (Int.min, false)])
    func R107_lengthLimits(_ seconds: Int, _ accepted: Bool) throws {
        let mac = try FakeMac(), before = mac.everything, answer = mac.service.start(seconds: seconds)
        #expect(answer.result == (accepted ? .ok : .badLength)); #expect((mac.everything == before) == !accepted)
    }

    @Test func R104_removedListEntry() throws {
        let mac = try FakeMac(); try mac.write("list.json", #"["reddit.com","apple.com","x y","example.com"]"#)
        #expect(mac.service.start(seconds: 60).sites == ["reddit.com", "example.com"])
    }

    /// Review 2, L5: a list that cannot be read just now is never replaced by the default one.
    @Test func R101_unreadableListIsKept() throws {
        let mac = try FakeMac(); try mac.write("list.json", #"["example.com"]"#); chmod(mac.path("list.json"), 0)
        for answer in [mac.service.start(seconds: 60), mac.service.add("a.com"), mac.service.remove("example.com")] { #expect(answer.result == .cannotSave) }
        chmod(mac.path("list.json"), 0o600); #expect(mac.list == ["example.com"]); #expect(mac.hosts == FakeMac.own); #expect(mac.service.start(seconds: 60).sites == ["example.com"])
    }

    @Test(arguments: ["", "{", "[1,2]", "{\"a\":1}"]) func R101_damagedListIsTheDefault(_ text: String) throws {
        let mac = try FakeMac(); try mac.write("list.json", text)
        #expect(mac.service.start(seconds: 60).sites == ["x.com", "reddit.com", "linkedin.com"])
    }
}

@Suite struct ServiceEnd {
    @Test(arguments: [60, 300, 7200]) func R104_endsOnTime(_ length: Int) throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: length).result == .ok)
        let start = mac.continuous
        while mac.record != nil, mac.continuous < start + Double(length) + 10 { #expect(mac.blocks(sites)); mac.pass(1) }
        #expect((Double(length)...Double(length + 2)).contains(mac.continuous - start)); #expect(mac.isClean); #expect(mac.cacheClears == 2)
        #expect(mac.service.status().state == .idle)
    }

    @Test func R104_cleanFailureRetries() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 60).result == .ok); mac.pass(50)
        #expect(chflags(mac.hostsPath, UInt32(UF_IMMUTABLE)) == 0); defer { chflags(mac.hostsPath, 0) }
        mac.pass(70)
        let answer = mac.service.status()
        #expect(answer.health == .hostsNotClean); #expect(answer.state == .ending); #expect(mac.record != nil); #expect(mac.current != nil)
        #expect(mac.service.start(seconds: 60).result == .hostsFile); #expect(mac.service.erase().result == .blocking)
        mac.pass(30); #expect(!mac.service.canStop)
        #expect(chflags(mac.hostsPath, 0) == 0); mac.pass(1)
        #expect(mac.isClean); #expect(mac.service.status().health == .ok)
    }

    static let untrusted: [String] = {
        func record(sites: String = #"["x.com"]"#, start: String = "1800000000", end: String = "1800000300", wall: String = "1800000000",
                    continuous: String = "4999", boot: String = "boot-1") -> String {
            #"{"sites":\#(sites),"start":\#(start),"end":\#(end),"checkpoint":{"wall":\#(wall),"continuous":\#(continuous),"boot":"\#(boot)"}}"#
        }
        return ["", String(record().prefix(60)), String((0..<300).map { Character(UnicodeScalar(UInt8($0 * 37 % 256))) }), "{}", "[]", "null",
                #"{"sites":["x.com"],"start":1800000000,"end":1800000300}"#,
                record(end: "1800046800"), record(end: "1799999000"), record(end: "1800000030"), record(sites: #"["a.com\n0.0.0.0 b.com"]"#),
                record(sites: #"["apple.com"]"#), record(sites: "[]"), record(wall: "1800009999"), record(wall: "1799990000"), record(continuous: "5001"),
                record(start: "1e308", end: "1e308"), record(start: "-1e308", end: "1e308"), record(end: "1e999"),
                record(sites: "[" + (0..<100_000).map { "\"a\($0).com\"" }.joined(separator: ",") + "]"),
                record(sites: "[" + (0..<201).map { "\"a\($0).com\"" }.joined(separator: ",") + "]")]
    }()
    @Test func R104_untrustedRecordEnds() throws {
        for text in Self.untrusted {
            let mac = try FakeMac(start: false)
            try mac.write("state.json", text); try mac.write("current.json", "{}")
            try mac.write("hosts", String(decoding: HostsText.section(sites), as: UTF8.self) + FakeMac.own)
            mac.launch(); mac.pass(1)
            #expect(mac.isClean, "\(text.prefix(120))"); #expect(mac.service.status().state == .idle)
        }
        // The same shape with nothing wrong is accepted, so the refusals above are for the right reason.
        let mac = try FakeMac(start: false)
        try mac.write("state.json", #"{"sites":["x.com"],"start":1800000000,"end":1800000300,"checkpoint":{"wall":1800000000,"continuous":4999,"boot":"boot-1"}}"#)
        mac.launch(); #expect(mac.service.status().state == .blocking)
    }

    @Test func R104_missingRecordCleans() throws {
        let mac = try FakeMac(start: false)
        try mac.write("hosts", String(decoding: HostsText.section(sites), as: UTF8.self) + FakeMac.own); try mac.write("current.json", "{}")
        mac.launch(); #expect(mac.isClean)
    }

    @Test func R104_failingDiskKeepsTheBlock() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 120).result == .ok); let end = mac.record!.end
        try FileManager.default.createDirectory(atPath: mac.path("state.json.tmp"), withIntermediateDirectories: false)
        mac.pass(45); #expect(mac.service.status().health == .cannotSave); #expect(mac.service.status().end == end)
        try FileManager.default.removeItem(atPath: mac.path("state.json.tmp"))
        mac.pass(2); #expect(mac.service.status().health == .ok); mac.pass(80); #expect(mac.isClean)
    }
}

/// A small disk image that is filled to the last byte, as review 2 showed: many files, then a sync.
final class SmallDisk {
    let path: URL
    private var fillers: [URL] = []
    init() throws {
        let folder = try scratchFolder(), image = folder.appending(path: "small.dmg").path; path = folder.appending(path: "disk")
        #expect(try run("/usr/bin/hdiutil", ["create", "-size", "12m", "-fs", "APFS", "-volname", "HoldfastTest", image]).status == 0)
        #expect(try run("/usr/bin/hdiutil", ["attach", image, "-nobrowse", "-mountpoint", path.path]).status == 0)
    }
    deinit { _ = try? run("/usr/bin/hdiutil", ["detach", path.path, "-force"]) }
    func fill() {
        for size in [1_000_000, 100_000, 4096, 512, 1] {
            for _ in 0..<40 {
                let file = path.appending(path: "filler\(fillers.count)")
                guard FileManager.default.createFile(atPath: file.path, contents: nil) else { break }
                fillers.append(file)
                let handle = try! FileHandle(forWritingTo: file)
                let worked = (try? handle.write(contentsOf: Data(count: size))) != nil && (try? handle.synchronize()) != nil
                try? handle.close()
                if !worked { break }
            }
        }
        sync()
    }
    func free() { for file in fillers { try? FileManager.default.removeItem(at: file) }; fillers = []; sync() }
}

/// What may be left on a full disk: the same size, Holdfast's lines as comments, and every other byte as it was.
private func isSwitchedOff(_ bytes: Data, was: Data, own: Data) -> Bool {
    let section = was.prefix(was.count - own.count), now = bytes.prefix(section.count)
    let lines = String(decoding: now, as: UTF8.self).split(separator: "\n")
    return bytes.count == was.count && Data(bytes.suffix(own.count)) == own && lines.allSatisfy { $0.hasPrefix("#") } && HostsText.clean(bytes) == own
}

@Suite(.serialized) struct ServiceOnAFullDisk {
    @Test func R104_diskFull() throws {
        let disk = try SmallDisk(), root = disk.path.appending(path: "mac"), own = Data(FakeMac.own.utf8)
        try FileManager.default.createDirectory(at: root.appending(path: "data"), withIntermediateDirectories: true)
        try own.write(to: root.appending(path: "hosts"))
        let mac = try FakeMac(folder: root); let end = try #require(mac.service.start(seconds: 120).end)
        let was = try #require(mac.bytes("hosts"))
        disk.fill()
        mac.pass(40); #expect(mac.service.status().health == .cannotSave); #expect(mac.service.status().end == end); #expect(mac.blocks(sites))
        #expect(mac.service.add("example.com").result == .cannotSave); #expect(mac.blocks(sites))
        // The end: sites open on time, the user's lines are untouched, and the service stays until it can finish.
        mac.pass(100); #expect(mac.service.status().state == .ending); #expect(mac.service.status().health == .hostsNotClean); #expect(!mac.service.canStop)
        #expect(isSwitchedOff(try #require(mac.bytes("hosts")), was: was, own: own)); #expect(mac.cacheClears == 2)
        mac.launch(); mac.pass(3); #expect(isSwitchedOff(try #require(mac.bytes("hosts")), was: was, own: own))
        disk.free(); mac.pass(2); #expect(mac.isClean); #expect(mac.service.status().state == .idle)
    }

    @Test func R108_rescueOnAFullDisk() throws {
        let disk = try SmallDisk()
        for (name, own) in [("standard", Data(FakeMac.own.utf8)), ("large", Fixtures.clean.last!.bytes), ("noNewline", Fixtures.clean[1].bytes), ("bytes", Fixtures.clean[6].bytes), ("empty", Data())] {
            let was = HostsText.apply(sites, to: own), copy = try RescueCopy(was), real = disk.path.appending(path: name)
            try was.write(to: real); disk.fill()
            let script = try String(contentsOfFile: copy.script, encoding: .utf8).replacingOccurrences(of: "HOSTS='\(copy.hosts.path)'", with: "HOSTS='\(real.path)'")
            try script.write(toFile: copy.script, atomically: true, encoding: .utf8)
            let result = try copy.rescue()
            if result.status == 0 { #expect(try Data(contentsOf: real) == own, "\(name)") } // There was room after all.
            else {
                #expect(result.err == "The block has ended and sites open again. Holdfast's lines are still in the hosts file, switched off, because there was no room to take them out. Free some disk space, then run this again.\n", "\(name)")
                #expect(isSwitchedOff(try Data(contentsOf: real), was: was, own: own), "\(name)"); print("R108_rescueOnAFullDisk: \(name) was switched off")
            }
            disk.free(); #expect(try copy.rescue().status == 0); #expect(try Data(contentsOf: real) == own, "\(name)")
        }
    }
}

@Suite struct ServiceSurvives {
    /// Stops the service at every single step of starting, extending, adding and ending, and starts a new one from what is on disk.
    @Test func R105_killedAnywhereResumes() throws {
        for action in ["start", "extend", "add", "end"] {
            let mac = try FakeMac()
            if action != "start" { #expect(mac.service.start(seconds: 120).result == .ok) }
            let firstEnd = mac.record?.end
            var copies: [URL] = []
            mac.onStep = {
                let copy = try! scratchFolder().appending(path: "copy")
                try! FileManager.default.copyItem(at: mac.folder, to: copy); copies.append(copy)
            }
            switch action {
            case "start": #expect(mac.service.start(seconds: 120).result == .ok)
            case "extend": #expect(mac.service.extend(seconds: 60).result == .ok)
            case "add": #expect(mac.service.add("example.com").result == .ok)
            default: mac.sleep(130)
            }
            mac.onStep = nil
            #expect(copies.count >= (action == "extend" ? 4 : 10), "\(action): \(copies.count) steps")
            for (index, copy) in copies.enumerated() {
                let after = try FakeMac(folder: copy, start: false)
                after.wall = mac.wall; after.continuous = mac.continuous; after.launch()
                let where_ = "\(action), step \(index)"
                if let record = after.record {
                    let names = try record.sites.map { try Site($0) }
                    #expect(after.blocks(names), "\(where_)"); #expect(after.current?.end == record.end, "\(where_)")
                    let ends = [firstEnd, mac.record?.end].compactMap { $0 }
                    #expect(ends.contains(record.end), "\(where_)")
                    after.pass(Int(record.end - after.wall) + 2)
                }
                #expect(after.isClean, "\(where_)"); #expect(try FileManager.default.contentsOfDirectory(atPath: copy.path).sorted() == ["data", "hosts"], "\(where_)")
                #expect(try !FileManager.default.contentsOfDirectory(atPath: copy.path + "/data").contains { $0.hasSuffix(".tmp") }, "\(where_)")
            }
        }
    }

    @Test func R105_sleepPastEnd() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 300).result == .ok); mac.pass(10); mac.sleep(600); #expect(mac.isClean)
    }

    @Test(arguments: [0, 7, 29, 31, 100]) func R105_restartKeepsEnd(_ ran: Int) throws {
        let mac = try FakeMac(); let end = try #require(mac.service.start(seconds: 900).end)
        mac.pass(ran); mac.restart(off: 90)
        #expect(mac.service.status().end == end); #expect(mac.blocks(sites)); #expect(mac.current?.end == end)
        mac.pass(Int(end - mac.wall) - 1); #expect(mac.blocks(sites)); mac.pass(3); #expect(mac.isClean)
    }

    @Test func R105_restartAfterEnd() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 300).result == .ok); mac.pass(10); mac.restart(off: 400); #expect(mac.isClean)
    }

    @Test func R105_recordDamagedWhileRunning() throws {
        let mac = try FakeMac(); let end = mac.service.start(seconds: 300).end; mac.pass(5)
        try mac.write("state.json", "\u{1}\u{2}garbage"); mac.pass(30)
        #expect(mac.record?.end == end); #expect(mac.service.status().end == end); #expect(mac.blocks(sites))
    }

    /// Review 1, M2: a record that cannot be read just now is not a missing one.
    @Test func R105_unreadableRecordWaits() throws {
        let mac = try FakeMac(); let end = try #require(mac.service.start(seconds: 600).end); mac.pass(10)
        chmod(mac.path("state.json"), 0); mac.launch(); mac.pass(20)
        #expect(mac.blocks(sites)); #expect(mac.bytes("current.json") != nil); #expect(!mac.service.canStop)
        #expect(mac.service.status().state == .ending); #expect(mac.service.status().health == .cannotSave)
        #expect(mac.service.start(seconds: 60).result == .hostsFile); #expect(mac.service.erase().result == .blocking); #expect(mac.service.remove("x.com").result == .blocking)
        chmod(mac.path("state.json"), 0o600); mac.pass(1)
        #expect(mac.service.status().end == end); #expect(mac.service.status().state == .blocking); #expect(mac.service.status().health == .ok)
    }
    /// But never longer than a minute, so nobody is locked out.
    @Test func R104_recordNeverReadable() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 600).result == .ok)
        chmod(mac.path("state.json"), 0); mac.launch(); mac.pass(62); #expect(mac.isClean); #expect(mac.service.status().state == .idle)
    }
    @Test func R104_unreadableHostsFileIsRetried() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 60).result == .ok); mac.pass(50); chmod(mac.hostsPath, 0); mac.pass(30)
        #expect(mac.service.status().health == .hostsNotClean); #expect(mac.record != nil)
        chmod(mac.hostsPath, 0o644); mac.pass(1); #expect(mac.isClean)
    }

    /// Review 1, L1: a file replaced right after the service changed it is noticed.
    @Test func R106_replacedAtTheWrongMoment() throws {
        for action in ["start", "add"] {
            let mac = try FakeMac(); if action == "add" { #expect(mac.service.start(seconds: 600).result == .ok); mac.pass(5) }
            var steps = 0
            mac.onStep = { steps += 1; if mac.hosts.contains(action == "add" ? "example.com" : "HOLDFAST") { try! Data(FakeMac.own.utf8).write(to: URL(filePath: mac.hostsPath), options: .atomic); mac.onStep = nil } }
            #expect((action == "add" ? mac.service.add("example.com") : mac.service.start(seconds: 600)).result == .ok); #expect(mac.onStep == nil)
            mac.pass(2); #expect(try mac.blocks(action == "add" ? sites + [Site("example.com")] : sites), "\(action)")
        }
    }

    @Test func R106_linesReturn() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 600).result == .ok); mac.pass(3)
        let good = mac.hosts
        let damage: [(String, () throws -> Void, String)] = [
            ("section deleted", { try mac.write("hosts", FakeMac.own) }, FakeMac.own),
            ("line edited", { try mac.write("hosts", good.replacingOccurrences(of: "0.0.0.0 x.com", with: "1.2.3.4 x.com")) }, FakeMac.own),
            ("emptied", { try mac.write("hosts", "") }, ""),
            ("replaced", { try Data(Fixtures.u1.utf8).write(to: URL(filePath: mac.hostsPath), options: .atomic) }, Fixtures.u1),
            ("deleted", { try FileManager.default.removeItem(atPath: mac.hostsPath) }, ""),
        ]
        for (name, break_, rest) in damage {
            try break_(); mac.pass(1)
            #expect(mac.bytes("hosts") == HostsText.section(sites) + Data(rest.utf8), "\(name)")
        }
    }

    @Test func R106_reportsWhatItCannotRepair() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 600).result == .ok); try mac.write("hosts", FakeMac.own)
        #expect(chflags(mac.hostsPath, UInt32(UF_IMMUTABLE)) == 0); defer { chflags(mac.hostsPath, 0) }
        mac.pass(2); #expect(mac.service.status().health == .hostsNotBlocking)
        #expect(chflags(mac.hostsPath, 0) == 0); mac.pass(1); #expect(mac.service.status().health == .ok); #expect(mac.blocks(sites))
    }

    @Test func R106_keepsUserEdits() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 60).result == .ok); mac.pass(5)
        try mac.write("hosts", mac.hosts + "10.0.0.9 printer\n"); mac.pass(5)
        #expect(mac.hosts.hasSuffix("10.0.0.9 printer\n")); #expect(mac.hosts.hasPrefix("# BEGIN HOLDFAST")); mac.pass(60)
        #expect(mac.hosts == FakeMac.own + "10.0.0.9 printer\n")
    }
}

@Suite struct ServiceTime {
    @Test func R401_clockForwardAndBack() throws {
        let mac = try FakeMac(); let began = mac.continuous; let end = try #require(mac.service.start(seconds: 600).end)
        mac.pass(100); mac.wall += 7200; mac.pass(1); #expect(mac.service.status().end == end + 7200); #expect(mac.current?.end == end + 7200)
        mac.pass(99); mac.wall -= 14_400; mac.pass(1); #expect(mac.service.status().end == end - 7200)
        while mac.record != nil, mac.continuous < began + 700 { mac.pass(1) }
        #expect((600...602).contains(mac.continuous - began)); #expect(mac.isClean)
    }

    /// Changes too small to notice one by one must not add up.
    @Test func R401_manySmallChanges() throws {
        let mac = try FakeMac(); let began = mac.continuous; #expect(mac.service.start(seconds: 600).result == .ok)
        while mac.record != nil, mac.continuous < began + 700 { mac.wall += 0.9; mac.pass(1) }
        #expect((600...602).contains(mac.continuous - began))
    }

    @Test func R401_endNeverDrifts() throws {
        let mac = try FakeMac(); let end = mac.service.start(seconds: 3600).end; mac.pass(3000); #expect(mac.service.status().end == end)
    }

    @Test func R401_jumpThenRestart() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 3600).result == .ok); mac.pass(100)
        let left = mac.remaining
        mac.wall += 7200; mac.pass(2); mac.restart(off: 60)
        #expect(abs(mac.remaining - (left - 62)) < 2); #expect(mac.service.status().state == .blocking)
    }

    @Test func R401_clockBehindAfterRestart() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 3600).result == .ok); mac.pass(100)
        let left = mac.remaining; mac.restart(off: 60, clockMoved: -3600)
        #expect(mac.remaining <= left + 30); #expect(mac.remaining >= left - 1); #expect(mac.record!.end - mac.record!.start == 3600)
    }

    @Test func R401_checkpointEvery30s() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 3600).result == .ok)
        for _ in 0..<300 { mac.pass(1); #expect(mac.continuous - mac.record!.checkpoint.continuous <= 30) }
    }
}

@Suite struct ServiceRequests {
    @Test func R107_extendWithinCap() throws {
        let mac = try FakeMac(); let end = try #require(mac.service.start(seconds: 43_200 - 1800).end); mac.pass(3600)
        let answer = mac.service.extend(seconds: 1800); #expect(answer.result == .ok); #expect(answer.end == end + 1800); #expect(answer.room == 0)
        let before = mac.everything; #expect(mac.service.extend(seconds: 60).result == .tooLong); #expect(mac.everything == before)
    }

    @Test func R107_addSite() throws {
        let mac = try FakeMac(); let end = mac.service.start(seconds: 600).end
        let answer = mac.service.add("example.com"); #expect(answer.result == .ok); #expect(answer.end == end)
        #expect(try mac.blocks(sites + [Site("example.com")])); #expect(mac.list == ["x.com", "reddit.com", "linkedin.com", "example.com"])
        #expect(mac.current?.sites == mac.list); #expect(mac.record?.sites == mac.list)
        let before = mac.everything; #expect(mac.service.add("www.example.com").result == .alreadyListed); #expect(mac.everything == before)
    }

    @Test func R107_failedAddChangesNothing() throws {
        for broken in ["state.json.tmp", "current.json.tmp", "list.json.tmp"] {
            let mac = try FakeMac(); #expect(mac.service.start(seconds: 600).result == .ok)
            try FileManager.default.createDirectory(atPath: mac.path(broken), withIntermediateDirectories: false)
            let before = mac.everything
            #expect(mac.service.add("example.com").result == .cannotSave, "\(broken)"); #expect(mac.service.status().sites.count == 3)
            #expect(mac.everything == before, "\(broken)")
        }
    }

    @Test func R107_listWhenIdle() throws {
        let mac = try FakeMac()
        #expect(mac.service.add("example.com").result == .ok); #expect(mac.list?.count == 4); #expect(mac.hosts == FakeMac.own)
        #expect(mac.service.remove("twitter.com").result == .ok); #expect(mac.list == ["reddit.com", "linkedin.com", "example.com"])
        #expect(mac.service.remove("nothere.com").result == .notListed); #expect(mac.service.remove("*").result == .notListed)
        #expect(mac.service.erase().result == .ok); #expect(mac.list == nil); #expect(mac.service.start(seconds: 60).sites.count == 3)
    }

    @Test func R107_listLimit() throws {
        let mac = try FakeMac()
        for index in 0..<197 { #expect(mac.service.add("a\(index).com").result == .ok) }
        let before = mac.everything; #expect(mac.service.add("one-more.com").result == .listFull); #expect(mac.everything == before)
        #expect(mac.service.start(seconds: 60).sites.count == 200)
    }

    /// Every request that must be refused, idle and during a block.
    @Test func V09b_everyRefusalChangesNothing() throws {
        let mac = try FakeMac(); #expect(mac.service.add("example.com").result == .ok); mac.pass(31); #expect(mac.service.undoAdd().result == .undoTooLate)
        var before = mac.everything
        let idle: [(Answer, Answer.Result)] = [
            (mac.service.start(seconds: 30), .badLength), (mac.service.extend(seconds: 300), .notBlocking), (mac.service.extend(seconds: -300), .notBlocking),
            (mac.service.undoStart(), .notBlocking), (mac.service.requestExit(), .notBlocking), (mac.service.cancelExit(), .notBlocking),
            (mac.service.confirmExit(exitSentence), .notBlocking),
            (mac.service.add("example.com"), .alreadyListed), (mac.service.add("*.com"), .badSite), (mac.service.remove("nothere.com"), .notListed),
        ]
        for (answer, expected) in idle { #expect(answer.result == expected); #expect(answer.state == .idle) }
        #expect(mac.everything == before)

        #expect(mac.service.start(seconds: 3600).result == .ok); mac.pass(40); before = mac.everything
        let end = mac.record?.end
        let blocking: [(Answer, Answer.Result)] = [
            (mac.service.start(seconds: 60), .alreadyBlocking), (mac.service.start(seconds: 43_200), .alreadyBlocking), (mac.service.start(seconds: 0), .alreadyBlocking),
            (mac.service.extend(seconds: 0), .badLength), (mac.service.extend(seconds: -300), .badLength), (mac.service.extend(seconds: Int.min), .badLength),
            (mac.service.extend(seconds: 39_601), .tooLong), (mac.service.extend(seconds: Int.max), .tooLong),
            (mac.service.undoStart(), .undoTooLate), (mac.service.undoAdd(), .undoTooLate), (mac.service.confirmExit(exitSentence), .exitNotReady),
            (mac.service.remove("x.com"), .blocking), (mac.service.remove("nothere.com"), .blocking), (mac.service.erase(), .blocking),
            (mac.service.add("x.com"), .alreadyListed),
        ]
        for (answer, expected) in blocking { #expect(answer.result == expected); #expect(answer.end == end); #expect(answer.state == .blocking) }
        for (reason, inputs) in SiteRules.refused { for text in inputs { let answer = mac.service.add(text); #expect(answer.result == .badSite); #expect(answer.refusal == reason) } }
        #expect(mac.everything == before)
    }

    @Test func V02_onlyListedFields() throws {
        let mac = try FakeMac()
        func files() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: mac.folder.appending(path: "data").path).sorted() }
        func fields(_ name: String) throws -> [String] { try (JSONSerialization.jsonObject(with: #require(mac.bytes(name))) as? [String: Any]).map { $0.keys.sorted() } ?? [] }
        #expect(try files() == [])
        #expect(mac.service.start(seconds: 60).result == .ok); #expect(try files() == ["current.json", "state.json"])
        #expect(mac.service.add("example.com").result == .ok); #expect(mac.service.extend(seconds: 60).result == .ok)
        #expect(try files() == ["current.json", "list.json", "state.json"])
        #expect(try fields("state.json") == ["checkpoint", "end", "sites", "start"])
        #expect(mac.service.requestExit().result == .ok); #expect(try fields("state.json") == ["checkpoint", "end", "exitWait", "sites", "start"]); #expect(try fields("current.json") == ["end", "sites"])
        mac.pass(125); #expect(try files() == ["list.json"])
    }

    @Test func P02_fileModes() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 60).result == .ok); #expect(mac.service.add("example.com").result == .ok)
        let user = NSUserName()
        for (name, readable) in [("state.json", false), ("current.json", true), ("list.json", true)] {
            let lines = try run("/bin/ls", ["-le", mac.path(name)]).out.split(separator: "\n")
            #expect(lines[0].hasPrefix("-rw-------"), "\(name)")
            #expect(lines.dropFirst().map { $0.trimmingCharacters(in: .whitespaces) } == (readable ? ["0: user:\(user) allow read"] : []), "\(name)")
        }
    }

    @Test func V10_stopsWhenIdle() throws {
        let mac = try FakeMac(); mac.pass(19); #expect(!mac.service.canStop); mac.pass(3); #expect(mac.service.canStop)
        _ = mac.service.status(); mac.pass(10); #expect(!mac.service.canStop); mac.pass(12); #expect(mac.service.canStop)
        #expect(mac.service.start(seconds: 60).result == .ok); mac.pass(40); #expect(!mac.service.canStop); mac.pass(25); #expect(mac.service.canStop)
    }
}

@Suite struct ServiceUndo {
    @Test(arguments: [(10, true), (29, true), (31, false), (35, false)]) func R304_undoStart(_ after: Int, _ works: Bool) throws {
        let mac = try FakeMac(); try mac.write("list.json", #"["reddit.com"]"#); #expect(mac.service.start(seconds: 600).undoStart == 30); mac.pass(after)
        let before = mac.everything; #expect((mac.service.status().undoStart != nil) == works)
        let answer = mac.service.undoStart()
        if works { #expect(answer.result == .ok); #expect(answer.state == .idle); #expect(mac.isClean); #expect(mac.list == ["reddit.com"]) }
        else { #expect(answer.result == .undoTooLate); #expect(mac.everything == before) }
    }

    @Test func R304_undoAddedSite() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 3600).result == .ok); mac.pass(300); let end = mac.record?.end
        let answer = mac.service.add("example.com"); #expect(answer.undoSite == "example.com"); #expect(answer.undoSiteLeft == 30); mac.pass(10)
        #expect(mac.service.undoAdd().result == .ok); #expect(mac.blocks(sites)); #expect(mac.list == ["x.com", "reddit.com", "linkedin.com"])
        #expect(mac.current?.sites.count == 3); #expect(mac.record?.end == end); #expect(mac.service.undoAdd().result == .undoTooLate)
        #expect(mac.service.add("example.com").result == .ok); mac.pass(31); let before = mac.everything
        #expect(mac.service.status().undoSite == nil); #expect(mac.service.undoAdd().result == .undoTooLate); #expect(mac.everything == before)
        // A site that was already blocked is not "added", so it cannot be taken out this way.
        #expect(mac.service.add("x.com").result == .alreadyListed); #expect(mac.service.undoAdd().result == .undoTooLate); #expect(mac.record?.sites.contains("x.com") == true)
    }

    @Test func R304_undoAddWhenIdle() throws {
        let mac = try FakeMac(); #expect(mac.service.add("example.com").undoSite == "example.com"); #expect(mac.service.undoAdd().result == .ok); #expect(mac.list?.count == 3)
        // Starting a block ends that offer: it must not become a way to take a site out of a block.
        #expect(mac.service.add("example.com").result == .ok); #expect(mac.service.start(seconds: 600).undoSite == nil); #expect(mac.service.undoAdd().result == .undoTooLate); #expect(mac.record?.sites.count == 4)
    }

    @Test func R304_cannotReopenUndo() throws {
        let tries: [(String, (FakeMac) -> Void)] = [("add time", { _ = $0.service.extend(seconds: 60) }), ("add a site", { _ = $0.service.add("example.com") }),
                                                   ("clock", { $0.wall -= 3600; $0.pass(1) }), ("restart service", { $0.launch() }), ("nothing", { _ in })]
        for (name, act) in tries {
            let mac = try FakeMac(); #expect(mac.service.start(seconds: 600).result == .ok); mac.pass(40); act(mac)
            #expect(mac.service.status().undoStart == nil, "\(name)"); #expect(mac.service.undoStart().result == .undoTooLate, "\(name)"); #expect(mac.record != nil)
        }
    }

    @Test func R304_undoSurvivesNothing() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 600).result == .ok); #expect(mac.service.add("example.com").result == .ok); mac.pass(5); mac.launch()
        #expect(mac.service.status().undoStart == nil); #expect(mac.service.status().undoSite == nil)
        #expect(mac.service.undoStart().result == .undoTooLate); #expect(mac.service.undoAdd().result == .undoTooLate)
    }
}

@Suite struct ServiceExit {
    @Test func R305_blocksThroughWait() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 3600).result == .ok); mac.pass(60)
        let current = mac.current; #expect(mac.service.requestExit().exitLeft == 600)
        for minute in 1...9 {
            mac.pass(60); #expect(mac.blocks(sites)); #expect(mac.current == current); #expect(mac.service.status().exitLeft == 600 - minute * 60)
            let before = mac.everything; #expect(mac.service.confirmExit(exitSentence).result == .exitNotReady); #expect(mac.everything == before)
        }
        mac.pass(59); #expect(mac.service.confirmExit(exitSentence).result == .exitNotReady); #expect(mac.blocks(sites))
        mac.pass(1); #expect(mac.service.status().exitLeft == 0); #expect(mac.service.confirmExit(exitSentence).state == .idle); #expect(mac.isClean)
        #expect(mac.service.start(seconds: 3600).exitLeft == nil)
    }

    @Test func R305_wrongSentenceToService() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 3600).result == .ok); #expect(mac.service.requestExit().result == .ok); mac.pass(660); let before = mac.everything
        for sentence in ["", "I am choosing to stop working now", "i am choosing to stop working now.", "I  am choosing to stop working now.", "I am choosing to stop working now.\n", "I am choosing to stop working now.x", String(repeating: "a", count: 10_000_000)] {
            #expect(mac.service.confirmExit(sentence).result == .wrongSentence); #expect(mac.everything == before)
        }
        #expect(mac.service.confirmExit("  I am choosing to stop working now. ").result == .ok); #expect(mac.isClean)
    }

    @Test func R305_staysReady() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 3600).result == .ok); #expect(mac.service.requestExit().result == .ok); mac.pass(2400)
        #expect(mac.blocks(sites)); #expect(mac.service.confirmExit(exitSentence).result == .ok); #expect(mac.isClean)
    }

    @Test func R305_cancel() throws {
        for wait in [300, 660] {
            let mac = try FakeMac(); let end = mac.service.start(seconds: 3600).end; #expect(mac.service.requestExit().result == .ok); mac.pass(wait)
            #expect(mac.service.cancelExit().exitLeft == nil); #expect(mac.service.confirmExit(exitSentence).result == .exitNotReady); #expect(mac.service.status().end == end)
            #expect(mac.service.requestExit().exitLeft == 600); mac.pass(599); #expect(mac.service.confirmExit(exitSentence).result == .exitNotReady); #expect(mac.blocks(sites))
        }
    }

    /// Asking again does not start the wait again.
    @Test func R305_askingTwice() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 3600).result == .ok); #expect(mac.service.requestExit().result == .ok); mac.pass(300)
        #expect(mac.service.requestExit().exitLeft == 300); mac.pass(300); #expect(mac.service.confirmExit(exitSentence).result == .ok)
    }

    @Test(arguments: [300, 660]) func R305_restart(_ wait: Int) throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 7200).result == .ok); #expect(mac.service.requestExit().result == .ok); mac.pass(wait); mac.restart(off: 60)
        #expect(mac.service.status().exitLeft == 600); #expect(mac.service.confirmExit(exitSentence).result == .exitNotReady); mac.pass(599)
        #expect(mac.service.confirmExit(exitSentence).result == .exitNotReady); mac.pass(1); #expect(mac.service.confirmExit(exitSentence).result == .ok)
    }

    /// The saved time is lower than the new boot's clock already shows. It must not look ready.
    @Test func R305_oldReadyTimeAfterRestart() throws {
        let mac = try FakeMac(); mac.continuous = 100; mac.launch(); #expect(mac.service.start(seconds: 7200).result == .ok); #expect(mac.service.requestExit().result == .ok); mac.pass(5)
        mac.boot = "later"; mac.wall += 60; mac.continuous = 90_000; mac.launch(); #expect(mac.service.status().exitLeft == 600)
    }

    @Test func R305_serviceCrash() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 3600).result == .ok); mac.pass(17); #expect(mac.service.requestExit().result == .ok); mac.pass(5); mac.launch(); mac.pass(295); mac.launch(); mac.pass(60)
        #expect(mac.service.requestExit().exitLeft == 240); mac.pass(240); #expect(mac.service.confirmExit(exitSentence).result == .ok)
    }

    @Test func R305_clockChange() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 3600).result == .ok); #expect(mac.service.requestExit().result == .ok); mac.pass(100); mac.wall += 7200; mac.pass(499)
        #expect(mac.service.confirmExit(exitSentence).result == .exitNotReady); mac.pass(1); #expect(mac.service.confirmExit(exitSentence).result == .ok)
    }

    @Test func R305_sleepCounts() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 3600).result == .ok); #expect(mac.service.requestExit().result == .ok); mac.sleep(601); #expect(mac.service.status().exitLeft == 0); #expect(mac.blocks(sites))
    }

    @Test func R305_timerEndsFirst() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 630).result == .ok); #expect(mac.service.requestExit().result == .ok); mac.pass(635); #expect(mac.isClean); #expect(mac.service.status().exitLeft == nil)
        #expect(mac.service.start(seconds: 600).exitLeft == nil); #expect(mac.service.confirmExit(exitSentence).result == .exitNotReady)
    }

    @Test(arguments: ["-5", "1e308", "\"soon\"", "null", "[]"]) func R305_damagedWaitField(_ value: String) throws {
        let mac = try FakeMac(); let end = mac.service.start(seconds: 3600).end; #expect(mac.service.requestExit().result == .ok); mac.pass(650)
        let text = String(decoding: try #require(mac.bytes("state.json")), as: UTF8.self), damaged = text.replacing(/"exitWait":[0-9.e+-]+/, with: "\"exitWait\":\(value)"); #expect(damaged != text)
        try mac.write("state.json", damaged); mac.launch(); #expect(mac.service.status().end == end); #expect(mac.service.status().exitLeft == 600); #expect(mac.service.confirmExit(exitSentence).result == .exitNotReady)
    }

    /// Review 3, L2: the exit works when nothing can be saved, and is saved as soon as it can.
    @Test func R305_exitWithoutDiskSpace() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 3600).result == .ok); try FileManager.default.createDirectory(atPath: mac.path("state.json.tmp"), withIntermediateDirectories: false)
        #expect(mac.service.requestExit().exitLeft == 600); #expect(mac.record?.exitWait == nil); #expect(mac.service.status().health == .cannotSave); mac.pass(100)
        try FileManager.default.removeItem(atPath: mac.path("state.json.tmp")); mac.pass(2); #expect(mac.record?.exitWait != nil); #expect(mac.service.status().health == .ok); mac.pass(498); #expect(mac.service.confirmExit(exitSentence).result == .ok); #expect(mac.isClean)
        let full = try FakeMac(); #expect(full.service.start(seconds: 3600).result == .ok); try FileManager.default.createDirectory(atPath: full.path("state.json.tmp"), withIntermediateDirectories: false)
        #expect(full.service.requestExit().result == .ok); full.pass(600); #expect(full.service.confirmExit(exitSentence).state == .idle); #expect(full.hosts == FakeMac.own)
    }

    @Test func R107_twelveHours() throws {
        let mac = try FakeMac(); #expect(mac.service.start(seconds: 11 * 3600).result == .ok); #expect(mac.service.extend(seconds: 3600).result == .ok); #expect(mac.service.extend(seconds: 60).result == .tooLong)
    }
}
