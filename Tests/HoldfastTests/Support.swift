import Foundation

/// The same numbers on every run, so a failure can be repeated.
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum Project {
    static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    /// Unsigned test builds, for helpers that are never installed.
    static let programs = root.appending(path: ".build/out/Products/Debug")
    static func signed(_ configuration: String) -> URL { root.appending(path: ".build/signed/\(configuration)") }

    /// Every text file under the given folders of the project.
    static func files(in folders: [String], under root: URL = root) throws -> [URL] {
        try folders.flatMap { folder -> [URL] in
            let base = root.appending(path: folder)
            guard let all = FileManager.default.enumerator(at: base, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
            return try all.compactMap { $0 as? URL }.filter { try $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true }
        }
    }
}

struct Output: Equatable { let status: Int32; let out: String; let err: String }

/// Runs a program and collects what it prints. Output goes through files: tests share a small thread pool, and waiting on
/// pipes from many tests at once can lock it up.
@discardableResult
func run(_ program: String, _ arguments: [String] = [], environment: [String: String]? = nil, input: Data = Data()) throws -> Output {
    let folder = try scratchFolder(), files = ["in", "out", "err"].map { folder.appending(path: $0) }
    try input.write(to: files[0]); try Data().write(to: files[1]); try Data().write(to: files[2])
    let process = Process()
    process.executableURL = URL(filePath: program); process.arguments = arguments
    if let environment { process.environment = environment }
    process.standardInput = try FileHandle(forReadingFrom: files[0])
    process.standardOutput = try FileHandle(forWritingTo: files[1]); process.standardError = try FileHandle(forWritingTo: files[2])
    let ended = DispatchSemaphore(value: 0)
    process.terminationHandler = { _ in ended.signal() }
    try process.run(); ended.wait()
    return Output(status: process.terminationStatus, out: String(decoding: try Data(contentsOf: files[1]), as: UTF8.self),
                  err: String(decoding: try Data(contentsOf: files[2]), as: UTF8.self))
}

/// A new empty folder for one test. Left for macOS to clear.
func scratchFolder() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "holdfast-tests/\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    // Foundation's own link resolving hides "/private", and the editor refuses any link on the way.
    return URL(filePath: String(cString: realpath(url.path, nil)))
}
