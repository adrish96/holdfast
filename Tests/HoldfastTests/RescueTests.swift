import Foundation
import Testing
@testable import HoldfastCore

/// The shipped rescue script with only its block of paths replaced, so it works on a scratch folder.
struct RescueCopy {
    enum Service: String { case stops, neverLoaded, stopsAfterAWhile, neverStops }
    let hosts: HostsCopy, script: String, changedLines: [String: String]
    var folder: URL { hosts.folder }
    var log: String { (try? String(contentsOf: folder.appending(path: "log"), encoding: .utf8)) ?? "" }

    static let shipped = Project.root.appending(path: "scripts/rescue.sh")

    init(_ bytes: Data, service: Service = .stops, tools: [String: String] = [:]) throws {
        hosts = try HostsCopy(bytes)
        let folder = hosts.folder, base = folder.path
        try FileManager.default.createDirectory(at: folder.appending(path: "data"), withIntermediateDirectories: true)
        // Stands in for launchctl. "running" exists while the pretend service is loaded.
        let launchctl = """
            #!/bin/sh
            echo "$1 $(/usr/bin/cksum < "\(hosts.path)" | /usr/bin/tr -d ' ') $(ls "\(base)/data" | /usr/bin/tr '\\n' ',')" >> "\(base)/log"
            case "$1:\(service.rawValue)" in
              print:*) [ -f "\(base)/running" ] ;;
              bootout:stops) rm -f "\(base)/running" ;;
              bootout:stopsAfterAWhile) (sleep 1.5; rm -f "\(base)/running") >/dev/null 2>&1 & exit 36 ;;
              bootout:*) exit 3 ;;
            esac
            """
        let fake = folder.appending(path: "launchctl")
        try launchctl.write(to: fake, atomically: true, encoding: .utf8)
        try run("/bin/chmod", ["+x", fake.path])
        if service != .neverLoaded { try Data().write(to: folder.appending(path: "running")) }
        try Data("plist".utf8).write(to: folder.appending(path: "plist"))

        changedLines = [
            "HOSTS=/private/etc/hosts": "HOSTS='\(hosts.path)'",
            "DATA=\"/Library/Application Support/Holdfast\"": "DATA='\(base)/data'",
            "PLIST=/Library/LaunchDaemons/local.holdfast.daemon.plist": "PLIST='\(base)/plist'",
            "LAUNCHCTL=/bin/launchctl": "LAUNCHCTL='\(fake.path)'",
            "KILLALL=/usr/bin/killall": "KILLALL=/usr/bin/true",
            "AWK=/usr/bin/awk": "AWK=\(tools["awk"] ?? "/usr/bin/awk")",
            "SED=/usr/bin/sed": "SED=\(tools["sed"] ?? "/usr/bin/sed")",
            "WAIT=20": "WAIT=3",
            "NEED_UID=0": "NEED_UID=\(getuid())",
        ]
        let lines = changedLines
        let text = try String(contentsOf: Self.shipped, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false)
            .map { lines[String($0)] ?? String($0) }.joined(separator: "\n")
        script = folder.appending(path: "rescue.sh").path
        try text.write(toFile: script, atomically: true, encoding: .utf8)
    }

    func data(_ name: String) -> URL { folder.appending(path: "data/\(name)") }
    func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: data(name).path) }
    func rescue() throws -> Output { try run("/bin/sh", [script]) }
}

private let sites = Site.defaults
private let done = "The block has ended and your hosts file is clean. Your site list is kept. Reload any page that still does not open.\n"
private let nothing = "No Holdfast lines were found in your hosts file. Nothing is blocked by Holdfast.\n"

@Suite struct RescueScript {
    @Test func R108_matchesEditor() throws {
        var cases: [(String, Data)] = []
        for (name, bytes) in Fixtures.clean { cases.append((name, HostsText.apply(sites, to: bytes))); cases.append((name + " untouched", bytes)) }
        for (name, bytes, cleaned) in Fixtures.damaged { #expect(HostsText.clean(bytes) == cleaned); cases.append((name, bytes)) }
        for (name, bytes) in cases {
            let copy = try RescueCopy(bytes, service: .neverLoaded), result = try copy.rescue()
            #expect(result.status == 0, "\(name): \(result.err)"); #expect(try copy.hosts.bytes == HostsText.clean(bytes), "\(name)")
        }
    }

    /// 500 random files built from Holdfast's own text and awkward bytes. Split so the parts run at the same time.
    @Test(arguments: 0..<10) func R108_randomFilesMatchEditor(_ part: Int) throws {
        var random = SeededRandom(seed: UInt64(1080 + part))
        let pieces: [Data] = ["# BEGIN HOLDFAST", "# END HOLDFAST", "0.0.0.0 x.com # holdfast", ":: x.com # holdfast", "# holdfast", "#holdfast",
                              "\n", "\n", "\n", "\n", "\r\n", "\r", " ", "\t", "127.0.0.1 localhost", "10.0.0.5 nas # mine"].map { Data($0.utf8) }
            + [Data([0]), Data([0xFF, 0xFE]), Data([0xC3])]
        for _ in 0..<50 {
            var bytes = Data()
            for _ in 0..<Int.random(in: 0...40, using: &random) { bytes.append(pieces.randomElement(using: &random)!) }
            let copy = try RescueCopy(bytes, service: .neverLoaded), result = try copy.rescue()
            #expect(try result.status == 0 && copy.hosts.bytes == HostsText.clean(bytes), "\(bytes.base64EncodedString()) \(result.err)")
        }
    }

    @Test func R108_worksWithNothingElse() throws {
        let good = try HostsCopy(HostsText.apply(sites, to: Data(Fixtures.macOS.utf8))).bytes
        let records: [Data?] = [nil, Data(), Data("{\"sites\":[\"x.c".utf8), Data((0..<500).map { UInt8($0 * 37 % 256) })]
        for record in records {
            let copy = try RescueCopy(good, service: .neverLoaded)
            if let record { try record.write(to: copy.data("state.json")) } else { try FileManager.default.removeItem(at: copy.folder.appending(path: "data")) }
            let result = try copy.rescue()
            #expect(result.status == 0); #expect(result.out == done); #expect(try copy.hosts.bytes == Data(Fixtures.macOS.utf8))
        }
    }

    @Test func R108_stopsServiceFirst() throws {
        let bytes = HostsText.apply(sites, to: Data(Fixtures.macOS.utf8))
        for service in [RescueCopy.Service.stops, .stopsAfterAWhile, .neverStops] {
            let copy = try RescueCopy(bytes, service: service), result = try copy.rescue()
            let first = copy.log.split(separator: "\n").first!.split(separator: " ")
            #expect(first[0] == "bootout")
            let original = try HostsCopy(bytes), sum = try run("/bin/sh", ["-c", "/usr/bin/cksum < '\(original.path)' | /usr/bin/tr -d ' '"]).out
            #expect(first[1] + "\n" == sum, "The hosts file changed before the service was stopped")
            #expect(try copy.hosts.bytes == Data(Fixtures.macOS.utf8))
            #expect(result.status == (service == .neverStops ? 1 : 0))
            #expect(result.err == (service == .neverStops ? "The service did not stop, so blocking may come back. Restart the Mac, then run this again.\n" : ""))
        }
    }

    @Test func R108_deletesBlockKeepsList() throws {
        let copy = try RescueCopy(HostsText.apply(sites, to: Data(Fixtures.macOS.utf8)))
        for name in ["state.json", "current.json", "list.json", "state.json.tmp", "current.json.tmp"] { try Data(name.utf8).write(to: copy.data(name)) }
        try Data("old".utf8).write(to: URL(filePath: copy.hosts.path + ".holdfast-tmp"))
        #expect(try copy.rescue().status == 0)
        #expect(try FileManager.default.contentsOfDirectory(atPath: copy.data("").path) == ["list.json"])
        #expect(try Data(contentsOf: copy.data("list.json")) == Data("list.json".utf8))
        #expect(try !copy.hosts.names.contains("hosts.holdfast-tmp"))
        // The service is loaded again only after the record is gone.
        let last = copy.log.split(separator: "\n").last!
        #expect(last.hasPrefix("bootstrap ")); #expect(!last.contains("state.json"))
    }

    @Test func R108_foldersInTheWay() throws {
        let copy = try RescueCopy(HostsText.apply(sites, to: Data(Fixtures.macOS.utf8)))
        for path in [copy.hosts.path + ".holdfast-tmp", copy.data("state.json").path, copy.data("current.json.tmp").path] {
            try FileManager.default.createDirectory(atPath: path + "/inside", withIntermediateDirectories: true)
        }
        #expect(try copy.rescue().status == 0); #expect(try copy.hosts.bytes == Data(Fixtures.macOS.utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: copy.data("").path) == []); #expect(try !copy.hosts.names.contains("hosts.holdfast-tmp"))
    }

    /// Review 3, L9: the search and the cleaning agree on what may follow the tag.
    @Test func R108_oddBlanksAfterTheTag() throws {
        for (blank, isOurs) in [(" ", true), ("\t", true), ("\r", true), ("\u{0C}", false), ("\u{0B}", false)] {
            let bytes = Data(("0.0.0.0 x.com # holdfast" + blank + "\n" + Fixtures.u1).utf8), copy = try RescueCopy(bytes), result = try copy.rescue()
            #expect(result.status == 0, "\(blank.debugDescription)"); #expect(try copy.hosts.bytes == HostsText.clean(bytes)); #expect(try (copy.hosts.bytes == Data(Fixtures.u1.utf8)) == isOurs)
        }
    }

    @Test func R108_secondRunIsHarmless() throws {
        let copy = try RescueCopy(HostsText.apply(sites, to: Data(Fixtures.macOS.utf8)))
        #expect(try copy.rescue().out == done)
        let again = try copy.rescue()
        #expect(again.status == 0); #expect(again.out == nothing); #expect(try copy.hosts.bytes == Data(Fixtures.macOS.utf8))
    }

    @Test func R108_opensALockedFile() throws {
        let copy = try RescueCopy(HostsText.apply(sites, to: Data(Fixtures.macOS.utf8)))
        #expect(chflags(copy.hosts.path, UInt32(UF_IMMUTABLE)) == 0); defer { chflags(copy.hosts.path, 0) }
        #expect(try copy.rescue().status == 0); #expect(try copy.hosts.bytes == Data(Fixtures.macOS.utf8))
        var info = stat(); #expect(stat(copy.hosts.path, &info) == 0); #expect(info.st_flags & UInt32(UF_IMMUTABLE) != 0)
    }

    @Test func R108_keepsOwnerModeAndAttributes() throws {
        let copy = try RescueCopy(HostsText.apply(sites, to: Data(Fixtures.macOS.utf8)))
        try run("/usr/bin/xattr", ["-w", "test.holdfast", "kept", copy.hosts.path])
        try run("/bin/chmod", ["+a", "everyone allow read", copy.hosts.path])
        #expect(try copy.rescue().status == 0)
        #expect(try run("/usr/bin/xattr", ["-p", "test.holdfast", copy.hosts.path]).out == "kept\n")
        let listing = try run("/bin/ls", ["-le", copy.hosts.path]).out
        #expect(listing.hasPrefix("-rw-r--r--")); #expect(listing.contains("everyone allow read"))
    }

    @Test func R108_refusesLinks() throws {
        let copy = try RescueCopy(HostsText.apply(sites, to: Data(Fixtures.macOS.utf8))), target = copy.folder.appending(path: "target")
        try FileManager.default.moveItem(atPath: copy.hosts.path, toPath: target.path)
        try FileManager.default.createSymbolicLink(atPath: copy.hosts.path, withDestinationPath: target.path)
        try Data("x".utf8).write(to: copy.data("state.json"))
        let before = try Data(contentsOf: target), result = try copy.rescue()
        #expect(result.status == 1)
        #expect(result.err == "The block has been stopped, but /etc/hosts is not an ordinary file, so it was left alone. Check what it points to, then run this again.\n")
        #expect(try Data(contentsOf: target) == before); #expect(!copy.exists("state.json"))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: copy.hosts.path) == target.path)
    }

    @Test func R108_needsSudo() throws {
        let result = try run("/bin/sh", [RescueCopy.shipped.path])
        #expect(result.status == 1); #expect(result.out.isEmpty)
        #expect(result.err == "This needs your administrator password. Run: sudo /usr/local/libexec/holdfast/rescue.sh\n")
    }

    @Test func R108_reportsLeftovers() throws {
        let own = Fixtures.clean.first { $0.name == "C8" }!.bytes
        let copy = try RescueCopy(HostsText.apply(sites, to: own)), out = try copy.rescue().out
        #expect(out == done + "These lines are still in your hosts file and stop sites from opening. Holdfast left them because they look like yours:\n0.0.0.0 reddit.com\n")
        let many = try RescueCopy(Fixtures.clean.last!.bytes).rescue().out.split(separator: "\n")
        #expect(many.count == 23); #expect(many.last == "and 19980 more")
        #expect(try !RescueCopy(Data(Fixtures.macOS.utf8)).rescue().out.contains("still in your hosts file"))
    }

    @Test(arguments: ["awk", "sed"]) func R108_neverSaysCleanWhenNot(_ tool: String) throws {
        let bytes = HostsText.apply(sites, to: Data(Fixtures.macOS.utf8))
        for broken in ["/usr/bin/false", "/usr/bin/true", "/nowhere"] {
            let copy = try RescueCopy(bytes, tools: [tool: broken]), result = try copy.rescue()
            #expect(result.status == 1, "\(tool) \(broken)"); #expect(result.out.isEmpty)
            // Without awk it cannot tell which lines are Holdfast's, so it touches nothing. Without sed it can still switch them off.
            if tool == "awk" { #expect(try copy.hosts.bytes == bytes); #expect(result.err.contains("The hosts file could not be changed, so sites may still be blocked.")) }
            else { #expect(try HostsText.clean(copy.hosts.bytes) == Data(Fixtures.macOS.utf8)); #expect(result.err.contains("switched off")); #expect(try copy.hosts.bytes.count == bytes.count) }
            #expect(try !copy.hosts.names.contains("hosts.holdfast-tmp"))
        }
    }

    @Test func R108_testCopyIsTheShippedScript() throws {
        let copy = try RescueCopy(Data())
        let shipped = try String(contentsOf: RescueCopy.shipped, encoding: .utf8).components(separatedBy: "\n")
        let tested = try String(contentsOfFile: copy.script, encoding: .utf8).components(separatedBy: "\n")
        let from = shipped.firstIndex { $0.hasPrefix("# --- Paths.") }!, to = shipped.firstIndex(of: "# --- End of paths.")!
        #expect(shipped.count == tested.count)
        for (index, line) in shipped.enumerated() where line != tested[index] {
            #expect(from < index && index < to); #expect(copy.changedLines[line] == tested[index])
        }
        #expect(copy.changedLines.keys.allSatisfy(shipped.contains))
        // No argument or setting from outside can change a path.
        let code = shipped.filter { !$0.hasPrefix("#") }.joined(separator: "\n")
        for word in ["$@", "$*", "getopts", "${HOSTS:", "${DATA:", "eval ", ". /", "source "] { #expect(!code.contains(word), "\(word)") }
    }

    @Test func R108_noUnsafeShell() throws {
        #expect(try run("/bin/sh", ["-n", RescueCopy.shipped.path]).status == 0)
        let lines = try String(contentsOf: RescueCopy.shipped, encoding: .utf8).components(separatedBy: "\n").filter { !$0.hasPrefix("#") }
        let tools = ["id", "tr", "grep", "stat", "chflags", "rm", "cp", "mv", "head", "sleep", "sed", "awk", "launchctl", "killall", "cat", "ls"]
        for line in lines {
            for tool in tools {
                // A tool's bare name at the start of a command, without its full path.
                for before in ["", "| ", "; ", "&& ", "$(", "if ", "do ", "then "] where line.trimmingCharacters(in: .whitespaces).hasPrefix(before + tool + " ") {
                    Issue.record("\(tool) without its full path: \(line)")
                }
                if line.contains("| \(tool) ") || line.contains("$(\(tool) ") || line.contains("; \(tool) ") { Issue.record("\(tool) without its full path: \(line)") }
            }
            if line.contains("/bin/rm") {
                // Whole folders only at Holdfast's own fixed names, in case one is in the way (review 1, L3).
                let deep = ["/bin/rm -rf \"$TMP\"", "/bin/rm -rf \"$TMP\" \"$DATA/state.json\" \"$DATA/state.json.tmp\" \"$DATA/current.json\" \"$DATA/current.json.tmp\""]
                #expect(!line.contains("*") && (!line.contains("-r") || deep.contains(line.trimmingCharacters(in: .whitespaces))), "\(line)")
                #expect(line.components(separatedBy: "\"").enumerated().allSatisfy { $0.offset % 2 == 1 || !$0.element.contains("$") }, "\(line)")
            }
        }
    }

    @Test func R108_neverTouchesBrowsers() throws {
        let text = try String(contentsOf: RescueCopy.shipped, encoding: .utf8)
        for word in ["Brave", "Safari", "Chrome", "Firefox", "/usr/bin/open", "\nopen ", "; open "] { #expect(!text.contains(word)) }
        #expect(text.components(separatedBy: "\"$LAUNCHCTL\"").dropFirst().allSatisfy { $0.contains("$LABEL\"") || $0.contains("$PLIST\"") })
    }
}
