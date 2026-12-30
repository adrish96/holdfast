import AppKit
import Foundation
import Testing
@testable import HoldfastClient
@testable import HoldfastCore
@testable import holdfastd

/// A scratch folder that looks like the parts of a Mac that the installer touches. The shipped scripts run on it with only
/// their block of paths replaced.
final class PretendDisk {
    let root: URL, stage: URL
    var base: String { root.path }
    static let lib = "/usr/local/libexec/holdfast", data = "/Library/Application Support/Holdfast", plist = "/Library/LaunchDaemons/local.holdfast.daemon.plist"

    init() throws {
        let folder = try scratchFolder(); root = folder.appending(path: "disk"); stage = folder.appending(path: "stage")
        for path in ["/usr/local", "/Library/LaunchDaemons", "/Library/Application Support", "/private/etc", "/private/var/run", "/home", "/Library/Google/Chrome/NativeMessagingHosts", "/Library/LaunchAgents", "/Applications"] {
            try FileManager.default.createDirectory(atPath: root.path + path, withIntermediateDirectories: true)
        }
        try run("/bin/chmod", ["-R", "755", root.path]); chmod(root.path + "/Applications", 0o775) // As on a real Mac.
        try (Fixtures.macOS + Fixtures.u2).write(toFile: root.path + "/private/etc/hosts", atomically: false, encoding: .utf8)
        try Data().write(to: URL(filePath: root.path + "/Library/LaunchDaemons/other.plist"))
        try Data().write(to: URL(filePath: root.path + "/Library/Google/Chrome/NativeMessagingHosts/com.example.other.json"))
        // Stands in for launchctl. "loaded" exists while the service is loaded.
        try """
            #!/bin/sh
            case "$1 $2" in *gui/*) echo "$1" >> "\(root.path)/../app-jobs"; exit 0 ;; esac
            case "$1" in
              print) [ -f "\(root.path)/../loaded" ] && echo "	state = running" ;;
              kickstart) [ -f "\(root.path)/../loaded" ] && [ ! -f "\(root.path)/../refuse" ] && cat "\(root.path)/usr/local/libexec/holdfast/trust.json" > "\(root.path)/../service-trust" ;;
              bootout) rm -f "\(root.path)/../loaded"; [ -f "\(root.path)/../start-a-block" ] && cp "\(root.path)/../start-a-block" "\(root.path)\(Self.data)/state.json"; true ;;
              bootstrap) [ ! -f "\(root.path)/../refuse" ] && : > "\(root.path)/../loaded" ;;
            esac
            """.write(to: folder.appending(path: "launchctl"), atomically: true, encoding: .utf8)
        // Runs after every step of the installer. Fails or kills it when the counter reaches zero.
        try """
            #!/bin/sh
            echo "$1" >> "\(folder.path)/steps"
            [ -f "\(folder.path)/stop-at" ] || exit 0
            n=$(cat "\(folder.path)/stop-at"); echo $((n - 1)) > "\(folder.path)/stop-at"
            [ "$n" = 0 ] || exit 0
            [ -f "\(folder.path)/kill" ] && kill -9 "$PPID"
            exit 1
            """.write(to: folder.appending(path: "after"), atomically: true, encoding: .utf8)
        try "#!/bin/sh\nshift\nexec \"$@\"\n".write(to: folder.appending(path: "asuser"), atomically: true, encoding: .utf8)
        for name in ["launchctl", "after", "asuser"] { try run("/bin/chmod", ["+x", folder.appending(path: name).path]) }
        // Staged once, then copied for each test.
        for ending in ["", ".txt"] { #expect(clonefile(Self.staged.path + ending, stage.path + ending, 0) == 0) }
    }

    private static let staged: URL = {
        let stage = try! scratchFolder().appending(path: "stage")
        #expect(try! run("/bin/sh", ["-c", "cd '\(Project.root.path)' && scripts/stage.sh .build/signed/release '\(stage.path)'"]).status == 0)
        return stage
    }()

    var folder: URL { root.deletingLastPathComponent() }
    func has(_ path: String) -> Bool { FileManager.default.fileExists(atPath: base + path) }
    func text(_ path: String) -> String { (try? String(contentsOfFile: base + path, encoding: .utf8)) ?? "(none)" }
    func write(_ path: String, _ text: String) throws { try Data(text.utf8).write(to: URL(filePath: base + path)) }
    var isLoaded: Bool { FileManager.default.fileExists(atPath: folder.appending(path: "loaded").path) }

    static let replaced: [String: [String: String]] = [
        "install.sh": ["ROOT=": "ROOT", "OWNER=0:0": "OWNER", "NEED_UID=0": "UID", "LAUNCHCTL=/bin/launchctl": "LAUNCHCTL", "AFTER=/usr/bin/true": "AFTER"],
        "uninstall.sh": ["ROOT=": "ROOT", "NEED_UID=0": "UID", "LAUNCHCTL=/bin/launchctl": "LAUNCHCTL", "AS_USER=\"/usr/bin/sudo -n -H -u\"": "AS_USER", "USER_HOME=": "HOME"],
    ]
    /// A change to the installer before it runs, to cut it short in a place that has no step.
    final class Change { var words = "", to = "" }
    let change = Change()
    private func script(_ name: String, from path: String) throws -> String {
        let values = ["ROOT": "ROOT='\(base)'", "OWNER": "OWNER=\(getuid()):\(getgid())", "UID": "NEED_UID=\(getuid())", "LAUNCHCTL": "LAUNCHCTL='\(folder.path)/launchctl'",
                      "AFTER": "AFTER='\(folder.path)/after'", "AS_USER": "AS_USER='\(folder.path)/asuser'", "HOME": "USER_HOME='\(base)/home'"]
        let lines = try String(contentsOfFile: path, encoding: .utf8).components(separatedBy: "\n"), rows = Self.replaced[name]!
        #expect(rows.keys.allSatisfy(lines.contains))
        let end = lines.firstIndex(of: "# --- End of paths.")!
        let copy = folder.appending(path: name).path
        try lines.enumerated().map { $0.offset < end ? rows[$0.element].map { values[$0]! } ?? $0.element : $0.element }.map { change.words.isEmpty ? $0 : $0.replacingOccurrences(of: change.words, with: change.to) }.joined(separator: "\n").write(toFile: copy, atomically: true, encoding: .utf8)
        return copy
    }

    func install(hash: String? = nil) throws -> Output {
        let sum = try hash ?? String(run("/sbin/sha256sum", [stage.path + ".txt"]).out.prefix(64))
        return try run("/bin/sh", [script("install.sh", from: Project.root.path + "/scripts/install.sh"), stage.path, sum], environment: ["SUDO_UID": "\(getuid())"])
    }
    func uninstall() throws -> Output { try run("/bin/sh", [script("uninstall.sh", from: Project.root.path + "/scripts/uninstall.sh")]) }

    /// Every file and folder with its mode and contents, except the test's own.
    var listing: [String] {
        get throws { try run("/bin/sh", ["-c", "cd '\(base)' && find . -exec stat -f '%Sp %N' {} \\; | sort -k2; find . -type f -exec cksum {} \\; | sort -k3"]).out.components(separatedBy: "\n") }
    }
    /// Makes the staged files differ from the installed ones, as a newer build would.
    func newerBuild() throws {
        let sandbox = stage.path + "\(Self.lib)/holdfastd.sb"
        try (String(contentsOfFile: sandbox, encoding: .utf8) + "; newer\n").write(toFile: sandbox, atomically: false, encoding: .utf8)
        #expect(try run("/usr/bin/codesign", ["-f", "-s", "-", "--options", "runtime", "-i", "local.holdfast.newer", stage.path + "/usr/local/bin/holdfast"]).status == 0)
        let list = try String(contentsOfFile: stage.path + ".txt", encoding: .utf8).split(separator: "\n").map { line -> String in
            let parts = line.split(separator: " ", maxSplits: 3).map(String.init)
            return try ([String(run("/sbin/sha256sum", [stage.path + parts[3]]).out.prefix(64))] + parts[1...]).joined(separator: " ")
        }
        try (list.joined(separator: "\n") + "\n").write(toFile: stage.path + ".txt", atomically: true, encoding: .utf8)
    }
    /// Turns the staged files into those of the version before the icon.
    func withoutIcon() throws {
        let app = stage.path + "\(Self.lib)/Holdfast.app", support = stage.path + "/Library/Application Support/Holdfast/Extension"
        try FileManager.default.removeItem(atPath: app + "/Contents/Resources"); for size in [16, 32, 48, 128] { try FileManager.default.removeItem(atPath: support + "/icon-\(size).png") }
        #expect(try run("/usr/bin/codesign", ["-f", "-s", "-", "--options", "runtime", "-i", "local.holdfast.app", app]).status == 0)
        let list = try String(contentsOfFile: stage.path + ".txt", encoding: .utf8).split(separator: "\n").filter { !$0.contains("/icon-") && !$0.hasSuffix(".icns") }.map { line -> String in
            let parts = line.split(separator: " ", maxSplits: 3).map(String.init)
            return try ([String(run("/sbin/sha256sum", [stage.path + parts[3]]).out.prefix(64))] + parts[1...]).joined(separator: " ")
        }
        try (list.joined(separator: "\n") + "\n").write(toFile: stage.path + ".txt", atomically: true, encoding: .utf8)
    }
    static let installedApp = "/Applications/Holdfast.app"
}

private let installed = "Holdfast is installed. To start: holdfast start --for 50m\n"

@Suite struct Installing {
    @Test func R111_stagedInstall() throws {
        let disk = try PretendDisk(), before = try disk.listing, result = try disk.install()
        #expect(result == Output(status: 0, out: installed, err: ""))
        let new = try Set(disk.listing).subtracting(before).filter { $0.hasPrefix("-") || $0.hasPrefix("d") || $0.hasPrefix("l") }
        let support = "./Library/Application Support/Holdfast"
        let extra = Set(["manifest.json", "worker-0.3.0.js", "core.js", "hop.html", "popup.html", "popup.css", "popup.js", "icon-16.png", "icon-32.png", "icon-48.png", "icon-128.png"].map { "-rw-r--r-- \(support)/Extension/\($0)" }
            + ["blocked.html", "blocked.css", "blocked.js"].map { "-rw-r--r-- \(support)/page/\($0)" }
            + ["drwxr-xr-x \(support)/Extension", "drwxr-xr-x \(support)/page", "-rwxr-xr-x ./usr/local/libexec/holdfast/holdfast-bridge",
               "-rw-r--r-- ./Library/Google/Chrome/NativeMessagingHosts/local.holdfast.bridge.json", "-rw-r--r-- ./Library/LaunchAgents/local.holdfast.app.plist",
               "lrwxr-xr-x ./Applications/Holdfast.app", "drwxr-xr-x ./usr/local/libexec/holdfast/Holdfast.app", "drwxr-xr-x ./usr/local/libexec/holdfast/Holdfast.app/Contents", "drwxr-xr-x ./usr/local/libexec/holdfast/Holdfast.app/Contents/MacOS",
               "drwxr-xr-x ./usr/local/libexec/holdfast/Holdfast.app/Contents/_CodeSignature", "-rw-r--r-- ./usr/local/libexec/holdfast/Holdfast.app/Contents/_CodeSignature/CodeResources",
               "drwxr-xr-x ./usr/local/libexec/holdfast/Holdfast.app/Contents/Resources", "-rw-r--r-- ./usr/local/libexec/holdfast/Holdfast.app/Contents/Resources/Holdfast.icns", "-rw-r--r-- ./usr/local/libexec/holdfast/Holdfast.app/Contents/Info.plist", "-rwxr-xr-x ./usr/local/libexec/holdfast/Holdfast.app/Contents/MacOS/Holdfast"])
        #expect(extra.isSubset(of: new))
        #expect(new.subtracting(extra) == ["-rwxr-xr-x ./usr/local/bin/holdfast", "-rwxr-xr-x ./usr/local/libexec/holdfast/holdfastd", "-rwxr-xr-x ./usr/local/libexec/holdfast/rescue.sh",
                        "-rwxr-xr-x ./usr/local/libexec/holdfast/uninstall.sh", "-rw-r--r-- ./usr/local/libexec/holdfast/holdfastd.sb",
                        "-rw-r--r-- ./usr/local/libexec/holdfast/trust.json", "-rw-r--r-- ./usr/local/libexec/holdfast/created.txt",
                        "-rw-r--r-- ./usr/local/libexec/holdfast/installed.txt", "-rw-r--r-- ./Library/LaunchDaemons/local.holdfast.daemon.plist",
                        "drwxr-xr-x ./usr/local/bin", "drwxr-xr-x ./usr/local/libexec", "drwxr-xr-x ./usr/local/libexec/holdfast", "drwxr-xr-x ./Library/Application Support/Holdfast"])
        #expect(disk.isLoaded)
        let hash = try TestJob.hash(disk.base + "/usr/local/bin/holdfast")
        let appHash = try TestJob.hash(disk.base + PretendDisk.lib + "/Holdfast.app"); #expect(try run("/usr/bin/codesign", ["--verify", "--strict", disk.base + PretendDisk.lib + "/Holdfast.app"]).status == 0)
        #expect(disk.text(PretendDisk.lib + "/trust.json") == "{\"uid\":\(getuid()),\"hashes\":[\"\(hash)\",\"\(appHash)\"]}\n")
        #expect(try String(contentsOf: disk.folder.appending(path: "app-jobs"), encoding: .utf8) == "bootout\nbootstrap\n")
        #expect(disk.text(PretendDisk.lib + "/created.txt") == "/usr/local/bin\n/usr/local/libexec\n/usr/local/libexec/holdfast\n/usr/local/libexec/holdfast/Holdfast.app\n/usr/local/libexec/holdfast/Holdfast.app/Contents\n/usr/local/libexec/holdfast/Holdfast.app/Contents/MacOS\n/usr/local/libexec/holdfast/Holdfast.app/Contents/_CodeSignature\n/usr/local/libexec/holdfast/Holdfast.app/Contents/Resources\n/Library/Application Support/Holdfast\n/Library/Application Support/Holdfast/page\n/Library/Application Support/Holdfast/Extension\n")
        // The helper is never one of the programs that may call the service (P12).
        #expect(try !disk.text(PretendDisk.lib + "/trust.json").contains(TestJob.hash(disk.base + PretendDisk.lib + "/holdfast-bridge")))
        // What was installed is the shipped product, still signed.
        #expect(try run("/usr/bin/codesign", ["--verify", "--strict", disk.base + "/usr/local/bin/holdfast"]).status == 0)
        #expect(try run("/usr/bin/plutil", ["-lint", disk.base + PretendDisk.plist]).status == 0)
    }

    @Test func R111_reinstallKeepsList() throws {
        let disk = try PretendDisk(); #expect(try disk.install().status == 0)
        try disk.write(PretendDisk.data + "/list.json", #"["example.com"]"#)
        let old = disk.text(PretendDisk.lib + "/trust.json"), created = disk.text(PretendDisk.lib + "/created.txt")
        // A file that only the old version had.
        try disk.write(PretendDisk.lib + "/oldfile", "x"); try disk.write(PretendDisk.lib + "/installed.txt", disk.text(PretendDisk.lib + "/installed.txt") + "\(PretendDisk.lib)/oldfile\n")
        try disk.newerBuild(); #expect(try disk.install().out == installed)
        #expect(disk.text(PretendDisk.data + "/list.json") == #"["example.com"]"#); #expect(!disk.has(PretendDisk.lib + "/oldfile"))
        #expect(disk.text(PretendDisk.lib + "/trust.json") != old); #expect(disk.text(PretendDisk.lib + "/created.txt") == created)
        #expect(disk.text(PretendDisk.lib + "/holdfastd.sb").hasSuffix("; newer\n"))
    }

    @Test(arguments: ["link", "group", "others", "access list", "owner"])
    func R111_refusesUnsafeParents(_ problem: String) throws {
        for folder in ["/usr/local", "/usr/local/bin", "/Library/LaunchDaemons"] {
            let disk = try PretendDisk(), path = disk.base + folder
            try FileManager.default.createDirectory(atPath: disk.base + "/usr/local/bin", withIntermediateDirectories: true); chmod(disk.base + "/usr/local/bin", 0o755)
            switch problem {
            case "link": try FileManager.default.moveItem(atPath: path, toPath: path + "2"); try FileManager.default.createSymbolicLink(atPath: path, withDestinationPath: path + "2")
            case "group": chmod(path, 0o775)
            case "others": chmod(path, 0o757)
            case "access list": #expect(try run("/bin/chmod", ["+a", "everyone allow add_file", path]).status == 0)
            default: if folder != "/usr/local" { continue }  // Another owner needs administrator rights to set up. See the check below.
            }
            if problem == "owner" {
                // The same check, asked for an owner that these folders do not have.
                let script = try String(contentsOf: Project.root.appending(path: "scripts/install.sh"), encoding: .utf8)
                #expect(script.contains("[ \"$(/usr/bin/stat -f %u \"$ROOT$1\")\" = \"${OWNER%%:*}\" ] || fail")); continue
            }
            let before = try disk.listing, result = try disk.install()
            #expect(result.status == 1, "\(problem) \(folder)"); #expect(result.err.contains(folder)); #expect(try disk.listing == before); #expect(!disk.isLoaded)
        }
    }

    @Test func R111_changedFileRefused() throws {
        for change in ["file", "list", "link", "path"] {
            let disk = try PretendDisk(), before = try disk.listing
            let good = try String(run("/sbin/sha256sum", [disk.stage.path + ".txt"]).out.prefix(64)), script = disk.stage.path + PretendDisk.lib + "/rescue.sh"
            var hash: String? = good
            switch change {
            case "file": try "#!/bin/sh\necho mine\n".write(toFile: script, atomically: false, encoding: .utf8)
            case "list": try (String(contentsOfFile: disk.stage.path + ".txt", encoding: .utf8) + "\n").write(toFile: disk.stage.path + ".txt", atomically: true, encoding: .utf8)
            case "link": try FileManager.default.removeItem(atPath: script); try FileManager.default.createSymbolicLink(atPath: script, withDestinationPath: "/bin/ls")
            default:
                let list = try String(contentsOfFile: disk.stage.path + ".txt", encoding: .utf8).replacingOccurrences(of: "/usr/local/bin/holdfast", with: "/usr/local/bin/../../../etc/x")
                try list.write(toFile: disk.stage.path + ".txt", atomically: true, encoding: .utf8); hash = nil
            }
            let result = try disk.install(hash: hash)
            #expect(result.status == 1, "\(change)"); #expect(result.err.hasPrefix("Nothing was installed.")); #expect(try disk.listing == before, "\(change)")
        }
    }

    @Test func R111_weakProgramRefused() throws {
        let disk = try PretendDisk(), before = try disk.listing
        #expect(try run("/usr/bin/codesign", ["-f", "-s", "-", disk.stage.path + "/usr/local/bin/holdfast"]).status == 0)
        let list = try String(contentsOfFile: disk.stage.path + ".txt", encoding: .utf8).split(separator: "\n").map { line -> String in
            line.hasSuffix("/bin/holdfast") ? try String(run("/sbin/sha256sum", [disk.stage.path + "/usr/local/bin/holdfast"]).out.prefix(64)) + line.dropFirst(64) : String(line)
        }
        try (list.joined(separator: "\n") + "\n").write(toFile: disk.stage.path + ".txt", atomically: true, encoding: .utf8)
        #expect(try disk.install().err.contains("not protected as it should be")); #expect(try disk.listing == before)
    }

    static let steps = 37
    /// Stops the installer after each of its steps, by a failure and by a kill, over nothing and over an older version.
    @Test(arguments: 0..<steps) func R111_stoppedAnywhere(_ stopAt: Int) throws {
        for (overOld, kill) in [(false, false), (true, false), (false, true), (true, true)] {
            let disk = try PretendDisk(), label = "step \(stopAt), \(overOld ? "over an old version" : "first install"), \(kill ? "killed" : "failed")"
            if overOld { #expect(try disk.install().status == 0); try disk.write(PretendDisk.data + "/list.json", "[]"); try disk.newerBuild() }
            let before = try disk.listing
            try "\(stopAt)".write(to: disk.folder.appending(path: "stop-at"), atomically: true, encoding: .utf8)
            if kill { try Data().write(to: disk.folder.appending(path: "kill")) }
            let result = try disk.install()
            #expect(result.status != 0, "\(label)"); #expect(!result.out.contains("installed"), "\(label)")
            if !kill { #expect(try disk.listing == before, "\(label)"); #expect(disk.isLoaded == overOld, "\(label)") }
            if overOld { #expect(try run("/bin/sh", ["-n", disk.base + PretendDisk.lib + "/rescue.sh"]).status == 0, "\(label)") }
            try FileManager.default.removeItem(at: disk.folder.appending(path: "stop-at"))
            #expect(try disk.install() == Output(status: 0, out: installed, err: ""), "\(label)"); #expect(disk.isLoaded)
            #expect(try !disk.listing.contains { $0.contains("holdfast.old") || $0.contains("holdfast.new") || $0.contains("holdfast-new") }, "\(label)")
            #expect(disk.text("/private/etc/hosts") == Fixtures.macOS + Fixtures.u2)
        }
    }
    @Test func R111_everyStepIsCovered() throws {
        let disk = try PretendDisk(); #expect(try disk.install().status == 0)
        #expect(try String(contentsOf: disk.folder.appending(path: "steps"), encoding: .utf8).split(separator: "\n").count == Self.steps)
    }

    /// Anyone who can write to a parent folder could plant a pretend "old version". It must not be put in place.
    @Test func R111_plantedOldVersionIgnored() throws {
        let disk = try PretendDisk(), old = disk.base + PretendDisk.lib + ".old"
        try FileManager.default.createDirectory(atPath: old + "/files/usr/local/bin", withIntermediateDirectories: true)
        try "echo planted".write(toFile: old + "/files/usr/local/bin/holdfast", atomically: true, encoding: .utf8)
        try "x 755 /usr/local/bin/holdfast\n".write(toFile: old + "/new-files", atomically: true, encoding: .utf8); try "".write(toFile: old + "/complete", atomically: true, encoding: .utf8)
        chmod(disk.base + "/usr/local/libexec", 0o777)
        #expect(try disk.install().status == 1); #expect(!disk.has("/usr/local/bin/holdfast"))
    }

    /// Review 2, M1: an install that was killed at the last moment, then a block, then "make install".
    @Test func R111_leftoversDuringABlock() throws {
        for hasFiles in [true, false] {
            let disk = try PretendDisk(); #expect(try disk.install().status == 0)
            let old = disk.base + PretendDisk.lib + ".old"; try FileManager.default.createDirectory(atPath: old + "/files", withIntermediateDirectories: true)
            if hasFiles { try disk.text(PretendDisk.lib + "/installed.txt").split(separator: "\n").map { "x 644 \($0)\n" }.joined().write(toFile: old + "/new-files", atomically: true, encoding: .utf8) }
            try "".write(toFile: old + "/complete", atomically: true, encoding: .utf8)
            try disk.write(PretendDisk.data + "/state.json", "{}")
            let before = try disk.listing; #expect(try disk.install().status == 1)
            #expect(try disk.listing.filter { !$0.contains("holdfast-install") } == before); #expect(disk.isLoaded)
            // The same with a healthy block: the update goes through, and nothing it needs is deleted on the way.
            let block = try startBlock(disk); #expect(try disk.install().out.hasPrefix("Holdfast is updated.")); #expect(try self.block(disk) == block); #expect(disk.has("/usr/local/bin/holdfast"))
            #expect(try run("/bin/sh", ["-n", disk.base + PretendDisk.lib + "/rescue.sh"]).status == 0)
        }
    }

    /// Review 3, M1: every administrator can write to /Applications. Whatever waits there is never followed, written into or deleted.
    @Test func R111_plantedApp() throws {
        for kind in ["link", "folder", "other link"] {
            let disk = try PretendDisk(), trap = disk.folder.appending(path: "trap"), app = disk.base + "/Applications/Holdfast.app"
            try FileManager.default.createDirectory(at: trap.appending(path: "Contents/MacOS"), withIntermediateDirectories: true); try "mine".write(to: trap.appending(path: "Contents/MacOS/Holdfast"), atomically: true, encoding: .utf8)
            func plant() throws { if kind == "folder" { try FileManager.default.copyItem(atPath: trap.path, toPath: app) } else { try FileManager.default.createSymbolicLink(atPath: app, withDestinationPath: trap.path) } }
            if kind == "other link" { #expect(try disk.install().out == installed); try FileManager.default.removeItem(atPath: app) }
            try plant(); #expect(try disk.install().out == installed); #expect(try disk.uninstall().status == 0)
            #expect(try String(contentsOf: trap.appending(path: "Contents/MacOS/Holdfast"), encoding: .utf8) == "mine"); #expect(disk.has("/Applications/Holdfast.app/Contents/MacOS/Holdfast"), "\(kind): something in /Applications was deleted")
        }
        for name in ["install.sh", "uninstall.sh"] { // Nothing that deletes a whole folder may name /Applications.
            for line in try String(contentsOf: Project.root.appending(path: "scripts/\(name)"), encoding: .utf8).components(separatedBy: "\n") where line.contains("rm -rf") { #expect(!line.contains("Applications") && !line.contains("LINK") && !line.contains("$link")) }
        }
    }

    /// Review 3, L6: during a block, another account's install must not take over the emergency exit.
    @Test func R402_otherAccountHasToWait() throws {
        let disk = try PretendDisk(); #expect(try disk.install().status == 0); _ = try startBlock(disk); try disk.newerBuild()
        try disk.write(PretendDisk.lib + "/trust.json", disk.text(PretendDisk.lib + "/trust.json").replacingOccurrences(of: "\"uid\":\(getuid())", with: "\"uid\":777"))
        let before = try disk.listing, result = try disk.install(); #expect(result.status == 1); #expect(result.err.contains("for another account until")); #expect(try disk.listing == before)
    }

    /// Review 3, L5: a killed install, then one that fails early. The service must be there afterwards.
    @Test func R111_killedThenFailedInstall() throws {
        for inBlock in [false, true] {
            let disk = try PretendDisk(); #expect(try disk.install().status == 0); let block = try inBlock ? startBlock(disk) : []; try disk.newerBuild(); let stop = disk.folder.appending(path: "stop-at"), kill = disk.folder.appending(path: "kill")
            try "20".write(to: stop, atomically: true, encoding: .utf8); try Data().write(to: kill); #expect(try disk.install().status != 0)
            try "1".write(to: stop, atomically: true, encoding: .utf8); try FileManager.default.removeItem(at: kill); #expect(try disk.install().status == 1); #expect(disk.isLoaded, "nothing started the service again")
            if inBlock { #expect(try self.block(disk) == block); #expect(try String(contentsOf: disk.folder.appending(path: "service-trust"), encoding: .utf8) == disk.text(PretendDisk.lib + "/trust.json")) }
        }
    }

    /// The installer names a rescue script that exists.
    @Test func R111_linesWithoutHoldfast() throws {
        let disk = try PretendDisk(); try disk.write("/private/etc/hosts", String(decoding: HostsText.section(Site.defaults), as: UTF8.self))
        #expect(try disk.install().err == "A block has not been cleaned up yet. Nothing was installed. In the Holdfast folder, run: sudo /bin/sh scripts/rescue.sh\n")
    }

    /// Review 2, L2.
    @Test func R111_oneInstallAtATime() throws {
        let disk = try PretendDisk(), lock = disk.base + "/private/var/run/holdfast-install"
        try FileManager.default.createDirectory(atPath: lock, withIntermediateDirectories: false); try "\(getpid())\n".write(toFile: lock + "/pid", atomically: true, encoding: .utf8)
        #expect(try disk.install().err == "Nothing was installed. Another install is running.\n")
        try "99999999\n".write(toFile: lock + "/pid", atomically: true, encoding: .utf8); #expect(try disk.install().out == installed)
        #expect(!FileManager.default.fileExists(atPath: lock))
    }

    /// Review 2, M2: the script is read before the password question.
    @Test func R111_scriptReadBeforePassword() throws {
        let rule = try String(contentsOf: Project.root.appending(path: "Makefile"), encoding: .utf8).components(separatedBy: "\n").filter { $0.contains("sudo") && $0.contains("install.sh") }
        #expect(rule.count == 1); #expect(rule[0].contains("sudo /bin/sh -c \"$$(cat scripts/install.sh)\" install.sh "))
        let result = try run("/bin/sh", ["-c", "exec /bin/sh -c \"$(cat '\(Project.root.path)/scripts/install.sh')\" install.sh /tmp x"]); #expect(result.err == "In the Holdfast folder, run: make install\n")
    }

    /// Review 2, L3.
    @Test func R111_uninstallTakesLeftovers() throws {
        let disk = try PretendDisk(), before = try disk.listing; #expect(try disk.install().status == 0)
        for name in [".new", ".old"] { try FileManager.default.createDirectory(atPath: disk.base + PretendDisk.lib + name + "/files", withIntermediateDirectories: true) }
        try disk.write("/usr/local/bin/holdfast.holdfast-new", "x"); #expect(try disk.uninstall().status == 0); #expect(try disk.listing == before)
    }

    @Test func R111_serviceNotAccepted() throws {
        let disk = try PretendDisk(), before = try disk.listing; try Data().write(to: disk.folder.appending(path: "refuse"))
        #expect(try disk.install().err == "Nothing was installed. macOS did not accept the service. Restart the Mac, then run make install again.\n")
        #expect(try disk.listing == before)
    }

    @Test func R111_refusedDuringBlock() throws {
        let disk = try PretendDisk(); #expect(try disk.install().status == 0)
        let zone = TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: 1_800_000_000)), end = 1_800_000_000 - zone + 6 * 3600 + 49 * 60 + 1 // 14:49:01
        try disk.write(PretendDisk.data + "/state.json", "{}"); try disk.write(PretendDisk.data + "/current.json", "{\"end\":\(end),\"sites\":[\"x.com\"]}")
        // This block has no lines in the hosts file, so it is not a healthy one, and an update has to wait.
        let before = try disk.listing
        #expect(try disk.install() == Output(status: 1, out: "", err: "A block is running until 14:50. Nothing was installed. Run make install again after it ends.\n"))
        #expect(try disk.uninstall() == Output(status: 1, out: "", err: "A block is running until 14:50. Nothing was removed. If Holdfast is stuck, run: sudo /usr/local/libexec/holdfast/rescue.sh\n"))
        #expect(try disk.listing == before); #expect(disk.isLoaded)
    }

    /// A running block on the pretend disk, as the real service writes it: 15 minutes, with an exit wait.
    private func startBlock(_ disk: PretendDisk) throws -> [String] {
        let mac = try FakeMac(), clock = Clock(); mac.wall = clock.wall(); mac.continuous = clock.continuous(); mac.boot = clock.boot(); mac.launch()
        #expect(mac.service.start(seconds: 900).result == .ok); #expect(mac.service.requestExit().result == .ok)
        for name in ["state.json", "current.json"] { try disk.write(PretendDisk.data + "/" + name, String(decoding: mac.bytes(name)!, as: UTF8.self)) }
        try disk.write("/private/etc/hosts", mac.hosts)
        return try block(disk)
    }
    private func block(_ disk: PretendDisk) throws -> [String] { ["/private/etc/hosts", PretendDisk.data + "/state.json", PretendDisk.data + "/current.json", PretendDisk.data + "/list.json"].map(disk.text) }

    @Test func R402_updateInBlock() throws {
        let disk = try PretendDisk(); #expect(try disk.install().status == 0); try disk.write(PretendDisk.data + "/list.json", #"["x.com","reddit.com","linkedin.com"]"#)
        let block = try startBlock(disk), end = try JSONDecoder().decode(CurrentBlock.self, from: Data(disk.text(PretendDisk.data + "/current.json").utf8)).end
        try disk.newerBuild(); let result = try disk.install()
        #expect(result == Output(status: 0, out: "Holdfast is updated. The block continues until \(Wording.time(end)). Brave uses the new extension the next time you open it yourself.\n", err: ""))
        #expect(try self.block(disk) == block); #expect(disk.isLoaded); #expect(disk.text(PretendDisk.lib + "/holdfastd.sb").hasSuffix("; newer\n"))
        // The restarted service has the new list of callers, and it was never unloaded.
        #expect(try String(contentsOf: disk.folder.appending(path: "service-trust"), encoding: .utf8) == disk.text(PretendDisk.lib + "/trust.json"))
        #expect(try disk.uninstall().status == 1)
    }

    /// Stops the update after each step. The block, the service and a working rescue script are there every time.
    @Test(arguments: 0..<steps) func R402_interruptedUpdate(_ stopAt: Int) throws {
        for kill in [false, true] {
            let disk = try PretendDisk(), label = "step \(stopAt), \(kill ? "killed" : "failed")"; #expect(try disk.install().status == 0); let block = try startBlock(disk), before = try disk.listing
            try disk.newerBuild(); try "\(stopAt)".write(to: disk.folder.appending(path: "stop-at"), atomically: true, encoding: .utf8); if kill { try Data().write(to: disk.folder.appending(path: "kill")) }
            #expect(try disk.install().status != 0, "\(label)"); #expect(try self.block(disk) == block, "\(label)"); #expect(disk.isLoaded, "\(label): nothing would end the block")
            #expect(try run("/usr/bin/cmp", [disk.base + PretendDisk.lib + "/rescue.sh", Project.root.path + "/scripts/rescue.sh"]).status == 0, "\(label)")
            #expect(try run("/usr/bin/codesign", ["--verify", "--strict", disk.base + PretendDisk.lib + "/holdfastd"]).status == 0, "\(label)")
            if !kill { #expect(try disk.listing == before, "\(label)") }
            try FileManager.default.removeItem(at: disk.folder.appending(path: "stop-at")); #expect(try disk.install().out.hasPrefix("Holdfast is updated."), "\(label)")
            #expect(try self.block(disk) == block, "\(label)"); #expect(disk.text(PretendDisk.lib + "/holdfastd.sb").hasSuffix("; newer\n"), "\(label)"); #expect(try run("/usr/bin/codesign", ["--verify", "--strict", disk.base + PretendDisk.lib + "/Holdfast.app"]).status == 0, "\(label)")
        }
    }

    /// Security review 5, M1: the update fails, putting the old version back is killed after some files, and the next run fails as well.
    @Test(arguments: [1, 2, 6, 14, 24]) func R111_putBackTwice(_ moved: Int) throws {
        let disk = try PretendDisk(); #expect(try disk.install().status == 0); try disk.newerBuild()
        let before = try disk.listing, stop = disk.folder.appending(path: "stop-at"), count = disk.folder.appending(path: "moved")
        try "34".write(to: stop, atomically: true, encoding: .utf8)
        disk.change.words = #"/bin/mv -f "$OLD/files$path" "$ROOT$path" || bad=1; fi"#
        disk.change.to = disk.change.words.replacingOccurrences(of: "; fi", with: "; echo x >>'\(count.path)'; [ \"$(/usr/bin/grep -c x '\(count.path)')\" = \(moved) ] && kill -9 $$; fi")
        #expect(try disk.install().status != 0); #expect(try String(contentsOf: count, encoding: .utf8).count == 2 * moved, "it was not cut short"); #expect(try disk.listing != before)
        disk.change.words = ""; try "0".write(to: stop, atomically: true, encoding: .utf8)
        #expect(try disk.install().status != 0); #expect(try disk.listing == before, "the old version is not whole")
        try FileManager.default.removeItem(at: stop); #expect(try disk.install().out == installed)
    }

    /// Security review 5, L2: the same during a block, killed right after the list of installed files is back and before the files that only the old version has.
    @Test func R111_putBackInBlock() throws {
        let disk = try PretendDisk(), extra = PretendDisk.lib + "/oldfile", list = PretendDisk.lib + "/installed.txt"; #expect(try disk.install().status == 0); try disk.write(extra, "x"); try disk.write(list, disk.text(list) + "\(extra)\n")
        let block = try startBlock(disk), before = try disk.listing, stop = disk.folder.appending(path: "stop-at"); try disk.newerBuild(); try "\(Self.steps - 1)".write(to: stop, atomically: true, encoding: .utf8)
        disk.change.words = #"/bin/mv -f "$OLD/files$path" "$ROOT$path" || bad=1; fi"#; disk.change.to = disk.change.words.replacingOccurrences(of: "; fi", with: #"; [ "$path" = "$LIB/installed.txt" ] && kill -9 $$; fi"#)
        #expect(try disk.install().status != 0); #expect(!disk.has(extra), "it was not cut short"); #expect(try self.block(disk) == block); #expect(disk.isLoaded)
        disk.change.words = ""; try "0".write(to: stop, atomically: true, encoding: .utf8); #expect(try disk.install().status != 0); #expect(try disk.listing == before, "the old version is not whole"); #expect(try self.block(disk) == block); #expect(disk.isLoaded)
        try FileManager.default.removeItem(at: stop); #expect(try disk.install().out.hasPrefix("Holdfast is updated.")); #expect(try self.block(disk) == block)
    }

    /// Security review 5, L1: a file that only the old version has is removed near the end of an update. It comes back if the update then fails.
    @Test func R111_oldFilesComeBack() throws {
        let disk = try PretendDisk(), extra = PretendDisk.lib + "/oldfile", list = PretendDisk.lib + "/installed.txt"; #expect(try disk.install().status == 0); try disk.write(extra, "x"); try disk.write(list, disk.text(list) + "\(extra)\n")
        try disk.newerBuild(); let before = try disk.listing, stop = disk.folder.appending(path: "stop-at"); try "\(Self.steps - 1)".write(to: stop, atomically: true, encoding: .utf8)
        #expect(try disk.install().status != 0); #expect(try disk.listing == before); try FileManager.default.removeItem(at: stop); #expect(try disk.install().out == installed); #expect(!disk.has(extra))
    }

    /// An installed version from before the icon, updated by this one and stopped after each step. Nothing of the new version is left, not even an
    /// empty folder, which the old uninstaller would stumble over.
    @Test(arguments: 0..<steps) func R402_iconUpdateFails(_ stopAt: Int) throws {
        let disk = try PretendDisk(), empty = try disk.listing, new = disk.folder.appending(path: "new-stage").path; for ending in ["", ".txt"] { #expect(clonefile(disk.stage.path + ending, new + ending, 0) == 0) }
        try disk.withoutIcon(); #expect(try disk.install().status == 0)
        // This installer makes the folder for the icon. The one of that version did not.
        let folder = PretendDisk.lib + "/Holdfast.app/Contents/Resources"; #expect(try run("/bin/rmdir", [disk.base + folder]).status == 0); try disk.write(PretendDisk.lib + "/created.txt", disk.text(PretendDisk.lib + "/created.txt").replacingOccurrences(of: folder + "\n", with: ""))
        let before = try disk.listing; for ending in ["", ".txt"] { try FileManager.default.removeItem(atPath: disk.stage.path + ending); #expect(clonefile(new + ending, disk.stage.path + ending, 0) == 0) }
        try "\(stopAt)".write(to: disk.folder.appending(path: "stop-at"), atomically: true, encoding: .utf8); let result = try disk.install()
        if result.status != 0 { #expect(try disk.listing == before, "step \(stopAt)") } else { #expect(disk.has(folder + "/Holdfast.icns")) }
        #expect(try run("/usr/bin/codesign", ["--verify", "--strict", disk.base + PretendDisk.lib + "/Holdfast.app"]).status == 0)
        guard stopAt % 9 == 0 else { return }
        #expect(try disk.uninstall().status == 0); #expect(try disk.listing == empty, "after uninstalling")
    }

    /// The pictures hold only a picture, and the signature covers the one in the app.
    @Test func R111_iconFiles() throws {
        func parts(_ png: Data) -> [String] { var found: [String] = [], at = png.startIndex + 8; while at < png.endIndex { found.append(String(decoding: png[at + 4..<at + 8], as: UTF8.self)); at += 12 + png[at..<at + 4].reduce(0) { $0 << 8 + Int($1) } }; return found }
        func check(_ png: Data, _ size: Int, share: Double, _ name: String) throws {
            #expect(Set(parts(png)).isSubset(of: ["IHDR", "sRGB", "IDAT", "IEND"]), "\(name)"); let picture = try #require(NSBitmapImageRep(data: png)); #expect(picture.pixelsWide == size && picture.pixelsHigh == size, "\(name)")
            // The numbers in the file itself, which its sRGB mark gives their meaning.
            func colour(_ x: Double, _ y: Double) -> [Int] { var dot = [Int](repeating: 0, count: 4); picture.getPixel(&dot, atX: Int(x * Double(size)), y: Int(y * Double(size))); return dot }
            #expect(colour(0, 0)[3] == 0, "\(name): a clear corner"); #expect(colour(0.5, (1 - share) / 2 + share * 0.08).prefix(3) == [10, 99, 209], "\(name): blue"); #expect(colour(0.52, 0.62) == [255, 255, 255, 255], "\(name): a white hand")
        }
        for size in [16, 32, 48, 128] { try check(Data(contentsOf: Project.root.appending(path: "Extension/icon-\(size).png")), size, share: 1, "icon-\(size)") }
        let icns = try Data(contentsOf: Project.root.appending(path: "Resources/Holdfast.icns")); #expect(icns.prefix(4) == Data("icns".utf8)); var at = 8, sizes: [Int] = []
        while at < icns.count { let length = icns[at + 4..<at + 8].reduce(0) { $0 << 8 + Int($1) }, png = Data(icns[at + 8..<at + length]), size = try #require(NSBitmapImageRep(data: png)).pixelsWide; try check(png, size, share: 824.0 / 1024, "icns \(size)"); sizes.append(size); at += length }
        #expect(sizes == [32, 64, 128, 256, 256, 512, 512, 1024])
        let app = try scratchFolder().appending(path: "Holdfast.app"); try FileManager.default.copyItem(at: Project.signed("release").appending(path: "Holdfast.app"), to: app); #expect(try run("/usr/bin/codesign", ["--verify", "--strict", app.path]).status == 0)
        let copy = app.appending(path: "Contents/Resources/Holdfast.icns"); var bytes = try Data(contentsOf: copy); #expect(bytes == icns); bytes[5000] ^= 1; try bytes.write(to: copy); #expect(try run("/usr/bin/codesign", ["--verify", "--strict", app.path]).status != 0)
    }

    @Test func R402_updateThatHasToWait() throws {
        // A record that the new version does not understand, a changed launchd file, and a service that is not running.
        for problem in ["record", "launchd file", "service gone"] {
            let disk = try PretendDisk(); #expect(try disk.install().status == 0); _ = try startBlock(disk); try disk.newerBuild()
            switch problem {
            case "record": try disk.write(PretendDisk.data + "/state.json", disk.text(PretendDisk.data + "/state.json").replacingOccurrences(of: "\"start\"", with: "\"began\""))
            case "launchd file": try disk.write(PretendDisk.plist, disk.text(PretendDisk.plist) + "\n")
            default: try FileManager.default.removeItem(at: disk.folder.appending(path: "loaded"))
            }
            let before = try disk.listing, result = try disk.install(); #expect(result.status == 1); #expect(result.err.contains("Nothing was installed"), "\(problem)"); #expect(try disk.listing == before, "\(problem)")
        }
    }

    @Test func R402_newServiceFailsToStart() throws {
        let disk = try PretendDisk(); #expect(try disk.install().status == 0); let block = try startBlock(disk), before = try disk.listing; try disk.newerBuild(); try Data().write(to: disk.folder.appending(path: "refuse"))
        let result = try disk.install(); #expect(result.status == 1); #expect(result.err.contains("The update did not finish. The block continues until ")); #expect(try self.block(disk) == block); #expect(try disk.listing == before)
    }

    @Test func R111_blockStartedMeanwhile() throws {
        for uninstall in [false, true] {
            let disk = try PretendDisk(); #expect(try disk.install().status == 0)
            try Data("{}".utf8).write(to: disk.folder.appending(path: "start-a-block"))
            let result = try uninstall ? disk.uninstall() : disk.install()
            #expect(result.status == 1); #expect(disk.isLoaded); #expect(disk.has("/usr/local/bin/holdfast")); #expect(disk.has(PretendDisk.data + "/state.json"))
        }
    }

    @Test func R111_needsTheRightUser() throws {
        for (name, words) in [("install", "In the Holdfast folder, run: make install"), ("uninstall", "This needs your administrator password. Run: sudo /usr/local/libexec/holdfast/uninstall.sh")] {
            let result = try run("/bin/sh", [Project.root.appending(path: "scripts/\(name).sh").path, "/tmp", String(repeating: "a", count: 64)])
            #expect(result == Output(status: 1, out: "", err: words + "\n"))
        }
    }

    @Test func R111_stagedUninstall() throws {
        let disk = try PretendDisk(), before = try disk.listing
        #expect(try disk.install().status == 0)
        for name in ["list.json", "list.json.tmp"] { try disk.write(PretendDisk.data + "/" + name, "[]") }
        let own = "/home/Library/Application Support/Holdfast"
        try FileManager.default.createDirectory(atPath: disk.base + own, withIntermediateDirectories: true)
        for name in ["status.json", "counts.json"] { try disk.write(own + "/" + name, "{}") }
        #expect(try disk.uninstall() == Output(status: 0, out: "Holdfast is removed, and your hosts file has no Holdfast lines.\n", err: ""))
        #expect(!disk.isLoaded); #expect(!disk.has(own))
        #expect(try Set(disk.listing).subtracting(before).allSatisfy { $0.contains("./home/Library") || $0.hasSuffix(" ./home") })
        #expect(try Set(before).isSubset(of: disk.listing))
        #expect(try disk.uninstall().err == "Holdfast is not installed.\n")
    }

    @Test func R111_uninstallRefused() throws {
        for block in ["record", "damaged record", "section only"] {
            let disk = try PretendDisk(); #expect(try disk.install().status == 0)
            switch block {
            case "record": try disk.write(PretendDisk.data + "/state.json", "{}")
            case "damaged record": try disk.write(PretendDisk.data + "/state.json", "\u{1}")
            default: try disk.write("/private/etc/hosts", String(decoding: HostsText.section(Site.defaults), as: UTF8.self) + Fixtures.macOS)
            }
            let before = try disk.listing, result = try disk.uninstall()
            #expect(result.status == 1); #expect(result.err.hasPrefix("A block is running")); #expect(try disk.listing == before)
            // The rescue script clears the way.
            try FileManager.default.removeItem(atPath: disk.base + PretendDisk.data + "/state.json", ifThere: true)
            try disk.write("/private/etc/hosts", String(decoding: HostsText.clean(Data(disk.text("/private/etc/hosts").utf8)), as: UTF8.self))
            #expect(try disk.uninstall().status == 0)
        }
    }

    @Test func R111_uninstallKeepsOtherFiles() throws {
        // Another program's helper file stays: the plain uninstall test compares the whole disk, which has one.
        let disk = try PretendDisk(); #expect(try disk.install().status == 0)
        try disk.write("/usr/local/bin/other", "x"); try disk.write(PretendDisk.lib + "/mine", "x")
        let result = try disk.uninstall()
        #expect(result.err.contains("/usr/local/libexec/holdfast")); #expect(disk.has("/usr/local/bin/other")); #expect(disk.has(PretendDisk.lib + "/mine")); #expect(disk.has("/Library/LaunchDaemons/other.plist"))
    }

    @Test func R111_scriptsAreSafeToRunAsRoot() throws {
        for name in ["install.sh", "uninstall.sh", "rescue.sh"] {
            let text = try String(contentsOf: Project.root.appending(path: "scripts/\(name)"), encoding: .utf8)
            #expect(try run("/bin/sh", ["-n", Project.root.appending(path: "scripts/\(name)").path]).status == 0)
            for word in ["Brave Browser", "Safari", "eval ", "curl", "wget", "chmod 777", "rm -rf /"] { #expect(!text.contains(word), "\(name): \(word)") }
            if name != "rescue.sh" { #expect(text.hasSuffix("\nmain \"$@\"; exit\n")) }
            let deep = text.components(separatedBy: "\n").filter { $0.contains("rm -rf") }
            if name == "rescue.sh" { continue }  // Its exact lines are checked in R108_noUnsafeShell.
            // Whole folders are deleted only by fixed names, and never through a link.
            for line in deep where !line.contains("\"$LOCK\"") { #expect(line.contains("! -L"), "\(line)") }
            #expect(deep.count == (name == "install.sh" ? 3 : 1))
        }
    }
}

extension FileManager {
    func removeItem(atPath path: String, ifThere: Bool) throws { if fileExists(atPath: path) { try removeItem(atPath: path) } }
}
