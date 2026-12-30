import Foundation
import HoldfastClient
import HoldfastCore
import HoldfastStatus

/// What the command prints and how it ends. Everything it needs comes from outside, so tests can check every message.
struct Command {
    struct Output: Equatable { var out = "", err = "", code: Int32 = 0 }

    var ask: (Client.Request, TimeInterval) -> Answer?
    var files = HoldfastFiles()
    var now: () -> Double = { Date().timeIntervalSince1970 }
    var zone = TimeZone.current
    var isRoot = getuid() == 0
    var isBraveOpen: () -> Bool = { BraveStatus.isBraveOpen() }
    /// Gives the extension a moment to answer after a change. Tests do not wait.
    var pause: (Double) -> Void = { Thread.sleep(forTimeInterval: $0) }

    static let known = ["start", "extend", "add", "remove", "list", "status", "erase", "stop", "help"]

    func run(_ arguments: [String]) -> Output {
        let word = arguments.first ?? "help", rest = Array(arguments.dropFirst())
        if word == "help", rest == ["limits"] { return say((["Known ways around Holdfast"] + Help.sections.last!.lines).joined(separator: "\n")) }
        if ["help", "--help", "-h"].contains(word) { return say(Self.help) }
        guard Self.known.contains(word) else { return refuse("Holdfast does not know \"\(Wording.safe(word))\". To see what it can do: holdfast help") }
        if isRoot { return refuse("Run this without sudo: \(Self.example[word] ?? "holdfast \(word)")") }
        guard files.isInstalled else { return refuse("Holdfast is not fully installed. In the Holdfast folder, run: make install") }
        switch word {
        case "start": return start(rest)
        case "extend": return extend(rest)
        case "add": return add(rest.joined(separator: " "))
        case "remove": return remove(rest.joined(separator: " "))
        case "list": return list()
        case "status": return rest == ["--json"] ? json() : status()
        case "erase": return erase()
        default: return stop()
        }
    }

    // MARK: Starting and adding time

    private func start(_ words: [String]) -> Output {
        guard words.first == "--for", words.count == 2 else { return refuse("Say how long to block for: holdfast start --for 50m") }
        guard let seconds = Self.parseLength(words[1]) else { return notALength(words[1]) }
        guard let answer = ask(.start(seconds: seconds), 5) else { return noAnswer }
        switch answer.result {
        case .ok:
            // With the extension on, open tabs switch by themselves.
            var isCovered = brave(answer.sites, true).normal == .full
            for _ in 0..<10 where !isCovered && isBraveOpen() { pause(0.1); isCovered = brave(answer.sites, true).normal == .full }
            return say("Blocking \(Wording.names(answer.sites)) until \(time(answer)).\(isCovered ? "" : "\nReload any of these sites you already have open.")")
        case .alreadyBlocking: return refuse("A block is already running until \(time(answer)). To add time: holdfast extend --by 10m")
        case .emptyList: return refuse("Your list is empty. Add a site first: holdfast add reddit.com")
        case .badLength: return refuse("A block can last from 1 minute to \(Wording.longest). Try: holdfast start --for 50m")
        case .hostsFile where answer.state != .ending: return refuse("The block did not start, because the hosts file could not be changed. Nothing is blocked. Check that /etc/hosts is an ordinary, unlocked file, then try again.")
        default: return other(answer)
        }
    }

    private func extend(_ words: [String]) -> Output {
        guard words.first == "--by", words.count == 2 else { return refuse("Say how much time to add: holdfast extend --by 10m") }
        // A minus sign is understood, so the refusal can say why.
        let text = words[1], isNegative = text.hasPrefix("-")
        guard let seconds = Self.parseLength(isNegative ? String(text.dropFirst()) : text) else { return notALength(text) }
        guard let answer = ask(.extend(seconds: isNegative ? -seconds : seconds), 5) else { return noAnswer }
        switch answer.result {
        case .ok: return say("Added \(seconds / 60) min. Blocking until \(time(answer)).")
        case .notBlocking: return refuse("Nothing is blocked. To start: holdfast start --for 50m")
        case .badLength: return refuse("You can only add time, 1 minute or more. The block still ends at \(time(answer)).")
        case .tooLong where answer.room >= 60:
            return refuse("A block can last \(Wording.longest) in total. You can add up to \(answer.room / 60) min. It still ends at \(time(answer)).")
        case .tooLong: return refuse("This block is already \(Wording.longest) long, which is the limit. It still ends at \(time(answer)).")
        default: return other(answer)
        }
    }

    /// Seconds in "50m", "1h" or "1h30m". Nil for anything else.
    static func parseLength(_ text: String) -> Int? {
        let bytes = Array(text.utf8), digits = UInt8(ascii: "0")...UInt8(ascii: "9")
        var index = 0
        func number() -> Int? {
            let start = index
            while index < bytes.count, digits.contains(bytes[index]) { index += 1 }
            return index > start && index - start <= 6 ? Int(String(decoding: bytes[start..<index], as: UTF8.self)) : nil
        }
        guard var value = number(), index < bytes.count else { return nil }
        var hours = 0
        if bytes[index] == UInt8(ascii: "h") {
            index += 1; hours = value
            if index == bytes.count { return hours * 3600 }
            guard let minutes = number(), minutes < 60, index < bytes.count else { return nil }
            value = minutes
        }
        guard bytes[index] == UInt8(ascii: "m"), index + 1 == bytes.count else { return nil }
        return hours * 3600 + value * 60
    }

    // MARK: The list

    private func add(_ typed: String) -> Output {
        guard let answer = ask(.add(typed), 5) else { return noAnswer }
        let site = try? Site(typed), name = site.map(Wording.full) ?? ""
        switch answer.result {
        case .ok where answer.state == .blocking:
            var text = "Added \(name). It is blocked until \(time(answer))."
            if let site, isBraveOpen(), brave([site.domain], true).normal != .full { text += "\nTo switch open tabs too, click the Holdfast button in Brave and allow \(site.displayName)." }
            return say(text)
        case .ok: return say("Added \(name). It will be blocked next time you start a block.")
        case .alreadyListed: return say("\(site?.displayName ?? "") is already on your list.")
        case .badSite: return refuse(Wording.refusal(answer.refusal ?? .malformed, typed))
        case .listFull: return refuse("Your list is full. Remove a site first.")
        default: return other(answer)
        }
    }

    private func remove(_ typed: String) -> Output {
        guard let answer = ask(.remove(typed), 5) else { return noAnswer }
        switch answer.result {
        case .ok: return say("Removed \((try? Site(typed)).map(Wording.full) ?? "") from your list.")
        case .blocking: return refuse("Sites can't be removed during a block. This one ends at \(time(answer)).")
        case .notListed: return refuse("\(Wording.safe(typed.isEmpty ? "That" : typed)) is not on your list. To see your list: holdfast list")
        default: return other(answer)
        }
    }

    private func list() -> Output {
        let sites = files.list
        if sites.isEmpty { return say("Your list is empty. To add a site: holdfast add reddit.com") }
        return say((["On your list:"] + sites.map(Wording.full)).joined(separator: "\n"))
    }

    private func erase() -> Output {
        guard let answer = ask(.erase, 5) else { return noAnswer }
        switch answer.result {
        case .ok: files.eraseUserFiles(); return say("Erased all Holdfast data. Your list is back to X, Reddit and LinkedIn.")
        case .blocking: return refuse("Nothing was erased, because a block is running. Try again after \(time(answer)).")
        default: return other(answer)
        }
    }

    // MARK: Status

    /// What is going on. Asks the service only when there is a block, so that looking never starts it.
    private func look() -> (state: StateName, sites: [String], end: Double?, health: Health) {
        guard let current = files.current else { return (.idle, [], nil, .ok) }
        if let answer = ask(.status, 2) { return (answer.state, answer.sites, answer.end, answer.health) }
        // The block may have ended while we asked.
        return files.current == nil ? (.idle, [], nil, .ok) : (.blocking, current.sites, current.end, .notRunning)
    }

    private func status() -> Output {
        let (state, sites, end, health) = look(), count = files.list.count
        guard state != .idle, let end else {
            let line = "Nothing is blocked. \(count) \(count == 1 ? "site is" : "sites are") on your list."
            return say(([line] + Wording.browsers(brave(files.list.map(\.domain), false), isBlocking: false)).joined(separator: "\n"))
        }
        var lines = ["Blocking \(Wording.names(sites)) until \(Wording.time(end, zone)). \(Wording.minutesLeft(end, now())) min left."]
        switch health {
        case .ok: break
        case .notRunning: lines.append("Needs attention: the service is not running, so the block may not end by itself. Restart the Mac. If sites are still blocked after \(Wording.time(end, zone)), run: \(Wording.rescue)")
        case .hostsNotBlocking: lines.append("Needs attention: the hosts file could not be changed, so some sites may open. Check that /etc/hosts is an ordinary, unlocked file. Holdfast keeps trying.")
        case .cannotSave: lines.append("Needs attention: the block could not be saved, so restarting the Mac may end it early. Check that your disk is not full. Holdfast keeps trying.")
        case .hostsNotClean: break
        }
        lines += Wording.browsers(brave(sites, true), isBlocking: true)
        if state == .ending { lines = ["The block has ended, but the hosts file could not be cleaned. Holdfast is still trying. To fix it now, run: \(Wording.rescue)"] }
        return say(lines.joined(separator: "\n"))
    }

    private func json() -> Output {
        let (state, sites, end, health) = look()
        var date = "null"
        if let end {
            let format = ISO8601DateFormatter(); format.timeZone = zone; format.formatOptions = [.withInternetDateTime]
            date = "\"\(format.string(from: Date(timeIntervalSince1970: end)))\""
        }
        // Site names contain only letters, digits, dots and hyphens, so they need no escaping.
        return say(#"{"state":"\#(state.rawValue)","sites":[\#(sites.map { "\"\($0)\"" }.joined(separator: ","))],"end":\#(date),"health":"\#(health.rawValue)"}"#)
    }

    private func stop() -> Output {
        guard files.current != nil else { return say("Nothing is blocked.") }
        return refuse("A block can't be stopped at once. For a way out, choose Emergency exit in the Holdfast menu. It takes 10 minutes.")
    }

    private func brave(_ domains: [String], _ isBlocking: Bool) -> BraveStatus {
        files.brave(for: domains.compactMap { try? Site($0) }, isBlocking: isBlocking, isOpen: isBraveOpen(), now: now())
    }

    // MARK: Words

    private func time(_ answer: Answer) -> String { answer.end.map { Wording.time($0, zone) } ?? "the end of the block" }
    private func say(_ text: String) -> Output { Output(out: text + "\n") }
    private func refuse(_ text: String) -> Output { Output(err: text + "\n", code: 1) }
    private func notALength(_ typed: String) -> Output { refuse("\"\(Wording.safe(typed))\" is not a length of time. Use minutes or hours, like 50m or 1h30m.") }
    private var noAnswer: Output { refuse("Holdfast's service did not answer, so this may not have worked. Check with: holdfast status") }
    private func other(_ answer: Answer) -> Output {
        switch answer.result {
        case .hostsFile where answer.state == .ending: return refuse("The last block is still being cleaned up. Check with: holdfast status")
        case .hostsFile: return refuse("Nothing was changed, because the hosts file could not be changed. Check that /etc/hosts is an ordinary, unlocked file, then try again.")
        case .cannotSave: return refuse("Nothing was changed, because Holdfast could not save it. Check that your disk is not full, then try again.")
        default: return noAnswer
        }
    }

    static let example = ["start": "holdfast start --for 50m", "extend": "holdfast extend --by 10m", "add": "holdfast add example.com", "remove": "holdfast remove example.com"]
    static let help = """
        Holdfast blocks distracting sites for a time you set.

          holdfast start --for 50m      Block your list. 1 minute to \(Wording.longest).
          holdfast extend --by 10m      Add time to the running block.
          holdfast add example.com      Add a site. Works during a block.
          holdfast remove example.com   Remove a site when nothing is blocked.
          holdfast list                 Show your list.
          holdfast status               Show what is blocked. Add --json for scripts.
          holdfast erase                Delete all Holdfast data when nothing is blocked.

        To end a block early, choose Emergency exit in the Holdfast menu. It takes 10 minutes.
        If Holdfast itself is stuck, run:
          \(Wording.rescue)
        To see the known ways around Holdfast: holdfast help limits
        """
}
