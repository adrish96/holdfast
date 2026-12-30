import Foundation

/// The shortest and longest block, in seconds. The longest is the total from the start, extensions included.
public let blockLength = 60...43_200
/// How long a mistake can be undone, and how long the emergency exit takes.
public let undoTime = 30.0, exitTime = 600.0
public let exitSentence = "I am choosing to stop working now."
public let mostSites = 200

/// `current.json`: all that the browser and the menu bar app may know. It exists only during a block.
public struct CurrentBlock: Codable, Equatable, Sendable {
    public var sites: [String], end: Double
    public init(sites: [String], end: Double) { self.sites = sites; self.end = end }
}

public enum StateName: String, Codable, Sendable { case idle, blocking, ending }
public enum Health: String, Codable, Sendable {
    case ok, notRunning = "service not running", hostsNotClean = "hosts file not clean",
         hostsNotBlocking = "hosts file could not be changed", cannotSave = "block not saved"
}

/// What the service says back to every request.
public struct Answer: Codable, Equatable, Sendable {
    public enum Result: String, Codable, Sendable {
        case ok, alreadyBlocking, emptyList, badLength, hostsFile, cannotSave, tooLong, notBlocking, badSite, alreadyListed, notListed, blocking, listFull,
             undoTooLate, exitNotReady, wrongSentence
    }
    public var result: Result
    public var refusal: Refusal?
    public var state: StateName = .idle
    public var sites: [String] = []
    public var end: Double?
    /// Seconds that can still be added.
    public var room = 0
    public var health = Health.ok
    /// Seconds in which the start, or the last added site, can still be undone.
    public var undoStart: Int?, undoSite: String?, undoSiteLeft: Int?
    /// Seconds until the emergency exit is ready. 0 when it is, nil when nobody asked for it.
    public var exitLeft: Int?
    public init(_ result: Result) { self.result = result }
}

/// The whole list of things the service can be asked. Each reply is an `Answer` as JSON.
@objc public protocol HoldfastCommands {
    func start(seconds: Int, reply: @escaping @Sendable (Data) -> Void)
    func extend(seconds: Int, reply: @escaping @Sendable (Data) -> Void)
    func add(site: String, reply: @escaping @Sendable (Data) -> Void)
    func remove(site: String, reply: @escaping @Sendable (Data) -> Void)
    func erase(reply: @escaping @Sendable (Data) -> Void)
    func undoStart(reply: @escaping @Sendable (Data) -> Void)
    func undoAdd(reply: @escaping @Sendable (Data) -> Void)
    func requestExit(reply: @escaping @Sendable (Data) -> Void)
    func cancelExit(reply: @escaping @Sendable (Data) -> Void)
    func confirmExit(sentence: String, reply: @escaping @Sendable (Data) -> Void)
    func status(reply: @escaping @Sendable (Data) -> Void)
}
