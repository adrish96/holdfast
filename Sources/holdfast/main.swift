import Foundation
import HoldfastClient

var client = Client()
var command = Command(ask: { client.send($0, timeout: $1) })
#if DEBUG
// Test builds talk to a test service, never to the installed one.
if let root = ProcessInfo.processInfo.environment["HOLDFAST_TEST_ROOT"] {
    client = Client(service: ProcessInfo.processInfo.environment["HOLDFAST_TEST_SERVICE"] ?? "")
    command.files.data = root + "/data"; command.files.service = root + "/job.plist"
    command.files.user = root + "/user"; command.files.preferences = "local.holdfast.test"
}
#endif
let output = command.run(Array(CommandLine.arguments.dropFirst()))
FileHandle.standardOutput.write(Data(output.out.utf8))
FileHandle.standardError.write(Data(output.err.utf8))
exit(output.code)
