import Foundation
import HoldfastCore

// Adds and removes the default list on the given copy until it is killed. Prints one dot per edit.
let path = CommandLine.arguments[1]
precondition(!path.hasPrefix("/etc") && !path.hasPrefix("/private/etc"))
let editor = HostsEditor(path: path)
while true {
    try editor.update(Site.defaults)
    try editor.update([])
}
