import Foundation

/// One look at the clocks and the block. The app takes one when something changes and every few seconds during a block.
public struct Tick: Sendable {
    public var wall: Double
    /// Counts through sleep, and only while awake. The difference shows how long the Mac slept.
    public var continuous: Double, awake: Double
    /// The end of the running block, or nil.
    public var end: Double?
    public init(wall: Double, continuous: Double, awake: Double, end: Double?) { self.wall = wall; self.continuous = continuous; self.awake = awake; self.end = end }
}

public enum Notice: Equatable, Sendable { case fiveMinutes, ended, breakTime }

/// Decides when to say "5 minutes left" and "The block has ended". Keeps nothing on disk.
public struct NoticeRule: Sendable {
    private var end: Double?, steadyEnd = 0.0, sawMore = false
    public init() {}

    public mutating func tick(_ t: Tick) -> Notice? {
        guard let now = t.end else {
            defer { end = nil; sawMore = false }
            // Over because its time came. If it went away earlier, it was undo, the exit or the rescue script.
            // Measured on the clock nobody can change.
            return end != nil && t.continuous >= steadyEnd - 1.5 ? .ended : nil
        }
        let left = now - t.wall
        // The clock was moved, and the service has not moved the end yet. Wait for it.
        if end == now, abs((t.continuous + left) - steadyEnd) > 2 { return nil }
        end = now; steadyEnd = t.continuous + left
        if left > 300 { sawMore = true; return nil }
        // Only if this run of the app saw more than five minutes left: not after a restart, and not for a five-minute block.
        guard sawMore, left > 0 else { return nil }
        sawMore = false
        return left > 285 ? .fiveMinutes : nil  // After a sleep it may no longer be true.
    }
}

/// Suggests one break after 90 minutes of blocking. A gap of 5 minutes without a block, or asleep, starts it again.
public struct BreakRule: Sendable {
    private var last: Tick?, blocked = 0.0, gap = 0.0, hasSuggested = false
    public init() {}

    public mutating func tick(_ t: Tick) -> Notice? {
        defer { last = t }
        guard let last else { return nil }
        let passed = max(0, t.continuous - last.continuous), slept = max(0, passed - max(0, t.awake - last.awake))
        if slept >= 300 { blocked = 0; gap = 0; hasSuggested = false; return nil }
        if last.end != nil { blocked += passed; gap = 0 } else { gap += passed }
        if gap >= 300 { blocked = 0; hasSuggested = false }
        guard blocked >= 5400, t.end != nil, !hasSuggested else { return nil }
        hasSuggested = true
        return .breakTime
    }
}
