import Foundation
import Testing
@testable import HoldfastClient
@testable import HoldfastCore
@testable import HoldfastStatus
@testable import holdfast
@testable import holdfastd

/// The command, talking to the real service logic on a pretend Mac. The clock says 14:00:00.4, in a zone without summer time.
final class Terminal {
    let mac: FakeMac
    var command: Command
    var answers = true, isBraveOpen = false

    /// What the extension last said.
    func brave(on: Bool = true, privateOn: Bool = true, sites: [String] = ["x.com", "twitter.com", "reddit.com", "linkedin.com"], age: Double = 1) throws {
        isBraveOpen = true
        try FileManager.default.createDirectory(atPath: command.files.user, withIntermediateDirectories: true)
        let rows = [BrowserRow(browser: "Brave", on: on, sites: sites, seen: mac.wall - age), BrowserRow(browser: "Brave private", on: privateOn, sites: sites, seen: mac.wall - age)]
        try JSONEncoder().encode(rows).write(to: URL(filePath: command.files.user + "/status.json"))
    }

    init(list: String? = nil) throws {
        mac = try FakeMac(); mac.wall = 1_800_021_600.4 // 15 January 2027, 14:00 UTC
        if let list { try mac.write("list.json", list) }
        command = Command(ask: { _, _ in nil })
        command.files.data = mac.folder.appending(path: "data").path; command.files.service = mac.hostsPath
        command.files.user = mac.folder.appending(path: "user").path; command.files.preferences = "local.holdfast.test"
        command.zone = TimeZone(identifier: "UTC")!; command.isRoot = false
        command.isBraveOpen = { [unowned self] in isBraveOpen }; command.pause = { _ in }
        command.now = { [mac] in mac.wall }
        command.ask = { [unowned self] request, _ in
            guard answers else { return nil }
            switch request {
            case .start(let seconds): return mac.service.start(seconds: seconds)
            case .extend(let seconds): return mac.service.extend(seconds: seconds)
            case .add(let site): return mac.service.add(site)
            case .remove(let site): return mac.service.remove(site)
            case .erase: return mac.service.erase()
            case .undoStart: return mac.service.undoStart()
            case .undoAdd: return mac.service.undoAdd()
            case .requestExit: return mac.service.requestExit()
            case .cancelExit: return mac.service.cancelExit()
            case .confirmExit(let sentence): return mac.service.confirmExit(sentence)
            case .status: return mac.service.status()
            }
        }
    }
    func type(_ line: String) -> Command.Output { command.run(line.split(separator: " ").map(String.init)) }
}

private func says(_ text: String) -> Command.Output { .init(out: text + "\n") }
private func refuses(_ text: String) -> Command.Output { .init(err: text + "\n", code: 1) }
private let rescue = "sudo /usr/local/libexec/holdfast/rescue.sh"

@Suite struct CommandWords {
    @Test func R101_exactMessagesWhenIdle() throws {
        let rows: [(String, Command.Output)] = [
            ("start", refuses("Say how long to block for: holdfast start --for 50m")),
            ("start 50m", refuses("Say how long to block for: holdfast start --for 50m")),
            ("start --for 13h", refuses("A block can last from 1 minute to 12 hours. Try: holdfast start --for 50m")),
            ("start --for abc", refuses("\"abc\" is not a length of time. Use minutes or hours, like 50m or 1h30m.")),
            ("extend --by 5m", refuses("Nothing is blocked. To start: holdfast start --for 50m")),
            ("remove example.com", refuses("example.com is not on your list. To see your list: holdfast list")),
            ("list", says("On your list:\nX (x.com, twitter.com)\nReddit (reddit.com)\nLinkedIn (linkedin.com)")),
            ("status", says("Nothing is blocked. 3 sites are on your list.\nBrave: not open. Holdfast checks it when you open it.\nSafari: basic cover only.")),
            ("stop", says("Nothing is blocked.")),
            ("strat", refuses("Holdfast does not know \"strat\". To see what it can do: holdfast help")),
            ("add example.com", says("Added example.com. It will be blocked next time you start a block.")),
            ("add www.Example.com", says("example.com is already on your list.")),
            ("add mobile.twitter.com", says("X is already on your list.")),
            ("list", says("On your list:\nX (x.com, twitter.com)\nReddit (reddit.com)\nLinkedIn (linkedin.com)\nexample.com")),
            ("remove example.com", says("Removed example.com from your list.")),
            ("remove twitter.com", says("Removed X (x.com, twitter.com) from your list.")),
            ("remove reddit.com", says("Removed Reddit (reddit.com) from your list.")),
            ("status", says("Nothing is blocked. 1 site is on your list.\nBrave: not open. Holdfast checks it when you open it.\nSafari: basic cover only.")),
            ("remove linkedin.com", says("Removed LinkedIn (linkedin.com) from your list.")),
            ("list", says("Your list is empty. To add a site: holdfast add reddit.com")),
            ("start --for 50m", refuses("Your list is empty. Add a site first: holdfast add reddit.com")),
            ("erase", says("Erased all Holdfast data. Your list is back to X, Reddit and LinkedIn.")),
            ("status", says("Nothing is blocked. 3 sites are on your list.\nBrave: not open. Holdfast checks it when you open it.\nSafari: basic cover only.")),
        ]
        let terminal = try Terminal()
        for (line, expected) in rows { #expect(terminal.type(line) == expected, "\(line)") }
    }

    @Test func R101_exactMessagesInABlock() throws {
        let terminal = try Terminal()
        let rows: [(String, Command.Output)] = [
            ("start --for 50m", says("Blocking X, Reddit and LinkedIn until 14:51.\nReload any of these sites you already have open.")),
            ("status", says("Blocking X, Reddit and LinkedIn until 14:51. 51 min left.\nBrave: not open. Holdfast checks it when you open it.\nSafari: basic cover only.")),
            ("start --for 1m", refuses("A block is already running until 14:51. To add time: holdfast extend --by 10m")),
            ("stop", refuses("A block can't be stopped at once. For a way out, choose Emergency exit in the Holdfast menu. It takes 10 minutes.")),
            ("extend", refuses("Say how much time to add: holdfast extend --by 10m")),
            ("extend --by 0m", refuses("You can only add time, 1 minute or more. The block still ends at 14:51.")),
            ("extend --by -5m", refuses("You can only add time, 1 minute or more. The block still ends at 14:51.")),
            ("extend --by 12h", refuses("A block can last 12 hours in total. You can add up to 670 min. It still ends at 14:51.")),
            ("extend --by 5m", says("Added 5 min. Blocking until 14:56.")),
            ("add example.com", says("Added example.com. It is blocked until 14:56.")),
            ("status", says("Blocking 4 sites until 14:56. 56 min left.\nBrave: not open. Holdfast checks it when you open it.\nSafari: basic cover only.")),
            ("remove example.com", refuses("Sites can't be removed during a block. This one ends at 14:56.")),
            ("erase", refuses("Nothing was erased, because a block is running. Try again after 14:56.")),
            ("extend --by 1h5m", says("Added 65 min. Blocking until 16:01.")),
            ("extend --by 10h", says("Added 600 min. Blocking until 02:01.")),
            ("extend --by 1m", refuses("This block is already 12 hours long, which is the limit. It still ends at 02:01.")),
        ]
        for (line, expected) in rows { #expect(terminal.type(line) == expected, "\(line)") }
    }

    @Test func R109_everyRefusalByCommand() throws {
        let terminal = try Terminal(), before = terminal.type("list")
        let words: [Refusal: (String) -> String] = [
            .ipAddress: { _ in "Holdfast blocks site names, not number addresses. Use a name like reddit.com." },
            .wildcard: { _ in "Leave out the *. Use the site's name, like reddit.com." },
            .bareEnding: { "\"\($0)\" is not a full site name. Use the full name, like reddit.com." },
            .protected: { "\($0) can't be blocked, because your Mac relies on it." },
            .pageAddress: { _ in "That is the address of a page. Use only the site's name, like linkedin.com." },
            .malformed: { _ in "That is not a site name. Use a name like reddit.com." },
        ]
        for (reason, inputs) in SiteRules.refused {
            for input in inputs { #expect(terminal.command.run(["add", input]) == refuses(words[reason]!(input)), "\(input.debugDescription)") }
        }
        #expect(terminal.type("add") == refuses(words[.malformed]!(""))); #expect(terminal.type("list") == before)
    }

    @Test func R101_troubleMessages() throws {
        let terminal = try Terminal()
        terminal.command.files.service = "/nowhere"
        #expect(terminal.type("status") == refuses("Holdfast is not fully installed. In the Holdfast folder, run: make install"))
        terminal.command.files.service = terminal.mac.hostsPath; terminal.command.isRoot = true
        #expect(terminal.type("start --for 50m") == refuses("Run this without sudo: holdfast start --for 50m"))
        #expect(terminal.type("status") == refuses("Run this without sudo: holdfast status"))
        terminal.command.isRoot = false; terminal.answers = false
        for line in ["start --for 50m", "extend --by 5m", "add a.com", "remove x.com", "erase"] {
            #expect(terminal.type(line) == refuses("Holdfast's service did not answer, so this may not have worked. Check with: holdfast status"))
        }
        terminal.answers = true
        #expect(chflags(terminal.mac.hostsPath, UInt32(UF_IMMUTABLE)) == 0); defer { chflags(terminal.mac.hostsPath, 0) }
        #expect(terminal.type("start --for 50m") == refuses("The block did not start, because the hosts file could not be changed. Nothing is blocked. Check that /etc/hosts is an ordinary, unlocked file, then try again."))
        #expect(chflags(terminal.mac.hostsPath, 0) == 0)
        #expect(terminal.type("start --for 1m").code == 0)
        // The service is gone in a block, then the hosts file cannot be cleaned at the end.
        terminal.answers = false
        #expect(terminal.type("status") == says("Blocking X, Reddit and LinkedIn until 14:02. 2 min left.\nNeeds attention: the service is not running, so the block may not end by itself. Restart the Mac. If sites are still blocked after 14:02, run: \(rescue)\nBrave: not open. Holdfast checks it when you open it.\nSafari: basic cover only."))
        #expect(terminal.type("status --json").out.contains(#""health":"service not running""#))
        terminal.answers = true; #expect(chflags(terminal.mac.hostsPath, UInt32(UF_IMMUTABLE)) == 0); terminal.mac.pass(65)
        #expect(terminal.type("status") == says("The block has ended, but the hosts file could not be cleaned. Holdfast is still trying. To fix it now, run: \(rescue)"))
        #expect(terminal.type("status --json").out.contains(#""state":"ending""#)); #expect(terminal.type("status --json").out.contains(#""health":"hosts file not clean""#))
        #expect(terminal.type("start --for 5m") == refuses("The last block is still being cleaned up. Check with: holdfast status"))
    }

    @Test func R208_browserLines() throws {
        let terminal = try Terminal(); let safari = "Safari: basic cover only.", still = " New visits are still blocked."
        func lines() -> [String] { terminal.type("status").out.split(separator: "\n").dropFirst().map(String.init) }
        let off = "Brave: needs attention. In brave://extensions, keep Developer mode on and turn on Holdfast. In its details, turn on \"Allow access to file URLs\"."
        let ok = "Brave: needs attention. example.com is not allowed yet. Click the Holdfast button in Brave, then Allow."
        let hidden = "Brave, private windows: needs attention. In brave://extensions, open Holdfast's details and turn on \"Allow in Private\"."
        terminal.isBraveOpen = true; #expect(lines() == [off, safari]) // Never said anything.
        try terminal.brave(); #expect(lines() == ["Brave: fully covered.", safari])
        try terminal.brave(age: 80); #expect(lines() == ["Brave: fully covered.", safari]); try terminal.brave(age: 100); #expect(lines() == [off, safari]); try terminal.brave(age: -100); #expect(lines() == [off, safari])
        try terminal.brave(privateOn: false); #expect(lines() == ["Brave: fully covered.", hidden, safari]); try terminal.brave(on: false, privateOn: false); #expect(lines() == [off, safari])
        #expect(terminal.type("add example.com").code == 0); try terminal.brave(); #expect(lines() == [ok, safari])
        #expect(terminal.type("start --for 50m").out.contains("Reload any")); try terminal.brave(); #expect(lines() == [ok + still, safari])
        try terminal.brave(age: 11); #expect(lines() == [off + still, safari]); terminal.isBraveOpen = false; #expect(lines() == ["Brave: not open. Holdfast checks it when you open it.", safari])
        // Several sites waiting, idle and in a block.
        let more = try Terminal(); more.isBraveOpen = true; #expect(more.type("add example.com").code == 0); #expect(more.type("add example.org").code == 0); try more.brave()
        func first() -> String { String(more.type("status").out.split(separator: "\n")[1]) }
        #expect(first() == "Brave: needs attention. example.com and example.org are not allowed yet. Click the Holdfast button in Brave, then Allow for each site.")
        for site in ["example.net", "example.edu"] { #expect(more.type("add \(site)").code == 0) }; #expect(first() == "Brave: needs attention. 4 sites are not allowed yet. Click the Holdfast button in Brave, then Allow for each site.")
        #expect(more.type("start --for 50m").code == 0); try more.brave(); #expect(first() == "Brave: needs attention. 4 sites are not allowed yet. Click the Holdfast button in Brave, then Allow for each site.\(still)")
        // Only part of X is allowed: that is not "fully covered".
        let other = try Terminal(); try other.brave(sites: ["x.com", "reddit.com", "linkedin.com"]); #expect(other.type("status").out.contains("Brave: needs attention. X is not allowed yet."))
        try other.brave(); #expect(other.type("start --for 50m") == says("Blocking X, Reddit and LinkedIn until 14:51."))
        #expect(other.type("add example.com") == says("Added example.com. It is blocked until 14:51.\nTo switch open tabs too, click the Holdfast button in Brave and allow example.com."))
    }

    @Test func R110_json() throws {
        let terminal = try Terminal()
        #expect(terminal.type("status --json") == says(#"{"state":"idle","sites":[],"end":null,"health":"ok"}"#))
        _ = terminal.type("start --for 50m")
        #expect(terminal.type("status --json") == says(#"{"state":"blocking","sites":["x.com","reddit.com","linkedin.com"],"end":"2027-01-15T14:50:01Z","health":"ok"}"#))
        terminal.command.zone = TimeZone(secondsFromGMT: -5 * 3600)!
        #expect(terminal.type("status --json").out.contains(#""end":"2027-01-15T09:50:01-05:00""#))
        #expect(throws: Never.self) { try JSONSerialization.jsonObject(with: Data(terminal.type("status --json").out.utf8)) }
    }

    @Test func R107_refusalsKeepEndTime() throws {
        let terminal = try Terminal(); _ = terminal.type("start --for 50m"); let before = terminal.type("status --json")
        for line in ["stop", "start --for 1m", "extend --by -5m", "remove x.com", "erase"] { #expect(terminal.type(line).code == 1); #expect(terminal.type("status --json") == before) }
    }

    @Test func R101_lengthForms() {
        for (text, seconds) in ["50m": 3000, "1h": 3600, "1h30m": 5400, "2h": 7200, "120m": 7200, "0m": 0, "121m": 7260, "13h": 46_800] { #expect(Command.parseLength(text) == seconds) }
        for text in ["0", "30s", "50", "1.5h", "-5m", "abc", "", "m", "h", "99999999999999999999m", "\u{FF15}m", "1h 30m", "1h90m", "1h30", "1m30", "1m1h", "1hm", " 5m", "5M"] {
            #expect(Command.parseLength(text) == nil, "\(text)")
        }
    }

    @Test func R101_refusedLengthsStartNothing() throws {
        let terminal = try Terminal(), before = terminal.mac.everything
        for text in ["0", "0m", "30s", "50", "1.5h", "-5m", "721m", "13h", "abc", "", "99999999999999999999m", "999999h"] { #expect(terminal.command.run(["start", "--for", text]).code == 1, "\(text)") }
        #expect(terminal.mac.everything == before)
    }

    @Test func R101_shownTimeRoundsUp() {
        let zone = TimeZone(identifier: "UTC")!, day = 1_800_000_000.0 - 28_800 // midnight
        for (seconds, shown) in [(53_341.0, "14:50"), (53_400, "14:50"), (86_370, "00:00"), (86_400, "00:00"), (0, "00:00")] { #expect(Wording.time(day + seconds, zone) == shown) }
    }

    @Test func R101_strangeInputIsSafeToPrint() throws {
        let terminal = try Terminal()
        for text in ["\u{1B}[31mred", "\u{7}bell", String(repeating: "a", count: 5000), "\u{202E}txet", "é\n\n"] {
            for output in [terminal.command.run(["add", text]), terminal.command.run([text]), terminal.command.run(["start", "--for", text]), terminal.command.run(["remove", text])] {
                #expect(output.code == 1); #expect(output.out.isEmpty); #expect(output.err.utf8.count < 200)
                #expect(output.err.dropLast().unicodeScalars.allSatisfy { (0x20...0x7E).contains($0.value) })
            }
        }
    }

    @Test func P07_eraseIdle() throws {
        let terminal = try Terminal(list: #"["example.com"]"#), user = URL(filePath: terminal.command.files.user)
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        for name in ["status.json", "counts.json"] { try Data("{}".utf8).write(to: user.appending(path: name)) }
        UserDefaults.standard.setPersistentDomain(["notifications": true], forName: "local.holdfast.test")
        #expect(terminal.type("erase").code == 0)
        #expect(!FileManager.default.fileExists(atPath: user.path)); #expect(terminal.mac.list == nil)
        #expect(UserDefaults.standard.persistentDomain(forName: "local.holdfast.test")?.isEmpty ?? true)
        #expect(terminal.type("start --for 1m").out.hasPrefix("Blocking X, Reddit and LinkedIn"))
    }

    @Test func P07_eraseRefused() throws {
        let terminal = try Terminal(), user = URL(filePath: terminal.command.files.user)
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true); try Data("{}".utf8).write(to: user.appending(path: "counts.json"))
        _ = terminal.type("start --for 5m"); let before = terminal.mac.everything
        #expect(terminal.type("erase").code == 1); #expect(terminal.mac.everything == before)
        #expect(FileManager.default.fileExists(atPath: user.appending(path: "counts.json").path))
    }

    @Test func helpNamesEveryCommand() throws {
        let terminal = try Terminal(), help = terminal.type("help")
        #expect(help.code == 0); #expect(terminal.command.run([]) == help); #expect(help.out.contains("1 minute to 12 hours"))
        for word in Command.known where word != "stop" && word != "help" { #expect(help.out.contains("holdfast \(word)")) }
    }
}
