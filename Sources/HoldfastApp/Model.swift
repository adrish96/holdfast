import Foundation
import HoldfastClient
import HoldfastCore

/// Everything the user can ask for from the menu bar panel. An action also tells its control from the others.
enum Action: Hashable { case start(Int), extend(Int), undoStart, undoAdd, otherLength, addSite, list, exit, status, help, fix, setup, quit }

/// One piece of the menu bar panel. Without an action it is only words.
struct Item: Equatable {
    /// `note`, `row`, `label` and `pill` sit in a card. The pills stand on the same line as the label before them.
    enum Kind { case sentence, note, row, label, pill, time, foot }
    var kind: Kind, title: String, action: Action? = nil, isEnabled = true
    /// The sentence, line by line. The last of three is grey.
    var lines: [String] = []
    /// At the right end of a time: when the block would end.
    var detail = ""
    /// What VoiceOver says, if it is more than the title, and what the pointer shows.
    var spoken = "", tip = ""
    static func sentence(_ lines: String...) -> Item { Item(kind: .sentence, title: lines.joined(separator: " "), lines: lines) }
}

/// The service's last answer, and when it came, so that seconds can be counted without asking again.
struct Details { let answer: Answer, at: Double }

/// What the app knows. Every word on the menu follows from this.
struct AppState {
    var block: CurrentBlock? = nil, details: Details? = nil, list: [Site], canReach = true, needsSetup = false
    var now: Double, steady: Double, zone = TimeZone.current

    private func left(_ seconds: Int?) -> Int? { seconds.map { max(0, Int((Double($0) - (steady - details!.at)).rounded(.up))) } }
    var undoStart: Int? { left(details?.answer.undoStart).flatMap { $0 > 0 ? $0 : nil } }
    var undoSite: Site? { guard let name = details?.answer.undoSite, left(details?.answer.undoSiteLeft) ?? 0 > 0 else { return nil }; return try? Site(name) }
    /// Seconds until the exit is ready, 0 when it is.
    var exitLeft: Int? { block == nil ? nil : left(details?.answer.exitLeft) }
    var isEnding: Bool { block != nil && details?.answer.state == .ending }
    func time(_ end: Double) -> String { Wording.time(end, zone) }

    /// Next to the icon, and what VoiceOver says.
    var title: (text: String, spoken: String) {
        guard let block, !isEnding else { return ("", "Holdfast, nothing blocked") }
        let minutes = Wording.minutesLeft(block.end, now)
        return ("\(minutes) min", "Holdfast, blocking, \(minutes) \(minutes == 1 ? "minute" : "minutes") left")
    }

    var menu: [Item] {
        func sites(_ count: Int) -> String { count == 1 ? "1 site" : "\(count) sites" }
        func row(_ title: String, _ action: Action) -> Item { Item(kind: .row, title: title, action: action) }
        let quit = "Quit Holdfast\(block == nil || isEnding ? "" : " (the block continues)")"
        let foot = [("Your list…", Action.list), ("Status…", .status), ("Help", .help)].map { Item(kind: .foot, title: $0, action: $1) }
            + [Item(kind: .foot, title: "Quit", action: .quit, spoken: quit, tip: quit)]
        if !canReach { return [.sentence("Holdfast can't reach its service."), row("How to fix this…", .fix)] + foot }

        var top: [Item] = []
        if !isEnding, let site = undoSite { top += [Item(kind: .note, title: "Added \(site.displayName)."), row("Undo adding \(site.displayName)", .undoAdd)] }
        if needsSetup { top.append(row("Finish setup…", .setup)) }
        guard let block else {
            let can = !list.isEmpty
            top += can ? [.sentence("Block \(sites(list.count)) for")] : [.sentence("Your list is empty."), row("Add a site…", .addSite)]
            top += [25, 50, 90].map { minutes in
                let until = can ? "until \(time(now + Double(minutes * 60)))" : ""
                return Item(kind: .time, title: "\(minutes) minutes", action: .start(minutes * 60), isEnabled: can, detail: until, spoken: can ? "\(minutes) minutes, \(until)" : "")
            }
            return top + [Item(kind: .time, title: "Other length…", action: .otherLength, isEnabled: can)] + foot
        }
        if isEnding { return top + [.sentence("The block has ended. Holdfast is still cleaning up.")] + foot }
        top.append(.sentence("Blocking \(sites(block.sites.count))", "until \(time(block.end)).", "\(Wording.minutesLeft(block.end, now)) min left."))
        if undoStart != nil { top.append(row("Undo", .undoStart)) }
        let room = details?.answer.room ?? Int.max
        top.append(Item(kind: .label, title: "Add time", isEnabled: room >= 900))
        top += [15, 30, 60].map { Item(kind: .pill, title: "\($0) min", action: .extend($0 * 60), isEnabled: $0 * 60 <= room, spoken: "Add \($0) min") }
        top.append(row("Add a site…", .addSite))
        switch exitLeft {
        case nil: top.append(row("Emergency exit…", .exit))
        case 0: top.append(row("Emergency exit: ready…", .exit))
        case let seconds?: top.append(row("Emergency exit: ready in \((seconds + 59) / 60) min…", .exit))
        }
        return top + foot
    }

    /// The emergency exit window, one step at a time.
    enum ExitStep: Equatable { case start, tooLate(String), waiting(Int), ready, done }
    var exitStep: ExitStep {
        guard let block, !isEnding else { return .done }
        switch exitLeft {
        case nil: return block.end - now < exitTime ? .tooLate(time(block.end)) : .start
        case 0: return .ready
        case let seconds?: return .waiting((seconds + 59) / 60)
        }
    }
}

/// The app's words for a refusal. Nil when there is nothing to say.
func problem(_ answer: Answer?, zone: TimeZone) -> String? {
    guard let answer else { return "Holdfast's service did not answer, so this may not have worked. Open Status to check." }
    let end = answer.end.map { Wording.time($0, zone) } ?? "the end of the block"
    switch answer.result {
    case .ok, .alreadyListed: return nil
    case .alreadyBlocking: return "A block is already running until \(end)."
    case .emptyList: return "Your list is empty. Add a site first."
    case .badLength: return "A block can last from 1 minute to \(Wording.longest)."
    case .hostsFile where answer.state == .ending: return "The last block is still being cleaned up. Open Status to see more."
    case .hostsFile: return "Nothing was changed, because the hosts file could not be changed. Check that /etc/hosts is an ordinary, unlocked file, then try again."
    case .cannotSave: return "Nothing was changed, because Holdfast could not save it. Check that your disk is not full, then try again."
    case .tooLong: return "A block can last \(Wording.longest) in total. You can add up to \(answer.room / 60) min."
    case .notBlocking: return "Nothing is blocked."
    case .badSite: return Wording.refusal(answer.refusal ?? .malformed, "")
    case .notListed: return "That site is not on your list."
    case .blocking: return "Sites can't be removed during a block. This one ends at \(end)."
    case .listFull: return "Your list is full. Remove a site first."
    case .undoTooLate: return "Undo works for 30 seconds only. You can still use the emergency exit."
    case .exitNotReady: return "The 10 minutes are not over yet."
    case .wrongSentence: return "That does not match yet. Check the capital letter and the full stop."
    }
}
