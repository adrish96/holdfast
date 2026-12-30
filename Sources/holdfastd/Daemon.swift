import Foundation
import HoldfastCore

/// Where everything is. Fixed in the shipped program. Only test builds can be pointed somewhere else.
struct Places {
    var data = "/Library/Application Support/Holdfast", hosts = "/private/etc/hosts"
    var trust = "/usr/local/libexec/holdfast/trust.json", service = "local.holdfast.daemon"
    #if DEBUG
    init() {
        let settings = ProcessInfo.processInfo.environment
        guard let root = settings["HOLDFAST_TEST_ROOT"], let name = settings["HOLDFAST_TEST_SERVICE"] else { fatalError("Test builds need a test folder") }
        data = root + "/data"; hosts = root + "/hosts"; trust = root + "/trust.json"; service = name
    }
    #endif
}

/// Who may call: the user who installed Holdfast, from exactly the programs that were installed.
struct Trust: Decodable {
    let uid: uid_t, hashes: [String]

    init?(path: String) {
        let file = open(path, O_RDONLY | O_NOFOLLOW_ANY | O_NONBLOCK | O_CLOEXEC)
        guard file >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: file, closeOnDealloc: true)
        var info = stat()
        // Only root may have written it. The service's own user is root, except in tests.
        guard fstat(file, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(), info.st_mode & 0o022 == 0,
              let data = try? handle.read(upToCount: 10_000), let trust = try? JSONDecoder().decode(Trust.self, from: data),
              !trust.hashes.isEmpty, trust.hashes.allSatisfy({ $0.utf8.count == 40 && $0.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) } })
        else { return nil }
        self = trust
    }
    var requirement: String { hashes.map { "cdhash H\"\($0)\"" }.joined(separator: " or ") }
}

/// Passes each request to the service, one at a time, and sends back its answer.
final class Listener: NSObject, NSXPCListenerDelegate, HoldfastCommands, @unchecked Sendable {
    private let service: Service, queue: DispatchQueue, uid: uid_t
    init(service: Service, queue: DispatchQueue, uid: uid_t) { self.service = service; self.queue = queue; self.uid = uid }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        guard connection.effectiveUserIdentifier == uid else { return false }
        connection.exportedInterface = NSXPCInterface(with: HoldfastCommands.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    private func answer(_ reply: @escaping @Sendable (Data) -> Void, _ request: @escaping @Sendable (Service) -> Answer) {
        queue.async { reply((try? JSONEncoder().encode(request(self.service))) ?? Data()) }
    }
    func start(seconds: Int, reply: @escaping @Sendable (Data) -> Void) { answer(reply) { $0.start(seconds: seconds) } }
    func extend(seconds: Int, reply: @escaping @Sendable (Data) -> Void) { answer(reply) { $0.extend(seconds: seconds) } }
    func add(site: String, reply: @escaping @Sendable (Data) -> Void) { answer(reply) { $0.add(site) } }
    func remove(site: String, reply: @escaping @Sendable (Data) -> Void) { answer(reply) { $0.remove(site) } }
    func erase(reply: @escaping @Sendable (Data) -> Void) { answer(reply) { $0.erase() } }
    func undoStart(reply: @escaping @Sendable (Data) -> Void) { answer(reply) { $0.undoStart() } }
    func undoAdd(reply: @escaping @Sendable (Data) -> Void) { answer(reply) { $0.undoAdd() } }
    func requestExit(reply: @escaping @Sendable (Data) -> Void) { answer(reply) { $0.requestExit() } }
    func cancelExit(reply: @escaping @Sendable (Data) -> Void) { answer(reply) { $0.cancelExit() } }
    func confirmExit(sentence: String, reply: @escaping @Sendable (Data) -> Void) { answer(reply) { $0.confirmExit(sentence) } }
    func status(reply: @escaping @Sendable (Data) -> Void) { answer(reply) { $0.status() } }
}

/// Runs the service until it has nothing to do. Not written straight into main.swift: Swift ties code there to the main
/// thread, and the timer below would crash.
final class Daemon: @unchecked Sendable {
    private let queue = DispatchQueue(label: "local.holdfast.service"), service: Service, trust: Trust?, places = Places()
    private var timer: DispatchSourceTimer?, listener: NSXPCListener?, delegate: Listener?

    init() {
        trust = Trust(path: places.trust)
        service = Service(clock: Clock(), store: Store(folder: places.data, reader: trust?.uid), hosts: HostsEditor(path: places.hosts),
                          hostsPath: places.hosts, clearCache: clearNameCache)
    }

    func run() -> Never {
        // The block comes first. Without a valid trust file it still runs to its end, and nobody can call.
        queue.sync { service.resume() }
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(100))
        timer.setEventHandler { [self] in
            service.tick()
            // The only clean exit. Any other way out makes launchd start the service again, so SIGTERM is not handled.
            if service.canStop { exit(0) }
        }
        timer.resume()
        self.timer = timer
        if let trust {
            let listener = NSXPCListener(machServiceName: places.service), delegate = Listener(service: service, queue: queue, uid: trust.uid)
            listener.setConnectionCodeSigningRequirement(trust.requirement)
            listener.delegate = delegate
            listener.resume()
            self.listener = listener; self.delegate = delegate
        }
        dispatchMain()
    }
}
