import Foundation
import Testing
@testable import HoldfastCore

/// The signed test build of the service, run by launchd in this user's session, under the shipped limits, on scratch files.
/// It works from copies, because macOS keeps background jobs out of the Documents folder.
final class TestJob {
    let folder: URL, name = "local.holdfast.test.\(UUID().uuidString.prefix(8))", caller: String
    static let domain = "gui/\(getuid())"
    var hostsPath: String { folder.appending(path: "hosts").path }
    static let own = Fixtures.macOS + Fixtures.u2

    init(load: Bool = true, callers: [String] = ["Caller"]) throws {
        folder = try scratchFolder(); caller = folder.appending(path: "Caller").path
        let manager = FileManager.default
        try manager.createDirectory(at: folder.appending(path: "data"), withIntermediateDirectories: false)
        try Self.own.write(to: folder.appending(path: "hosts"), atomically: false, encoding: .utf8)
        for program in ["holdfastd", "Caller"] { try manager.copyItem(at: Project.signed("debug").appending(path: program), to: folder.appending(path: program)) }
        try manager.copyItem(at: Project.root.appending(path: "Resources/holdfastd.sb"), to: folder.appending(path: "holdfastd.sb"))
        try trust(uid: getuid(), hashes: callers.map { try Self.hash(folder.appending(path: $0).path) })
        try writePlist()
        if load { try start() }
    }
    deinit { stop() }

    /// The shipped launchd file with the paths and the name replaced, plus the test build's two settings.
    private func writePlist() throws {
        let shipped = Project.root.appending(path: "Resources/local.holdfast.daemon.plist"), base = folder.path
        var text = try String(contentsOf: shipped, encoding: .utf8)
        for (from, to) in [("/usr/local/libexec/holdfast/", base + "/"), ("/usr/local/bin/holdfast", caller), ("/private/etc/hosts", hostsPath),
                           ("/Library/Application Support/Holdfast", base + "/data"), ("local.holdfast.daemon", name)] {
            #expect(text.contains(from)); text = text.replacingOccurrences(of: from, with: to)
        }
        text = text.replacingOccurrences(of: "\t<key>RunAtLoad</key>", with: """
            \t<key>StandardErrorPath</key><string>\(base)/errors</string>
            <key>EnvironmentVariables</key><dict><key>HOLDFAST_TEST_ROOT</key><string>\(base)</string><key>HOLDFAST_TEST_SERVICE</key><string>\(name)</string></dict>
            \t<key>RunAtLoad</key>
            """)
        try text.write(to: folder.appending(path: "job.plist"), atomically: true, encoding: .utf8)
    }

    func trust(uid: uid_t, hashes: [String]) throws {
        try JSONSerialization.data(withJSONObject: ["uid": uid, "hashes": hashes]).write(to: folder.appending(path: "trust.json"))
    }
    static func hash(_ path: String) throws -> String {
        let text = try run("/usr/bin/codesign", ["-dvvv", path]).err
        return try #require(text.split(separator: "\n").first { $0.hasPrefix("CDHash=") }).dropFirst(7).description
    }

    func start() throws { let result = try run("/bin/launchctl", ["bootstrap", Self.domain, folder.appending(path: "job.plist").path]); #expect(result.status == 0, "\(result.err)") }
    func stop() { _ = try? run("/bin/launchctl", ["bootout", "\(Self.domain)/\(name)"]) }
    var pid: Int32? {
        let text = (try? run("/bin/launchctl", ["print", "\(Self.domain)/\(name)"]).out) ?? ""
        return text.split(separator: "\n").first { $0.hasPrefix("\tpid = ") }.flatMap { Int32($0.dropFirst(7)) }
    }

    /// How often launchd has started the service, and how it last ended. A crash that launchd hides shows up here.
    var history: (starts: Int, lastExit: String) {
        let lines = ((try? run("/bin/launchctl", ["print", "\(Self.domain)/\(name)"]).out) ?? "").split(separator: "\n")
        func value(_ key: String) -> String { lines.first { $0.hasPrefix("\t\(key) = ") }.map { String($0.dropFirst(key.count + 4)) } ?? "" }
        return (Int(value("runs")) ?? 0, value("last exit code") + value("last terminating signal"))
    }

    func call(_ words: String..., from program: String? = nil) throws -> String {
        try run(program ?? caller, [name] + words).out.trimmingCharacters(in: .newlines)
    }
    func ask(_ request: String, _ value: String = "") throws -> Answer {
        let text = try call(request, value)
        return try JSONDecoder().decode(Answer.self, from: Data(text.utf8))
    }
    func bytes(_ name: String) -> Data? { FileManager.default.contents(atPath: folder.appending(path: name).path) }
    var everything: [Data?] { ["hosts", "data/list.json", "data/current.json"].map(bytes) }
    var isClean: Bool { bytes("hosts") == Data(Self.own.utf8) && bytes("data/state.json") == nil && bytes("data/current.json") == nil }
    var blocks: Bool { bytes("hosts") == HostsText.section(Site.defaults) + Data(Self.own.utf8) }

    /// Seconds until something becomes true, or nil when it takes too long.
    static func wait(_ limit: Double, until condition: () throws -> Bool) rethrows -> Double? {
        let start = Date()
        while Date().timeIntervalSince(start) < limit { if try condition() { return Date().timeIntervalSince(start) }; usleep(50_000) }
        return nil
    }
}

/// Everything here uses a real launchd job. Each test has its own, so they run at the same time.
@Suite struct ServiceJob {
    @Test func P06_acceptedCallerUnderSandbox() throws {
        for _ in 0..<5 {
            let job = try TestJob(), began = Date()
            let answer = try job.ask("start", "120")
            #expect(answer.result == .ok); #expect(job.blocks); #expect(Date().timeIntervalSince(began) < 3)
        }
    }

    @Test func V06a_strangersRefused() throws {
        let job = try TestJob(), manager = FileManager.default
        func copy(_ name: String) throws -> String { let to = job.folder.appending(path: name).path; try manager.copyItem(atPath: job.caller, toPath: to); return to }
        #expect(try job.ask("start", "120").result == .ok)
        let before = job.everything

        // The same program signed differently runs, and is refused.
        let other = try copy("other"); #expect(try run("/usr/bin/codesign", ["-f", "-s", "-", "--options", "runtime", "-i", "local.holdfast.Caller2", other]).status == 0)
        #expect(try run(other).out == "ran\n"); #expect(try job.call("add", "a.com", from: other) == "no answer")
        // Another program with the trusted one's name.
        let sameName = try copy("samename"); #expect(try run("/usr/bin/codesign", ["-f", "-s", "-", "-i", "local.holdfast.Caller", sameName]).status == 0)
        #expect(try job.call("erase", from: sameName) == "no answer")
        // Without a signature, or altered after signing, macOS stops it before it can call.
        let bare = try copy("bare"); #expect(try run("/usr/bin/codesign", ["--remove-signature", bare]).status == 0)
        #expect(try run(bare).status == SIGKILL)
        let altered = try copy("altered"), file = try FileHandle(forUpdating: URL(filePath: altered))
        try file.seek(toOffset: 20_000); try file.write(contentsOf: Data([1, 2, 3, 4])); try file.close()
        #expect(try run(altered).status == SIGKILL)
        // V06b: the real one is still accepted, and that did not help the others.
        #expect(try job.ask("status").state == .blocking); #expect(try job.call("status", from: other) == "no answer")
        #expect(job.everything == before)
    }

    /// The app as launchd runs it at login, next to a service under the shipped limits. It shows nothing on screen.
    final class AppJob {
        let job: TestJob, name: String, app: String
        init(trusted: Bool = true, resign: Bool = false) throws {
            job = try TestJob(load: false); name = job.name + ".app"; app = job.folder.appending(path: "Holdfast.app").path
            try FileManager.default.copyItem(atPath: Project.signed("debug").appending(path: "Holdfast.app").path, toPath: app)
            try job.trust(uid: getuid(), hashes: [TestJob.hash(job.caller)] + (trusted ? [TestJob.hash(app)] : []))
            if resign { #expect(try run("/usr/bin/codesign", ["-f", "-s", "-", "--options", "runtime", "-i", "local.holdfast.app.other", app]).status == 0) }
            var text = try String(contentsOf: Project.root.appending(path: "Resources/local.holdfast.app.plist"), encoding: .utf8)
            for (from, to) in [("/usr/local/libexec/holdfast/Holdfast.app", app), ("<string>local.holdfast.app<", "<string>\(name)<"),
                               ("\t<key>RunAtLoad</key>", "\t<key>EnvironmentVariables</key><dict><key>HOLDFAST_TEST_ROOT</key><string>\(job.folder.path)</string><key>HOLDFAST_TEST_SERVICE</key><string>\(job.name)</string></dict>\n\t<key>RunAtLoad</key>")] {
                #expect(text.contains(from)); text = text.replacingOccurrences(of: from, with: to)
            }
            try text.write(toFile: app + ".plist", atomically: true, encoding: .utf8)
            try job.start(); #expect(try run("/bin/launchctl", ["bootstrap", TestJob.domain, app + ".plist"]).status == 0)
        }
        deinit { _ = try? run("/bin/launchctl", ["bootout", "\(TestJob.domain)/\(name)"]) }
        var pid: Int32? { ((try? run("/bin/launchctl", ["print", "\(TestJob.domain)/\(name)"]).out) ?? "").split(separator: "\n").first { $0.hasPrefix("\tpid = ") }.flatMap { Int32($0.dropFirst(7)) } }
        func said() -> String? { _ = TestJob.wait(9) { job.bytes("app-said") != nil }; return job.bytes("app-said").map { String(decoding: $0, as: UTF8.self) } }
    }

    @Test func P06_appIsChecked() throws {
        let good = try AppJob(); #expect(good.said() == "ok idle"); #expect(try good.job.ask("status").result == .ok)
        let changed = try AppJob(resign: true); #expect(changed.said() == "no answer"); #expect(try changed.job.ask("status").result == .ok)
        let unknown = try AppJob(trusted: false); #expect(unknown.said() == "no answer")
    }

    @Test func R207_appQuitOrKilled() throws {
        let running = try AppJob(), job = running.job; let end = try #require(job.ask("start", "600").end); #expect(running.said()?.hasPrefix("ok") == true)
        let old = try #require(running.pid); #expect(Darwin.kill(old, SIGKILL) == 0)
        let back = TestJob.wait(15) { running.pid != nil && running.pid != old }; print("R207_appQuitOrKilled: back after \(back.map { String(format: "%.1f", $0) } ?? "never") s"); #expect(back != nil)
        #expect(job.blocks); #expect(try job.ask("status").end == end)
        // Quit ends the app with 0. launchd leaves it alone, and the block goes on.
        let now = try #require(running.pid); try Data().write(to: job.folder.appending(path: "quit-now")); #expect(TestJob.wait(8) { running.pid == nil } != nil)
        #expect(TestJob.wait(13) { running.pid != nil } == nil); #expect(now != old); #expect(job.blocks); #expect(try job.ask("status").end == end)
    }

    @Test func V06c_otherUserRefused() throws {
        let job = try TestJob(load: false); try job.trust(uid: getuid() + 1, hashes: [TestJob.hash(job.caller)]); try job.start()
        #expect(try job.call("start", "120") == "no answer"); #expect(job.isClean)
    }

    @Test(arguments: ["missing", "not JSON", "no hashes", "strange hash", "link", "writable by others"])
    func R104_blockEndsWithoutTrustFile(_ kind: String) throws {
        let job = try TestJob(load: false), path = job.folder.appending(path: "trust.json")
        switch kind {
        case "missing": try FileManager.default.removeItem(at: path)
        case "not JSON": try Data("{".utf8).write(to: path)
        case "link": // Review 1, L4.
            try FileManager.default.moveItem(at: path, to: job.folder.appending(path: "real.json"))
            try FileManager.default.createSymbolicLink(at: path, withDestinationURL: job.folder.appending(path: "real.json"))
        case "writable by others": #expect(chmod(path.path, 0o664) == 0)
        case "no hashes": try job.trust(uid: getuid(), hashes: [])
        default: try job.trust(uid: getuid(), hashes: ["zz\" or anchor apple"])
        }
        // A block that has 6 seconds left, from before the Mac was restarted.
        let now = Date().timeIntervalSince1970
        try Data(#"{"sites":["x.com","reddit.com","linkedin.com"],"start":\#(now - 114),"end":\#(now + 6),"checkpoint":{"wall":\#(now - 1),"continuous":1,"boot":"before"}}"#.utf8)
            .write(to: job.folder.appending(path: "data/state.json"))
        try job.start()
        #expect(TestJob.wait(3) { job.blocks } != nil); #expect(try job.call("extend", "60") == "no answer")
        #expect(TestJob.wait(12) { job.isClean } != nil); #expect(Date().timeIntervalSince1970 - now < 11)
    }

    /// A real one-minute block, watched for network use, with a crash, a request to stop and edits along the way.
    @Test func R104_realBlockEndsOnTime() throws {
        let job = try TestJob(), answer = try job.ask("start", "60"), end = try #require(answer.end)
        #expect(answer.result == .ok)

        // R105: killed, then asked to stop. launchd brings it back both times, and the sites stay blocked.
        for signal in [SIGKILL, SIGTERM] {
            let old = try #require(job.pid); #expect(Darwin.kill(old, signal) == 0)
            let back = TestJob.wait(15) { job.pid != nil && job.pid != old }
            print("R105_launchdRestarts: back after \(back.map { String(format: "%.1f", $0) } ?? "never") s"); #expect(back != nil)
            let status = try job.ask("status"); #expect(status.end == end); #expect(status.state == .blocking); #expect(job.blocks)
        }
        // R106: the lines return.
        try Data(TestJob.own.utf8).write(to: URL(filePath: job.hostsPath))
        #expect(TestJob.wait(5) { job.blocks } != nil)

        // V01a: no sockets, looked at once a second until the end.
        var looks = 0
        while Date().timeIntervalSince1970 < end - 1 {
            #expect(job.blocks)
            if let pid = job.pid { #expect(try run("/usr/sbin/lsof", ["-nP", "-a", "-i", "-p", "\(pid)"]).out == ""); looks += 1 }
            Thread.sleep(forTimeInterval: 1)
        }
        #expect(looks > 5)
        #expect(TestJob.wait(6) { job.isClean } != nil); #expect(Date().timeIntervalSince1970 - end < 5); #expect(Date().timeIntervalSince1970 >= end)
        // V10: it stops by itself, and a start right after that is still quick.
        #expect(TestJob.wait(40) { job.pid == nil } != nil); #expect(job.history.lastExit.hasPrefix("0")); #expect(job.history.starts == 3)
        let began = Date(); #expect(try job.ask("start", "60").result == .ok); #expect(Date().timeIntervalSince(began) < 3)
    }

    /// A newer build takes over a running block, with launchd's real restart. The old command is refused afterwards.
    @Test func R402_restartKeepsTheBlock() throws {
        let job = try TestJob(), manager = FileManager.default, end = try #require(job.ask("start", "900").end); #expect(try job.ask("request-exit").exitLeft == 600); let old = try #require(job.pid)
        func newer(_ program: String) throws -> String { // The same program with another code hash, put in place in one step.
            let path = job.folder.appending(path: program).path, copy = path + ".new"; try manager.copyItem(atPath: path, toPath: copy)
            #expect(try run("/usr/bin/codesign", ["-f", "-s", "-", "--options", "runtime", "-i", "local.holdfast.\(program).newer", copy]).status == 0); #expect(rename(copy, path) == 0); return path
        }
        try manager.copyItem(atPath: job.caller, toPath: job.caller + "-old"); #expect(try job.call("status", from: job.caller + "-old").contains("blocking"))
        _ = try newer("holdfastd"); try job.trust(uid: getuid(), hashes: [TestJob.hash(newer("Caller"))])
        var gaps = 0; let watching = Thread { while !Thread.current.isCancelled { if !job.blocks { gaps += 1 }; usleep(5000) } }; watching.start()
        let began = Date(); #expect(try run("/bin/launchctl", ["kickstart", "-k", "\(TestJob.domain)/\(job.name)"]).status == 0)
        #expect(TestJob.wait(15) { job.pid != nil && job.pid != old } != nil); let answer = try job.ask("status"); print("R402_restartKeepsTheBlock: the new service answered after \(String(format: "%.1f", Date().timeIntervalSince(began))) s")
        watching.cancel(); usleep(20_000); #expect(gaps == 0, "the sites were open for a moment"); #expect(answer.end == end); #expect(answer.state == .blocking); #expect((580...600).contains(answer.exitLeft ?? 0))
        #expect(try job.call("status", from: job.caller + "-old") == "no answer")
    }

    /// B05 rehearsed: killed five times in a row.
    @Test func B05_killedFiveTimes() throws {
        let job = try TestJob(); let end = try #require(job.ask("start", "600").end); var last: Int32?
        for _ in 0..<5 {
            let before = last
            // In the instant that launchd starts a program, a signal to it can be refused. So this tries until the kill lands.
            #expect(TestJob.wait(15) { guard let now = job.pid, now != before, Darwin.kill(now, SIGKILL) == 0 else { return false }; last = now; return true } != nil); #expect(job.blocks)
        }
        let began = Date(); #expect(TestJob.wait(60) { job.pid != nil && job.pid != last } != nil); print("B05_killedFiveTimes: back \(String(format: "%.1f", Date().timeIntervalSince(began))) s after the last kill"); #expect(try job.ask("status").end == end); #expect(job.blocks)
    }

    @Test func V10_refusalsDoNotKeepItRunning() throws {
        let job = try TestJob(); #expect(try job.ask("start", "5").result == .badLength); #expect(try job.ask("status").state == .idle)
        #expect(TestJob.wait(10) { job.pid == nil } == nil)
        #expect(TestJob.wait(40) { job.pid == nil } != nil); #expect(job.isClean); #expect(job.history.lastExit.hasPrefix("0")); #expect(job.history.starts == 1)
    }

    @Test func V09a_badMessages() throws {
        let job = try TestJob(); #expect(try job.ask("start", "600").result == .ok)
        let before = job.everything, pid = job.pid, children = "/usr/bin/pgrep"
        #expect(try run(job.caller, [job.name, "bad"]).out.hasSuffix("sent\n"))
        #expect(job.pid == pid); #expect(job.everything == before); #expect(try run(children, ["-P", "\(try #require(pid))"]).out == "")
        #expect(!FileManager.default.fileExists(atPath: "/tmp/holdfast-was-here"))
        #expect(try job.ask("status").state == .blocking); #expect(job.history.starts == 1)
    }

    /// Runs a small probe under the shipped limits, standing in for a hijacked service.
    @Test func V11_limitsHold() throws {
        let folder = try scratchFolder(), base = folder.path, manager = FileManager.default
        try manager.createDirectory(atPath: base + "/data", withIntermediateDirectories: false)
        for name in ["hosts", "hosts2", "trust.json", "trust2.json", "command", "data/list.json", "data/other.json"] { try Data("x".utf8).write(to: folder.appending(path: name)) }
        let probe = Project.programs.appending(path: "Probe").path, program = base + "/holdfastd"
        try manager.copyItem(atPath: probe, toPath: program)
        /// A throwaway process for the probe to send signals to.
        func victim() throws -> String {
            let process = Process(); process.executableURL = URL(filePath: "/bin/sleep"); process.arguments = ["20"]; try process.run()
            return "\(process.processIdentifier)"
        }
        let limits = ["-D", "SERVICE=\(program)", "-D", "TRUST=\(base)/trust.json", "-D", "COMMAND=\(base)/command", "-D", "APP=\(base)/Holdfast.app", "-D", "HOSTS=\(base)/hosts",
                      "-D", "DATA=\(base)/data", "-f", Project.root.appending(path: "Resources/holdfastd.sb").path, program]
        func words() throws -> [String] { [base, try victim(), NSHomeDirectory(), try victim(), try victim()] }
        let free = try run(program, words()).out, limited = try run("/usr/bin/sandbox-exec", limits + words()).out
        let wanted = """
            connect out: no
            send a packet: no
            listen: no
            look up a name: no
            read a home file: no
            read another file here: no
            read another trust file: no
            read the password file: no
            talk to another service: no
            write to the system log: no
            write another data file: no
            write next to the hosts file: no
            write the trust file: no
            write its own program: no
            run a shell: no
            stop a process: no
            kill a process: no
            read the hosts file: yes
            write the hosts file: yes
            read the trust file: yes
            write its own data: yes
            send a hangup: yes

            """
        #expect(limited == wanted, "\(limited)")
        // Without the limits the same probe can do all of it, so the refusals above come from the limits.
        #expect(!free.contains(": no"), "\(free)")
    }
}
