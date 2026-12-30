import Foundation

var data = "/Library/Application Support/Holdfast", user = NSHomeDirectory() + "/Library/Application Support/Holdfast"
#if DEBUG
if let root = ProcessInfo.processInfo.environment["HOLDFAST_TEST_ROOT"] { data = root + "/data"; user = root + "/user" }
#endif
// Brave says which extension is calling. This program works for Holdfast's own and no other.
guard CommandLine.arguments.count > 1, CommandLine.arguments[1] == Bridge.origin else {
    FileHandle.standardError.write(Data("This program is started by Brave, for the Holdfast extension.\n".utf8))
    exit(1)
}
Bridge(data: data, user: user).run()
