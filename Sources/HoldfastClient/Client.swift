import Foundation
import HoldfastCore

/// Talks to the service. Used by the command and the menu bar app. Opens one connection per request, so an idle service can stop.
public struct Client: Sendable {
    public enum Request: Sendable, Equatable {
        case start(seconds: Int), extend(seconds: Int), add(String), remove(String), erase, status
        case undoStart, undoAdd, requestExit, cancelExit, confirmExit(String)
    }
    public static let serviceName = "local.holdfast.daemon"
    let service: String
    public init(service: String = Client.serviceName) { self.service = service }

    /// The service's answer, or nil if none came in time: it is not running, or it does not accept this caller.
    public func send(_ request: Request, timeout: TimeInterval = 5) -> Answer? {
        let first = Date()
        if let answer = attempt(request, timeout) { return answer }
        // The service may have been stopping at that moment. It stops only when idle, so nothing was lost: ask once more.
        // Not for adding time, which would count twice if only the answer was lost.
        if case .extend = request { return nil }
        let left = timeout - Date().timeIntervalSince(first)
        return left > 0.5 ? attempt(request, left) : nil
    }

    private func attempt(_ request: Request, _ timeout: TimeInterval) -> Answer? {
        #if DEBUG
        let connection = NSXPCConnection(machServiceName: service)
        #else
        // Only a service that an administrator installed, never one of the same name in the user's own session.
        let connection = NSXPCConnection(machServiceName: service, options: .privileged)
        #endif
        let box = Box()
        connection.remoteObjectInterface = NSXPCInterface(with: HoldfastCommands.self)
        connection.invalidationHandler = { box.finish(nil) }
        connection.interruptionHandler = { box.finish(nil) }
        connection.resume()
        defer { connection.invalidate() }
        guard let remote = connection.remoteObjectProxyWithErrorHandler({ _ in box.finish(nil) }) as? HoldfastCommands else { return nil }
        let reply: @Sendable (Data) -> Void = { box.finish($0) }
        switch request {
        case .start(let seconds): remote.start(seconds: seconds, reply: reply)
        case .extend(let seconds): remote.extend(seconds: seconds, reply: reply)
        case .add(let site): remote.add(site: site, reply: reply)
        case .remove(let site): remote.remove(site: site, reply: reply)
        case .erase: remote.erase(reply: reply)
        case .undoStart: remote.undoStart(reply: reply)
        case .undoAdd: remote.undoAdd(reply: reply)
        case .requestExit: remote.requestExit(reply: reply)
        case .cancelExit: remote.cancelExit(reply: reply)
        case .confirmExit(let sentence): remote.confirmExit(sentence: sentence, reply: reply)
        case .status: remote.status(reply: reply)
        }
        return box.wait(timeout).flatMap { try? JSONDecoder().decode(Answer.self, from: $0) }
    }

    /// Holds the first result only: a failed connection can report the same problem in several ways.
    private final class Box: @unchecked Sendable {
        private let done = DispatchSemaphore(value: 0), lock = NSLock()
        private var result: Data?, isFinished = false
        func finish(_ data: Data?) { lock.withLock { if !isFinished { isFinished = true; result = data; done.signal() } } }
        func wait(_ timeout: TimeInterval) -> Data? { _ = done.wait(timeout: .now() + timeout); return lock.withLock { result } }
    }
}
