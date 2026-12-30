// R008 extra: can a service under limits still receive commands? Throwaway.
import Foundation
@objc protocol P { func ping(_ r: @escaping (String) -> Void) }
let name = "local.holdfast.phase0.xpc"
class S: NSObject, P, NSXPCListenerDelegate {
    func ping(_ r: @escaping (String) -> Void) {
        let s = socket(AF_INET, SOCK_STREAM, 0); var a = sockaddr_in(); a.sin_family = sa_family_t(AF_INET); a.sin_port = UInt16(443).bigEndian; inet_pton(AF_INET, "1.1.1.1", &a.sin_addr)
        let c = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(s, $0, 16) } }
        r("reply from uid \(getuid()), network \(c == 0 ? "ALLOWED" : "refused: " + String(cString: strerror(errno)))")
    }
    func listener(_ l: NSXPCListener, shouldAcceptNewConnection c: NSXPCConnection) -> Bool { c.exportedInterface = NSXPCInterface(with: P.self); c.exportedObject = self; c.resume(); return true }
}
if CommandLine.arguments.last == "serve" { let l = NSXPCListener(machServiceName: name), d = S(); l.delegate = d; l.resume(); RunLoop.main.run() }
let c = NSXPCConnection(machServiceName: name); c.remoteObjectInterface = NSXPCInterface(with: P.self); c.resume()
let q = DispatchSemaphore(value: 0)
(c.remoteObjectProxyWithErrorHandler { print("error:", $0.localizedDescription); q.signal() } as! P).ping { print($0); q.signal() }
print(q.wait(timeout: .now() + 10) == .success ? "done" : "TIMEOUT")
