import Foundation
import Testing

@Suite struct Privacy {
    static let script = Project.root.appending(path: "scripts/verify-privacy.sh").path

    /// A scratch copy of everything the scan reads, with one file changed.
    private func scan(_ plant: String? = nil) throws -> Output {
        let copy = try scratchFolder()
        for folder in ["Sources", "Resources", "scripts", "Extension"] where FileManager.default.fileExists(atPath: Project.root.appending(path: folder).path) {
            #expect(try run("/bin/cp", ["-RL", Project.root.appending(path: folder).path, copy.path]).status == 0)
        }
        try FileManager.default.createDirectory(at: copy.appending(path: ".build/signed"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: Project.signed("release"), to: copy.appending(path: ".build/signed/release"))
        if let plant { try (plant + "\n").write(to: copy.appending(path: "Sources/holdfast/Planted.swift"), atomically: true, encoding: .utf8) }
        return try run("/bin/bash", [Self.script, copy.path, "scan"])
    }

    @Test func V01b_noNetworkCode() throws { let result = try scan(); #expect(result.status == 0, "\(result.out)"); #expect(result.out.hasSuffix("PASS (scan only)\n")) }

    @Test(arguments: ["let a = URLSession.shared", "let s = socket(2, 1, 0)", "// see https://example.com/x", "let c = NWConnection()", "fetch('a')"])
    func V08_scanFindsPlantedCode(_ code: String) throws {
        let result = try scan(code); #expect(result.status == 1); #expect(result.out.contains("PROBLEM")); #expect(result.out.contains("\nFAIL")); #expect(!result.out.contains("PASS"))
    }

    @Test func V08_builtProgramIsChecked() throws {
        let copy = try scratchFolder()
        for folder in ["Sources", "Resources", "scripts"] { #expect(try run("/bin/cp", ["-RL", Project.root.appending(path: folder).path, copy.path]).status == 0) }
        let built = copy.appending(path: ".build/signed/release"); try FileManager.default.createDirectory(at: built, withIntermediateDirectories: true)
        try "int socket(int,int,int); int main(void) { return socket(2, 1, 0); }\n".write(to: copy.appending(path: "a.c"), atomically: true, encoding: .utf8)
        for name in ["one", "two"] { #expect(try run("/usr/bin/clang", [copy.appending(path: "a.c").path, "-o", built.appending(path: name).path]).status == 0) }
        let result = try run("/bin/bash", [Self.script, copy.path, "scan"]); #expect(result.status == 1); #expect(result.out.contains("_socket"))
    }

    /// Without a working way to look, it must not say PASS.
    @Test func V08_neverPassesBlind() throws {
        let blind = try run("/bin/bash", [Self.script, Project.root.path], environment: ["LSOF": "/usr/bin/true", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"])
        #expect(blind.status == 2); #expect(blind.out.contains("Could not check")); #expect(!blind.out.contains("PASS"))
        let empty = try run("/bin/bash", [Self.script, scratchFolder().path, "scan"]); #expect(empty.status == 2); #expect(!empty.out.contains("PASS"))
    }
}
