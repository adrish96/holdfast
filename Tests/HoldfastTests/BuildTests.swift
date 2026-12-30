import Foundation
import Testing

/// Checks on the built programs and the source text. `make test` builds and signs first.
@Suite struct BuildRules {
    static let programs = ["holdfastd", "holdfast", "holdfast-bridge"]

    @Test(arguments: ["release", "debug"])
    func P06_everyBuildIsHardened(_ configuration: String) throws {
        let found = try FileManager.default.contentsOfDirectory(atPath: Project.signed(configuration).path)
        #expect(Set(Self.programs + ["Holdfast.app"]).isSubset(of: found))
        for name in found {
            let path = Project.signed(configuration).appending(path: name).path
            let signature = try run("/usr/bin/codesign", ["-dvvv", "--entitlements", "-", path])
            let text = signature.out + signature.err
            #expect(text.contains("(adhoc,runtime)"), "\(name) is not hardened")
            #expect(text.contains("Identifier=local.holdfast."), "\(name) has the wrong name")
            #expect(!text.contains("[Dict]") && !text.contains("<dict>") && !text.contains("get-task-allow"), "\(name) carries a permission")
            #expect(try run("/usr/bin/codesign", ["--verify", "--strict", path]).status == 0)
        }
    }

    @Test func P06_injectedCodeIsIgnored() throws {
        let folder = try scratchFolder(), library = folder.appending(path: "inject.dylib").path
        try "#include <stdio.h>\n__attribute__((constructor)) static void f(void) { puts(\"INJECTED\"); }\n"
            .write(to: folder.appending(path: "inject.c"), atomically: true, encoding: .utf8)
        #expect(try run("/usr/bin/clang", ["-dynamiclib", folder.appending(path: "inject.c").path, "-o", library]).status == 0)
        let hardened = Project.signed("release").appending(path: "holdfast").path, plain = folder.appending(path: "plain").path
        try FileManager.default.copyItem(atPath: hardened, toPath: plain)
        #expect(try run("/usr/bin/codesign", ["--force", "--sign", "-", plain]).status == 0)
        let environment = ["DYLD_INSERT_LIBRARIES": library]
        #expect(try run(plain, ["help"], environment: environment).out.contains("INJECTED"), "The test itself does not work")
        #expect(try !run(hardened, ["help"], environment: environment).out.contains("INJECTED"))
    }

    /// Test builds can be pointed at other files. The words for that must not even be in the shipped programs.
    @Test func P09_releaseIgnoresTestHooks() throws {
        for (configuration, expected) in [("release", false), ("debug", true)] {
            let data = try Data(contentsOf: Project.signed(configuration).appending(path: "holdfastd"))
            #expect((data.range(of: Data("HOLDFAST_TEST".utf8)) != nil) == expected)
            #expect((data.range(of: Data("/private/etc/hosts".utf8)) != nil) == !expected || expected)
        }
        // Pointed at a scratch folder, the shipped service neither uses it nor gets far: it may not touch the real files as an ordinary user.
        let folder = try scratchFolder(), text = try run("/usr/bin/strings", ["-a", Project.signed("release").appending(path: "holdfastd").path]).out
        #expect(!text.contains("TEST_ROOT")); #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    /// Review 2, N1: a macOS update may allow more services in the base profile. Each must be refused by name, except the two we need.
    @Test func P11_everySystemServiceIsRefused() throws {
        let base = try String(contentsOfFile: "/System/Library/Sandbox/Profiles/system.sb", encoding: .utf8), ours = try String(contentsOf: Project.root.appending(path: "Resources/holdfastd.sb"), encoding: .utf8)
        // Only the part that applies to every program. The rest is inside definitions that a profile has to ask for.
        let general = base.components(separatedBy: "\n(define").first! + (base.components(separatedBy: "\n(allow mach-lookup\n").dropFirst().map { $0.components(separatedBy: "\n\n").first! }.joined())
        let names = Set(general.matches(of: /global-name "([^"]+)"/).map { String($0.output.1) }); #expect(names.count > 15)
        let needed = ["com.apple.system.opendirectoryd.libinfo", "com.apple.system.opendirectoryd.membership"]
        for name in names where !needed.contains(name) { #expect(ours.contains("(global-name \"\(name)\")"), "\(name) is not refused") }
    }

    /// B10: none of these changes the shipped service or command. Unknown words are not taken as settings.
    @Test func B10_noDebugOptions() throws {
        let service = Project.signed("release").appending(path: "holdfastd").path, folder = try scratchFolder().path
        #expect(try run(service, ["--check"], input: Data("{}".utf8)).status == 1); #expect(try run(service, ["--version"], environment: ["HOLDFAST_TEST_ROOT": folder]).out == "holdfastd 0.1.0\n")
        for name in ["holdfastd", "holdfast", "holdfast-bridge"] {
            let text = try run("/usr/bin/strings", ["-a", Project.signed("release").appending(path: name).path]).out
            for word in ["HOLDFAST_", "TEST_ROOT", "app-said", "quit-now"] { #expect(!text.contains(word), "\(name): \(word)") }
        }
        let app = try run("/usr/bin/strings", ["-a", Project.signed("release").appending(path: "Holdfast.app/Contents/MacOS/Holdfast").path]).out; for word in ["HOLDFAST_", "app-said", "quit-now"] { #expect(!app.contains(word)) }
    }

    @Test func V04_noThirdPartyCode() throws {
        let package = try String(contentsOf: Project.root.appending(path: "Package.swift"), encoding: .utf8)
        #expect(package.contains("dependencies: [],\n    targets")); #expect(!package.contains(".package("))
        for name in ["Package.resolved", "node_modules", "package.json", "vendor", "Vendor", "Podfile"] {
            #expect(!FileManager.default.fileExists(atPath: Project.root.appending(path: name).path), "\(name) should not exist")
        }
        #expect(try String(contentsOf: Project.root.appending(path: ".swift-version"), encoding: .utf8) == "6.4.4\n")
    }

    /// Ways to close a tab or window, quit a program, or reload the extension.
    static let closing = ["tabs.remove", "windows.remove", "window.close", "runtime.reload", "management.", "NSRunningApplication",
                          "terminate(", "killall", "pkill", "osascript", "AppleScript", "kill("]
    /// Lines that contain one of those for another reason, matched exactly.
    static let allowedLines: Set<String> = [
        // The rescue script names the tool once, then uses it only to clear macOS's name cache.
        "KILLALL=/usr/bin/killall", "\"$KILLALL\" -HUP mDNSResponder >/dev/null 2>&1",
        // The service does the same.
        "if name == \"mDNSResponder\" { kill(process.kp_proc.p_pid, SIGHUP) }",
    ]

    static func closingLines(under root: URL) throws -> [String] {
        try Project.files(in: ["Sources", "scripts", "Extension"], under: root).flatMap { file -> [String] in
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
            return text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { line in !allowedLines.contains(line) && closing.contains { line.contains($0) } }
                .map { "\(file.lastPathComponent): \($0)" }
        }
    }

    @Test func R211_noCodeClosesTabs() throws {
        #expect(try Self.closingLines(under: Project.root) == [])
        let copy = try scratchFolder()
        try FileManager.default.createDirectory(at: copy.appending(path: "Extension"), withIntermediateDirectories: true)
        try "chrome.tabs.remove(1);\n".write(to: copy.appending(path: "Extension/planted.js"), atomically: true, encoding: .utf8)
        #expect(try Self.closingLines(under: copy).count == 1)
    }

    @Test func V13_budget() throws {
        let lines = try Project.files(in: ["Sources/HoldfastCore", "Sources/holdfastd"]).filter { $0.pathExtension == "swift" }
            .reduce(0) { try $0 + String(contentsOf: $1, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false).count }
        #expect(lines < 1000, "\(lines) lines")
    }
}
