// P06 without an Apple ID: can the service pin the exact app build by its code hash? Throwaway.
import Foundation
@objc protocol P { func ping(_ r: @escaping (String) -> Void) }
let name = "local.holdfast.phase0.id"
class S: NSObject, P, NSXPCListenerDelegate {
    func ping(_ r: @escaping (String) -> Void) { r("accepted") }
    func listener(_ l: NSXPCListener, shouldAcceptNewConnection c: NSXPCConnection) -> Bool { c.exportedInterface = NSXPCInterface(with: P.self); c.exportedObject = self; c.resume(); return true }
}
if CommandLine.arguments.count > 2, CommandLine.arguments[1] == "serve" {
    let l = NSXPCListener(machServiceName: name), d = S(); l.setConnectionCodeSigningRequirement("cdhash H\"\(CommandLine.arguments[2])\""); l.delegate = d; l.resume(); RunLoop.main.run()
}
let c = NSXPCConnection(machServiceName: name); c.remoteObjectInterface = NSXPCInterface(with: P.self); c.resume()
let q = DispatchSemaphore(value: 0)
(c.remoteObjectProxyWithErrorHandler { print("refused:", ($0 as NSError).code, $0.localizedDescription.prefix(90)); q.signal() } as! P).ping { print($0); q.signal() }
if q.wait(timeout: .now() + 8) != .success { print("TIMEOUT") }
