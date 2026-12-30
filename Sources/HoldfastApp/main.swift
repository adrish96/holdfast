import AppKit
import HoldfastClient

let label = "local.holdfast.app"
var world = World.real()
var isTest = false
#if DEBUG
// Test builds use a scratch folder and a test service, never the installed ones.
if let root = ProcessInfo.processInfo.environment["HOLDFAST_TEST_ROOT"] {
    world = World.real(service: ProcessInfo.processInfo.environment["HOLDFAST_TEST_SERVICE"] ?? "")
    world.files.data = root + "/data"; world.files.service = root + "/job.plist"; world.files.user = root + "/user"
    world.showsIcon = false; world.showsWindows = false; world.present = { _, _ in }; isTest = true
    // Asks for the status once, so a test can see whether the service accepts this app.
    let place = URL(filePath: root + "/app-said")
    world.send(.status) { answer in try? Data((answer.map { "\($0.result.rawValue) \($0.state.rawValue)" } ?? "no answer").utf8).write(to: place) }
}
#endif

if !isTest {
    // The app starts at login for every account. It works only for the one that installed Holdfast.
    struct Owner: Decodable { let uid: uid_t }
    if let data = FileManager.default.contents(atPath: "/usr/local/libexec/holdfast/trust.json"),
       let owner = try? JSONDecoder().decode(Owner.self, from: data), owner.uid != getuid() { exit(0) }
    // Opened from Finder after Quit: let macOS's login job run it, so that it comes back after a crash.
    if ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"] != label, FileManager.default.fileExists(atPath: "/Library/LaunchAgents/\(label).plist") {
        let start = Process(); start.executableURL = URL(filePath: "/bin/launchctl"); start.arguments = ["kickstart", "gui/\(getuid())/\(label)"]
        start.standardError = FileHandle.nullDevice
        if (try? start.run()) != nil { start.waitUntilExit(); if start.terminationStatus == 0 { exit(0) } }
    }
}

let controller = Controller(world: world)
#if DEBUG
// Lets a test choose Quit without the mouse.
let quitWatch = isTest ? Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
    MainActor.assumeIsolated { if FileManager.default.fileExists(atPath: controller.world.files.data + "/../quit-now") { controller.perform(.quit) } }
} : nil
#endif
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.delegate = controller
app.run()
