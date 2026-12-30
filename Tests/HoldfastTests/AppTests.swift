import AppKit
import Testing
@testable import HoldfastApp
@testable import HoldfastClient
@testable import HoldfastCore
@testable import HoldfastStatus
@testable import holdfast
@testable import holdfastd

/// The real app logic and windows, never shown on screen, talking to the real service logic on a pretend Mac. It is 14:00:00.4.
@MainActor final class Desk {
    let mac: FakeMac
    private(set) var app: Controller!
    var asked = 0, answers = true, isBraveOpen = false
    /// Trouble that the service would report.
    var health: Health?, isEnding = false
    /// What the app sent to macOS: notifications, copied texts, and how often it asked for permission.
    var said: [String] = [], copied: [String] = [], permissionAsked = 0
    /// What came to the screen, and what VoiceOver was told. Whether Finder made Holdfast active, and where the icon is.
    var presented: [String] = [], onScreen: Set<ObjectIdentifier> = [], spoken: [String] = [], cameAlone = false, unlit = 0, steppedBack = 0, isActive = false, icon: (place: NSRect, screen: NSRect)?
    let domain = "local.holdfast.test.\(UUID().uuidString.prefix(8))"

    /// - Parameter isNew: nothing has been set up yet, so Brave's extension has never reported.
    init(list: String? = nil, isNew: Bool = false) throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        mac = try FakeMac(); mac.wall = 1_800_021_600.4
        if let list { try mac.write("list.json", list) }
        let user = mac.folder.appending(path: "user"); try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        if !isNew { try Data("[]".utf8).write(to: user.appending(path: "status.json")) }
        launchApp()
    }
    isolated deinit { UserDefaults.standard.removePersistentDomain(forName: domain) }
    func launchApp() {
        var world = World(send: { [unowned self] request, reply in
            asked += 1; guard answers else { return reply(nil) }
            var answer = serve(request); if let health { answer.health = health }; if isEnding { answer.state = .ending; answer.health = .hostsNotClean }
            reply(answer)
        })
        world.files.data = mac.folder.appending(path: "data").path; world.files.service = mac.folder.path; world.files.user = mac.folder.appending(path: "user").path
        world.now = { [mac] in mac.wall }; world.steady = { [mac] in mac.continuous }; world.zone = TimeZone(identifier: "UTC")!
        world.isBraveOpen = { [weak self] in self?.isBraveOpen ?? false }; world.showsWindows = false; world.screen = { _ in NSRect(x: 0, y: 0, width: 1440, height: 1400) }
        world.awake = { [mac] in mac.continuous }; world.settings = Settings(store: UserDefaults(suiteName: domain)); world.otherBrowsers = { [] }
        world.notify = { [unowned self] in said.append("\($0): \($1)") }; world.copy = { [unowned self] in copied.append($0) }
        world.askToNotify = { [unowned self] then in permissionAsked += 1; then() }; world.isRefused = { $0(false) }
        // Weak: a page left open keeps its app, and hears the signs that other tests post.
        world.present = { [weak self] window, keyboard in self?.cameAlone = self?.onScreen.subtracting([ObjectIdentifier(window)]).isEmpty ?? false; self?.onScreen.insert(ObjectIdentifier(window)); self?.presented.append("\(window.title)\(keyboard ? ", keyboard" : "")") }; world.takeAway = { [weak self] in self?.onScreen.remove(ObjectIdentifier($0)) }; world.speak = { [weak self] in self?.spoken.append($1) }; world.stepBack = { [weak self] in self?.steppedBack += 1 }; world.unlight = { [weak self] _ in self?.unlit += 1 }; world.isActive = { [weak self] in self?.isActive ?? false }; world.icon = { [weak self] _ in self?.icon }
        app = Controller(world: world)
    }
    func serve(_ request: Client.Request) -> Answer {
        let service = mac.service!
        switch request {
        case .start(let seconds): return service.start(seconds: seconds)
        case .extend(let seconds): return service.extend(seconds: seconds)
        case .add(let site): return service.add(site)
        case .remove(let site): return service.remove(site)
        case .erase: return service.erase()
        case .undoStart: return service.undoStart()
        case .undoAdd: return service.undoAdd()
        case .requestExit: return service.requestExit()
        case .cancelExit: return service.cancelExit()
        case .confirmExit(let sentence): return service.confirmExit(sentence)
        case .status: return service.status()
        }
    }
    func pass(_ seconds: Int) { mac.pass(seconds); app.refresh() }
    /// Lets the half second go by in which buttons do nothing after a change.
    func rest() { mac.wall += 0.6; mac.continuous += 0.6 }

    /// Opens the panel as a click on the icon does, and reads what it draws.
    func menu() -> [String] { app.openMenu(); defer { app.closeMenu(); settle() }; return drawn() }
    /// A person needs longer than the half second in which a page that has just come does nothing.
    private func settle() { if !app.panels.isEmpty { rest() } }
    /// Reads the open panel, without opening it.
    func drawn() -> [String] { (app.menu?.pieces ?? []).flatMap { [$0.words.string.replacingOccurrences(of: "\n", with: " "), $0.detail.string] }.filter { !$0.isEmpty } }
    /// Opens the panel and chooses a control by its words. False if it is missing or disabled.
    @discardableResult func choose(_ title: String) -> Bool { app.openMenu(); defer { app.closeMenu(); settle() }; return piece(title)?.choose() ?? false }
    /// A control of the open panel.
    func piece(_ title: String) -> MenuPiece? { app.menu?.pieces.first { $0.item.title == title } }
    func panel<T: Panel>(_ kind: T.Type) -> T? { app.panels.last { $0 is T } as? T }
}

extension Panel {
    /// macOS draws a label twice in such a picture, once for the field and once for a view inside it. The screen shows it once.
    func withoutSecondLabels(_ draw: () -> Void) {
        func inner(_ view: NSView) -> [NSView] { view.subviews.flatMap { "\(Swift.type(of: $0))" == "NSTextFieldSimpleLabel" ? [$0] : inner($0) } }
        let second = inner(column).map { ($0, $0.superview) }; second.forEach { $0.0.removeFromSuperview() }; draw(); second.forEach { $0.1?.addSubview($0.0) }
    }
    private func all(in view: NSView) -> [NSView] { view.subviews.flatMap { $0.isHidden ? [] : [$0] + all(in: $0) } }
    var views: [NSView] { all(in: column) }
    /// What a person reads, from top to bottom.
    /// A row with a mark is one line, "Name: Detail". The rows of a table have their own tests.
    var words: [String] {
        func read(_ view: NSView) -> [String] {
            view.subviews.flatMap { sub -> [String] in
                if sub.isHidden || sub is NSTableView || sub is NSTableHeaderView { return [] }
                if let button = sub as? NSButton { return [button.title] }
                if let label = sub as? NSTextField { return label.isEditable ? [] : [label.stringValue] }
                return sub is Row && sub.subviews.contains { $0 is NSImageView } ? [read(sub).joined(separator: ": ")] : read(sub)
            }
        }
        return read(column).filter { !$0.isEmpty }
    }
    func press(_ title: String) { let found = views.compactMap { $0 as? KeyButton }.first { $0.title == title }; #expect(found?.isEnabled == true, "no button \(title)"); found?.pressed() }
    /// Types with key presses, one at a time.
    func type(_ text: String) {
        for character in text {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: String(character), charactersIgnoringModifiers: String(character), isARepeat: false, keyCode: 0)!
            window.firstResponder?.keyDown(with: event)
        }
    }
    func set(_ field: NSTextField, _ text: String) { field.stringValue = text; (self as? NSTextFieldDelegate)?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field)) }
}

private let tail = ["Your list…", "Status…", "Help", "Quit"]
private let going = ["Add time", "15 min", "30 min", "60 min", "Add a site…", "Emergency exit…"]

@MainActor @Suite(.serialized) struct AppMenu {
    @Test func R301_exactMenus() throws {
        let desk = try Desk()
        #expect(desk.menu() == ["Block 3 sites for", "25 minutes", "until 14:26", "50 minutes", "until 14:51", "90 minutes", "until 15:31", "Other length…"] + tail)
        #expect(desk.app.state.title == ("", "Holdfast, nothing blocked"))
        #expect(desk.choose("50 minutes"))
        #expect(desk.menu() == ["Blocking 3 sites until 14:51. 51 min left.", "Undo"] + going + tail); #expect(desk.app.state.title == ("51 min", "Holdfast, blocking, 51 minutes left"))
        desk.pass(31); #expect(desk.menu() == ["Blocking 3 sites until 14:51. 50 min left."] + going + tail)
        desk.app.ask(.add("example.com")); #expect(desk.menu() == ["Added example.com.", "Undo adding example.com", "Blocking 4 sites until 14:51. 50 min left."] + going + tail)
        desk.pass(31); #expect(desk.menu().first == "Blocking 4 sites until 14:51. 49 min left.")
        desk.app.ask(.requestExit); #expect(desk.menu().contains("Emergency exit: ready in 10 min…")); desk.pass(200); #expect(desk.menu().contains("Emergency exit: ready in 7 min…"))
        desk.pass(400); #expect(desk.menu().contains("Emergency exit: ready…"))
        desk.pass(3000); #expect(desk.menu().first == "Block 4 sites for")
    }

    @Test func R301_otherMenus() throws {
        let empty = try Desk(list: "[]")
        #expect(empty.menu() == ["Your list is empty.", "Add a site…", "25 minutes", "50 minutes", "90 minutes", "Other length…"] + tail); #expect(!empty.choose("25 minutes"))
        let one = try Desk(list: #"["reddit.com"]"#); #expect(one.menu().first == "Block 1 site for")
        let gone = try Desk(); #expect(gone.choose("25 minutes")); gone.answers = false; _ = gone.menu()
        #expect(gone.app.state.menu.map(\.title).prefix(2) == ["Holdfast can't reach its service.", "How to fix this…"])
        let missing = try Desk(); missing.app.world.files.service = "/nowhere"; #expect(missing.menu().first == "Holdfast can't reach its service."); #expect(missing.choose("How to fix this…"))
        #expect(missing.panel(MessagePanel.self)?.words == ["Holdfast may not be fully installed.", "In the Holdfast folder, run: make install. If sites are stuck, run: sudo /usr/local/libexec/holdfast/rescue.sh", "Done"])
    }

    @Test func R301_matchesCommand() throws {
        let desk = try Desk(); #expect(desk.choose("90 minutes")); var command = Command(ask: { request, _ in desk.serve(request) })
        command.files = desk.app.world.files; command.now = { desk.mac.wall }; command.zone = desk.app.world.zone; command.isRoot = false; command.isBraveOpen = { false }
        let end = desk.mac.record!.end
        for left in [5000, 3601, 3600, 3599, 600, 61, 60, 59, 30, 1] {
            desk.pass(Int(end - desk.mac.wall) - left); let minutes = Wording.minutesLeft(end, desk.mac.wall)
            #expect(desk.app.state.title.text == "\(minutes) min"); #expect(command.run(["status"]).out.contains(" \(minutes) min left."))
        }
    }

    @Test func R301_doesNotWakeService() throws {
        let desk = try Desk(); for _ in 0..<5 { _ = desk.menu(); desk.pass(40) }; #expect(desk.choose("Your list…")); #expect(desk.choose("Status…")); #expect(desk.choose("Other length…")); #expect(desk.asked == 0)
    }

    @Test func R302_twoClicks() throws {
        for (title, seconds) in [("25 minutes", 1500.0), ("50 minutes", 3000), ("90 minutes", 5400)] { let desk = try Desk(); #expect(desk.choose(title)); #expect(desk.mac.record!.end - desk.mac.record!.start == seconds); #expect(desk.app.panels.isEmpty) }
        let desk = try Desk(); #expect(desk.choose("Other length…")); let panel = try #require(desk.panel(LengthPanel.self))
        #expect(panel.words == ["Block 3 sites for how long?", "hours", "minutes", "From 1 minute to 12 hours.", "Start", "Cancel"])
        panel.set(panel.hours, "1"); panel.set(panel.minutes, "15"); panel.press("Start"); #expect(desk.mac.record!.end - desk.mac.record!.start == 4500); #expect(desk.app.panels.isEmpty)
    }

    @Test func R302_customLimits() throws {
        let desk = try Desk(); #expect(desk.choose("Other length…")); let panel = try #require(desk.panel(LengthPanel.self))
        for (hours, minutes, works) in [("", "0", false), ("", "1", true), ("12", "", true), ("12", "1", false), ("", "", false), ("", "-5", false), ("a", "5", false), ("", "99999", false), ("0", "720", true), ("٣", "", false)] {
            panel.set(panel.hours, hours); panel.set(panel.minutes, minutes); #expect(panel.startButton.isEnabled == works, "\(hours):\(minutes)")
        }
        #expect(desk.mac.record == nil)
    }

    @Test func addTime() throws {
        let desk = try Desk(); #expect(desk.choose("50 minutes")); let end = desk.mac.record!.end; #expect(desk.choose("15 min")); #expect(desk.mac.record!.end == end + 900)
        let full = try Desk(); full.app.ask(.start(seconds: 43_200 - 1200)); #expect(!full.choose("30 min")); #expect(full.choose("15 min")); #expect(!full.choose("15 min"))
    }
}

@MainActor @Suite(.serialized) struct AppSites {
    @Test func R303_suggestsWholeSite() throws {
        for (typed, site) in ["https://www.linkedin.com/messaging/": "linkedin.com", "https://m.youtube.com/watch?v=1": "youtube.com", "bbc.co.uk/news": "bbc.co.uk", "https://news.bbc.co.uk/": "bbc.co.uk",
                              "http://user@old.reddit.com:443/r/all?x=1#y": "reddit.com", " X.com ": "x.com", "https://uk.linkedin.com/in/a": "linkedin.com", "foo.co.uk": "foo.co.uk", "www.foo.com.au": "foo.com.au",
                              "someone.github.io/blog": "someone.github.io", "a.b.substack.com": "b.substack.com", "HTTPS://WWW.EXAMPLE.COM./": "example.com", "example.com\n": "example.com"] {
            #expect(try Suggest.site(from: typed).domain == site, "\(typed)")
        }
        for (typed, reason) in ["co.uk": Refusal.bareEnding, "https://com/": .bareEnding, "support.apple.com": .protected, "https://www.icloud.com/mail": .protected, "127.0.0.1/x": .ipAddress, "http://10.0.0.1:8080/": .ipAddress, "http://[::1]/": .ipAddress,
                                "javascript:alert(1)": .malformed, "file:///etc/hosts": .malformed, "ftp://example.com": .malformed, "this is a paragraph of text. It has two sentences": .malformed, "": .malformed, "*.reddit.com": .wildcard] {
            #expect(throws: reason, "\(typed)") { try Suggest.site(from: typed) }
        }
    }

    @Test func R303_nothingWithoutConfirming() throws {
        let desk = try Desk(); #expect(desk.choose("50 minutes")); #expect(desk.choose("Add a site…")); let panel = try #require(desk.panel(ListPanel.self)); let before = desk.mac.everything
        let start = ["3 sites are on your list.", "You can remove sites when the block ends at 14:51.", "Paste an address or type a site"]
        #expect(panel.words == start + ["Add"]); #expect(!panel.addButton.isEnabled)
        panel.set(panel.field, "https://m.youtube.com/watch?v=1"); #expect(panel.words == start + ["This adds all of youtube.com to your list.", "Add youtube.com"])
        panel.set(panel.field, "https://www.reddit.com/r/all"); #expect(panel.words.contains("Reddit is already on your list.")); #expect(!panel.addButton.isEnabled)
        panel.set(panel.field, "co.uk"); #expect(panel.words.contains("\"co.uk\" is not a full site name. Use the full name, like reddit.com.")); #expect(!panel.addButton.isEnabled)
        panel.window.cancelOperation(nil); #expect(desk.mac.everything == before); #expect(desk.app.panels.isEmpty)
    }

    @Test func R303_addDuringBlock() throws {
        let desk = try Desk(); #expect(desk.choose("50 minutes")); #expect(desk.choose("Add a site…")); let panel = try #require(desk.panel(ListPanel.self))
        panel.set(panel.field, "https://example.com/a"); panel.press("Add example.com"); #expect(desk.mac.hosts.contains("0.0.0.0 example.com")); #expect(desk.mac.current?.sites.last == "example.com")
        #expect(panel.words == ["4 sites are on your list.", "Added example.com. One more step in Brave: click the Holdfast button and allow example.com. Until then, new visits are blocked, but open tabs do not switch.", "Undo adding example.com",
                                "You can remove sites when the block ends at 14:51.", "Paste an address or type a site", "Add"])
        #expect(desk.choose("Undo adding example.com")); #expect(!desk.mac.hosts.contains("example.com"))
    }

    @Test func R303_removeDisabled() throws {
        let desk = try Desk(); #expect(desk.choose("Your list…")); var panel = try #require(desk.panel(ListPanel.self)); #expect(!panel.removeButton.isEnabled)
        #expect(panel.table.numberOfRows == 3); let row = try #require(panel.tableView(panel.table, viewFor: nil, row: 0) as? SiteCell); #expect([row.name.stringValue, row.addresses.stringValue] == ["X", "x.com, twitter.com"])
        panel.table.selectRowIndexes([1], byExtendingSelection: false); #expect(panel.removeButton.isEnabled); panel.press("Remove"); #expect(desk.mac.list == ["x.com", "linkedin.com"]); #expect(panel.table.numberOfRows == 2)
        #expect(desk.choose("50 minutes")); #expect(desk.choose("Your list…")); panel = try #require(desk.panel(ListPanel.self)); panel.table.selectRowIndexes([0], byExtendingSelection: false); #expect(!panel.removeButton.isEnabled); #expect(panel.words.contains("You can remove sites when the block ends at 14:51."))
        let before = desk.mac.everything; panel.remove(); #expect(desk.mac.everything == before)
        desk.pass(3010); #expect(!panel.words.contains { $0.hasPrefix("You can remove") }); #expect(panel.removeButton.isEnabled)
    }

    @Test func R304_undoFromMenu() throws {
        let desk = try Desk(); #expect(desk.choose("50 minutes")); desk.pass(10); #expect(desk.choose("Undo")); #expect(desk.mac.isClean); #expect(desk.app.state.block == nil)
        #expect(desk.choose("50 minutes")); desk.pass(35); #expect(!desk.menu().contains("Undo")); desk.app.perform(.undoStart)
        #expect(desk.panel(MessagePanel.self)?.words == ["Undo works for 30 seconds only.", "You can still use the emergency exit.", "Done"]); #expect(desk.mac.record != nil)
    }
}

@MainActor @Suite(.serialized) struct AppExit {
    private func ready() throws -> (Desk, ExitPanel) {
        let desk = try Desk(); #expect(desk.choose("90 minutes")); desk.pass(40); #expect(desk.choose("Emergency exit…")); let panel = try #require(desk.panel(ExitPanel.self))
        panel.press("Start the wait"); desk.pass(600); #expect(panel.step == .ready); return (desk, panel)
    }

    @Test func R305_everyStep() throws {
        let desk = try Desk(); #expect(desk.choose("90 minutes")); desk.pass(40); #expect(desk.choose("Emergency exit…")); let panel = try #require(desk.panel(ExitPanel.self))
        #expect(panel.words == ["You can end this block in 10 minutes.", "Sites stay blocked until then.", "Keep blocking", "Start the wait"]); panel.press("Start the wait")
        #expect(panel.words == ["You can end this block in 10 min.", "Sites stay blocked until then. The wait goes on when this closes.", "Cancel the exit", "Close"]); desk.pass(200)
        #expect(panel.words.prefix(2) == ["You can end this block in 7 min.", "Sites stay blocked until then. The wait goes on when this closes."]); #expect(desk.mac.blocks(Site.defaults)); panel.press("Close"); #expect(desk.app.panels.isEmpty)
        desk.pass(400); #expect(desk.choose("Emergency exit: ready…")); let again = try #require(desk.panel(ExitPanel.self))
        #expect(again.words == ["Type this sentence.", "There is no hurry. This stays ready until the block ends.", "Cancel the exit", "End the block"]); #expect(again.sentence.parts == Typing("", of: "I am choosing to stop working now.")); #expect(again.sentence.parts.next == "I am choosing to stop working now.")
        again.window.makeFirstResponder(again.sentence); again.type("I am choosing to stop working now"); again.press("End the block"); #expect(again.words.contains("That does not match yet. Check the capital letter and the full stop.")); #expect(desk.mac.record != nil)
        #expect(again.endButton.keyEquivalent == ""); again.type("."); #expect(again.endButton.keyEquivalent == "\r"); again.press("End the block")
        #expect(desk.mac.isClean); #expect(again.words == ["The block has ended.", "Done"]); again.press("Done"); #expect(desk.app.panels.isEmpty)
    }

    @Test func R305_typedSentenceOnly() throws {
        let (desk, panel) = try ready(), refused = "Please type the sentence. Pasting is turned off here."
        panel.window.makeFirstResponder(panel.sentence); let editor = try #require(panel.window.firstResponder as? TypedOnlyEditor); #expect(editor === panel.editor)
        let board = NSPasteboard(name: .init("holdfast-test")); board.clearContents(); board.setString(exitSentence, forType: .string)
        let anywhere = NSRange(location: NSNotFound, length: 0)
        let tricks: [(String, () -> Void)] = [
            ("paste", { editor.paste(nil) }), ("paste as text", { editor.pasteAsPlainText(nil) }), ("Services or drag", { _ = editor.readSelection(from: board) }), ("Services by type", { _ = editor.readSelection(from: board, type: .string) }),
            ("dictation or replacement", { editor.insertText(exitSentence, replacementRange: anywhere) }), ("one character without a key", { editor.insertText("I", replacementRange: anywhere) }),
            ("Accessibility on the editor", { editor.setAccessibilityValue(exitSentence) }), ("Accessibility on the field", { panel.sentence.setAccessibilityValue(exitSentence) }),
        ]
        for (name, trick) in tricks { panel.tell(panel.note, ""); trick(); #expect(editor.string == "", "\(name)"); #expect(panel.words.contains(refused), "\(name)") }
        #expect(editor.registeredDraggedTypes.isEmpty); #expect(editor.validRequestor(forSendType: nil, returnType: .string) == nil)
        for flag in [editor.isAutomaticTextReplacementEnabled, editor.isAutomaticSpellingCorrectionEnabled, editor.isContinuousSpellCheckingEnabled, editor.allowsUndo] { #expect(!flag) }
        for wrong in ["", "i am choosing to stop working now."] { editor.string = ""; panel.type(wrong); panel.confirm(); #expect(desk.mac.record != nil) }
        editor.string = ""; panel.type("  I am choosing to stop working now. "); panel.confirm(); #expect(desk.mac.isClean)
    }

    @Test func R305_cancelFromWindow() throws {
        let (desk, panel) = try ready(); let end = desk.mac.record?.end; panel.press("Cancel the exit"); #expect(desk.mac.record?.end == end); #expect(desk.mac.record?.exitWait == nil); #expect(desk.app.panels.isEmpty); #expect(desk.menu().contains("Emergency exit…"))
    }

    @Test func R305_endsFirst() throws {
        let desk = try Desk(); desk.app.ask(.start(seconds: 660)); desk.pass(120); #expect(desk.choose("Emergency exit…")); let panel = try #require(desk.panel(ExitPanel.self))
        #expect(panel.words == ["This block ends by itself at 14:12, before a 10-minute wait would be over.", "Keep blocking"]); desk.pass(600); #expect(panel.words == ["The block has ended.", "Done"])
    }

    /// The app is closed and opened again: the service still knows.
    @Test func R305_staysReadyWithoutApp() throws {
        let (desk, _) = try ready(); desk.launchApp(); desk.pass(1800); #expect(desk.choose("Emergency exit: ready…")); let panel = try #require(desk.panel(ExitPanel.self)); panel.window.makeFirstResponder(panel.sentence); panel.type(exitSentence); panel.press("End the block"); #expect(desk.mac.isClean)
    }
}

@MainActor @Suite(.serialized) struct AppAccess {
    /// Keeps the pretend Macs of some windows alive.
    static var others: [Desk] = []
    /// Every window in every state that looks different.
    static func everyPanel(_ desk: Desk) -> [(String, Panel)] {
        var found: [(String, Panel)] = []
        func open(_ name: String, _ action: Action) { desk.app.perform(action); found.append((name, desk.app.panels.last!)); desk.app.panelLeft(desk.app.panels.last!) }
        open("length", .otherLength); open("list", .list); open("add", .addSite); open("message", .fix); open("status", .status); open("help", .help)
        desk.app.open(CountsPanel(app: desk.app)); found.append(("counts empty", desk.app.panels.last!)); desk.app.panelLeft(desk.app.panels.last!)
        for _ in 0..<3 { desk.app.counts.add(Site.defaults[1]) }; desk.app.open(CountsPanel(app: desk.app)); found.append(("counts", desk.app.panels.last!)); desk.app.panelLeft(desk.app.panels.last!)
        desk.app.counts.turn(on: false); open("counts off", .status); let asking = CountsPanel(app: desk.app); found[found.count - 1] = ("counts off", asking); let question = CountsPanel(app: desk.app); question.press("Delete all counts…"); found.append(("counts question", question)); desk.app.counts.turn(on: true)
        for step in SetupPanel.Step.allCases { let setup = SetupPanel(app: desk.app); while setup.step != step, setup.step != .finished { setup.go(1) }; if setup.step == step { found.append(("setup \(step)", setup)) } }
        if let list = found[2].1 as? ListPanel { list.set(list.field, "https://m.youtube.com/watch?v=1") }
        func other(_ name: String, _ list: String?, _ action: Action, _ change: (Desk, Panel) -> Void) { let desk = try! Desk(list: list); others.append(desk); desk.app.perform(action); let panel = desk.app.panels.last!; change(desk, panel); found.append((name, panel)) }
        other("list empty", "[]", .list) { _, _ in }
        other("list added", nil, .list) { _, panel in let list = panel as! ListPanel; list.set(list.field, "example.com"); list.press("Add example.com"); list.table.selectRowIndexes([1], byExtendingSelection: false) }
        for (name, typed) in [("exit half typed", "I am choosing"), ("exit wrong letter", "I am chosing")] { other(name, nil, .exit) { desk, _ in desk.app.ask(.start(seconds: 5400)); desk.pass(40); desk.app.ask(.requestExit); desk.pass(600); let panel = desk.app.panels.last as! ExitPanel; panel.window.makeFirstResponder(panel.sentence); panel.type(typed) } }
        other("exit too late", nil, .exit) { desk, _ in desk.app.ask(.start(seconds: 300)); desk.pass(40) }
        other("exit done", nil, .exit) { _, _ in }
        other("status trouble", nil, .status) { desk, _ in desk.app.ask(.start(seconds: 5400)); desk.pass(40); desk.answers = false; desk.app.askStatus() }
        desk.app.ask(.start(seconds: 5400)); desk.pass(40); open("status in a block", .status); open("list in a block", .list); open("exit", .exit); desk.app.ask(.requestExit); open("exit waiting", .exit); desk.pass(600); open("exit ready", .exit)
        return found
    }

    @Test func R309_everyControlNamed() throws {
        for (name, panel) in Self.everyPanel(try Desk()) {
            let controls = Panel.controls(in: panel.column); #expect(!controls.isEmpty, "\(name)"); #expect(!panel.window.title.isEmpty)
            for control in controls { let spoken = (control as? NSControl)?.spokenName ?? ""; #expect(spoken != "", "\(name): \(type(of: control))") }
            // Tab goes through all of them and comes back, with macOS's default keyboard setting.
            panel.window.recalculateKeyViewLoop(); var reached: Set<ObjectIdentifier> = [], view: NSView? = controls.first
            for _ in 0...controls.count { if let now = view { reached.insert(ObjectIdentifier(now)); view = now.nextValidKeyView } }
            for control in controls { #expect(reached.contains(ObjectIdentifier(control)), "\(name): \((control as? NSButton)?.title ?? "\(type(of: control))") is not reached with Tab") }
        }
    }

    @Test func R309_escapeCloses() throws {
        let desk = try Desk()
        for action in [Action.otherLength, .list, .addSite, .fix] { desk.app.perform(action); let panel = desk.app.panels.last!; panel.window.cancelOperation(nil); #expect(!desk.app.panels.contains { $0 === panel }, "\(action)") }
    }

    /// Saves a picture of every window, light, dark and with larger fonts, and checks that no text is cut off.
    @Test func R309_lightAndDark() throws {
        let folder = Project.root.appending(path: "build/pictures"); try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { Panel.fontScale = 1 }
        for scale in [1.0, 1.5] {
            Panel.fontScale = scale
            for (name, panel) in Self.everyPanel(try Desk()) {
                for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                    panel.window.appearance = NSAppearance(named: appearance); panel.column.layoutSubtreeIfNeeded(); panel.window.setContentSize(panel.column.fittingSize); panel.column.layoutSubtreeIfNeeded()
                    for label in panel.views.compactMap({ $0 as? NSTextField }) where !label.isEditable && !(label.superview is NSTableCellView) && !label.stringValue.isEmpty {
                        let needed = label.sizeThatFits(NSSize(width: label.frame.width, height: .greatestFiniteMagnitude)); #expect(label.frame.height + 1 >= needed.height, "\(name): \(label.stringValue) is cut off")
                        #expect(label.convert(label.bounds, to: panel.column).maxX <= panel.column.bounds.maxX + 1, "\(name): \(label.stringValue)")
                    }
                    for button in panel.views.compactMap({ $0 as? NSButton }) { #expect(button.frame.width + 1 >= button.intrinsicContentSize.width, "\(name): \(button.title)") }
                    let size = panel.column.bounds.size, picture = try #require(panel.column.bitmapImageRepForCachingDisplay(in: panel.column.bounds)); #expect(size.width < 700 && size.height < (scale > 1 ? 1400 : 900), "\(name) is \(size)")
                    let image = NSImage(size: size); panel.withoutSecondLabels { panel.column.cacheDisplay(in: panel.column.bounds, to: picture) }; image.addRepresentation(picture)
                    let flat = NSImage(size: size, flipped: false) { rect in NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance { NSColor.windowBackgroundColor.setFill(); rect.fill(); image.draw(in: rect) }; return true }
                    if let data = flat.tiffRepresentation, let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) { try png.write(to: folder.appending(path: "\(name.replacingOccurrences(of: " ", with: "-"))-\(mode)\(scale > 1 ? "-large" : "").png")) }
                }
            }
        }
    }

    /// Only macOS's own colours, so every mode and contrast setting works.
    @Test func R309_systemColoursOnly() throws {
        for file in try Project.files(in: ["Sources/HoldfastApp"]) {
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(text.firstMatch(of: /NSColor\(|#colorLiteral|CGColor\(|\.(red|white|black|blue|gray|green)\b/) == nil, "\(file.lastPathComponent)")
        }
    }
}
