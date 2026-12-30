import Foundation
import HoldfastCore

switch CommandLine.arguments.dropFirst() {
case ["--version"]: print("holdfastd \(holdfastVersion)")
case ["--check"]:
    // Before an update during a block, the installer asks the new version whether it understands the running block, given on
    // standard input. If it did not, it would end the block. Reads nothing else and changes nothing.
    let data = (try? FileHandle.standardInput.read(upToCount: 1_000_000)) ?? Data(), clock = Clock()
    exit(BlockRecord.read(data, continuous: clock.continuous(), boot: clock.boot()) == nil ? 1 : 0)
default: Daemon().run()
}
