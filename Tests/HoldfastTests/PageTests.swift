import AppKit
import Testing
@testable import HoldfastApp
@testable import HoldfastClient
@testable import HoldfastCore
@testable import HoldfastStatus
@testable import holdfastd

/// Every page opens under the icon and closes by itself (docs/plan/chunk-14.md). Built, laid out and used, never shown.
private let places = NSWorkspace.shared.notificationCenter, bar = NSRect(x: 0, y: 0, width: 1440, height: 1430), spot = NSRect(x: 600, y: 1400, width: 60, height: 30)
private let ordinary: [Action] = [.otherLength, .list, .addSite, .exit, .status, .help, .fix]

@MainActor private extension Desk {
    /// With an icon in the menu bar, and in a block if asked.
    static func bright(list: String? = nil, isNew: Bool = false, block: Int? = nil) throws -> Desk { let desk = try Desk(list: list, isNew: isNew); desk.icon = (spot, bar); if let block { desk.app.ask(.start(seconds: block)); desk.pass(40) }; return desk }
    var page: Panel { app.page! }
    /// The ways to leave an ordinary page. Each one also closes the panel.
    var ways: [(String, () -> Void)] {
        [("Space", { places.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil) }), ("app", { places.post(name: NSWorkspace.didActivateApplicationNotification, object: nil) }), ("sleep", { places.post(name: NSWorkspace.willSleepNotification, object: nil) }),
         ("screen sleep", { places.post(name: NSWorkspace.screensDidSleepNotification, object: nil) }), ("screens", { NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil) }), ("click", clickElsewhere), ("keyboard", { [app] in app!.lostKeyboard(app!.now!.window) })]
    }
    func clickElsewhere() { app.left(mouse: .zero, buttons: 1, icon: spot) }
    func clickIcon() { app.left(mouse: NSPoint(x: spot.midX, y: spot.midY), buttons: 1, icon: spot) }
    func escape() { page.window.cancelOperation(nil) }
    func arrow() -> BackButton { page.column.subviews.compactMap { $0 as? BackButton }.first! }
    func wait(_ seconds: Double) { mac.wall += seconds; mac.continuous += seconds }
    func brave(sites: [String]) throws { isBraveOpen = true; try JSONEncoder().encode(["Brave", "Brave private"].map { BrowserRow(browser: $0, on: true, sites: sites, seen: mac.wall - 1) }).write(to: URL(filePath: app.world.files.user + "/status.json")) }
    /// Holds back the service's answers until they are let go.
    func holdAnswers() -> () -> Void {
        var held: [() -> Void] = []; app.world.send = { [unowned self] request, reply in asked += 1; let answer = answers ? serve(request) : nil; held.append { reply(answer) } }
        return { let all = held; held = []; all.forEach { $0() } }
    }
}
@MainActor private func key(_ letter: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags, _ window: NSWindow) -> NSEvent { NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: letter, charactersIgnoringModifiers: letter, isARepeat: false, keyCode: code)! }

/// Stands in for a field's editor, so that no test touches the real clipboard.
private final class Recorder: NSTextView {
    var did: [String] = []
    override func paste(_ sender: Any?) { did.append("paste") }
    override func copy(_ sender: Any?) { did.append("copy") }
    override func cut(_ sender: Any?) { did.append("cut") }
    override func selectAll(_ sender: Any?) { did.append("all") }
}

@MainActor @Suite(.serialized) struct Pages {
    @Test func R309_pageUnderIcon() throws {
        for (icon, screen, left) in [(spot, bar, 600.0), (NSRect(x: 1300, y: 1393, width: 40, height: 37), bar, 992), (NSRect(x: -1900, y: 976, width: 40, height: 24), NSRect(x: -1920, y: 0, width: 1920, height: 1000), -1900)] {
            for action in ordinary + [.setup] {
                let desk = try Desk.bright(); desk.icon = (icon, screen); desk.app.world.screen = { _ in NSRect(x: screen.minX, y: 70, width: screen.width, height: icon.minY - 70) }; desk.app.perform(action); let frame = desk.page.window.frame
                #expect(frame.maxY == icon.minY, "\(action)"); #expect(frame.minX == CGFloat(left), "\(action) \(frame) \(left)"); #expect(frame.width == 440); #expect(frame.minY >= 70)
            }
        }
        // macOS hides the icon: the top right of the screen.
        let desk = try Desk(); desk.app.perform(.help); #expect(desk.page.window.frame.maxY == 1400); #expect(desk.page.window.frame.maxX == 1432)
        // A full screen: the bar is hidden and macOS says that all of the screen may be used.
        let full = try Desk.bright(); full.app.world.screen = { _ in NSRect(x: 0, y: 1000, width: 1440, height: 430) }; full.app.perform(.help); #expect(full.page.window.frame == NSRect(x: 600, y: 1000, width: 440, height: 400))
    }

    @Test func R309_pageKeepsPlace() throws {
        let desk = try Desk.bright(); desk.app.openMenu(); let first = desk.app.menu!.window.frame; desk.app.perform(.status); let page = desk.page; #expect(page.window.frame.origin.x == first.minX); #expect(page.window.frame.maxY == first.maxY); let height = page.window.frame.height
        desk.icon = (NSRect(x: 540, y: 1400, width: 120, height: 30), bar); desk.app.world.otherBrowsers = { ["Arc", "Orion"] }; desk.app.refresh(); #expect(page.window.frame.height > height); #expect(page.window.frame.maxY == first.maxY); #expect(page.window.frame.minX == 600)
        desk.app.back(); #expect(desk.app.menu?.window.frame.maxY == first.maxY); #expect(desk.app.menu?.window.frame.minX == 600)
        desk.app.close(); desk.app.openMenu(); #expect(desk.app.menu?.window.frame.minX == 540, "the next click reads the icon again")
    }

    /// Measured on 29 December 2026: the bar is 30 high, the icon's button 29, and 22 once the minutes stand next to it.
    @Test func R309_touchesTheRealBar() throws {
        let screen = NSRect(x: 0, y: 0, width: 2560, height: 1440), visible = NSRect(x: 0, y: 76, width: 2560, height: 1334)
        for button in [NSRect(x: 2188, y: 1411, width: 32, height: 29), NSRect(x: 2137, y: 1414, width: 82, height: 22), NSRect(x: 2188, y: 1410, width: 32, height: 30)] { let place = Place.toBar(button, visible: visible); #expect(place.minY == 1410); #expect(place.maxY == button.maxY); #expect(place.minX == button.minX); #expect(place.width == button.width) }
        // With a hidden bar, macOS says that the whole screen is free. Then the icon's button is all there is to go by.
        let button = NSRect(x: 2188, y: 1411, width: 32, height: 29); #expect(Place.toBar(button, visible: screen) == button)
        // macOS moves some windows when they come to the screen. Ours stay where they were put, the panel and the pages alike.
        let desk = try Desk.bright(); for open in [{ desk.app.openMenu() }, { desk.app.perform(.help) }, { desk.app.perform(.setup) }] { open(); let window = desk.app.now!.window, frame = NSRect(x: 600, y: 1100, width: 440, height: 5000); #expect(window.constrainFrameRect(frame, to: NSScreen.main) == frame, "\(window.title)") }
    }

    @Test func R309_pageHeights() throws {
        let desk = try Desk.bright(list: "[" + (0..<200).map { "\"site\($0).example.com\"" }.joined(separator: ",") + "]"), low = NSRect(x: 0, y: 1000, width: 1440, height: 400); desk.app.world.screen = { _ in low }; desk.app.world.otherBrowsers = { ["Arc", "Firefox", "Orion", "Zen"] }
        for action in [Action.help, .status, .list, .setup] {
            desk.app.perform(action); if action == .setup { desk.wait(1); desk.page.press("Start") }; let page = desk.page; page.column.layoutSubtreeIfNeeded(); #expect(page.window.frame.maxY == 1400, "\(action)"); #expect(page.window.frame.minY >= 1000, "\(action)")
            for button in page.views.compactMap({ $0 as? KeyButton }) where !button.isDescendant(of: page.window.middle!) { #expect(page.column.bounds.contains(button.convert(button.bounds, to: page.column)), "\(button.title)") }
        }
        // Setup, dragged low: it moves up just enough.
        let setup = desk.page as! SetupPanel; setup.go(-1); setup.window.setFrameOrigin(NSPoint(x: 100, y: 1010)); setup.go(1); #expect(setup.window.frame.minY == 1000); #expect(setup.window.frame.minX == 100)
    }

    @Test func R309_pageInFront() throws {
        for action in ordinary + [.setup] {
            let desk = try Desk.bright(); desk.app.perform(action); let window = desk.page.window, isSetup = action == .setup
            #expect(window.styleMask == [.borderless, .nonactivatingPanel]); #expect(window.canBecomeKey); #expect(!window.canBecomeMain); #expect(!window.hidesOnDeactivate); #expect(window.isOpaque == false); #expect(window.hasShadow); #expect(window.allowsToolTipsWhenApplicationIsInactive)
            // Above other apps. Below the Dock, macOS's notifications (23, measured) and menus.
            #expect(window.level > .normal); #expect(window.level.rawValue < 20)
            #expect(window.collectionBehavior.contains(.fullScreenAuxiliary)); #expect(window.collectionBehavior.contains(.canJoinAllSpaces) == isSetup); #expect(window.isMovableByWindowBackground == isSetup)
        }
        for file in try Project.files(in: ["Sources"]) { let text = try String(contentsOf: file, encoding: .utf8); #expect(!text.contains("NSApp.activate"), "\(file.lastPathComponent)"); #expect(!text.contains("activate(ignoring")) }
        // Setup is dragged by its words and empty places, and never by a button. The first click works while Brave is in front.
        let desk = try Desk.bright(); desk.app.perform(.setup); desk.page.press("Start"); for label in desk.page.views.compactMap({ $0 as? NSTextField }) { #expect(label.mouseDownCanMoveWindow) }
        for button in desk.page.views.compactMap({ $0 as? NSButton }) { #expect(!button.mouseDownCanMoveWindow); #expect(button.acceptsFirstMouse(for: nil)) }
    }

    @Test func R309_onePageAtATime() throws {
        for action in ordinary + [.setup] { let desk = try Desk.bright(); desk.app.openMenu(); let panel = desk.app.menu!; panel.act(action); #expect(desk.app.menu == nil); #expect(desk.app.panels.count == 1, "\(action)"); #expect(desk.onScreen == [ObjectIdentifier(desk.page.window)]); desk.app.back(); #expect(desk.onScreen == [ObjectIdentifier(desk.app.menu!.window)]); desk.app.perform(action); #expect(desk.presented.last == "\(desk.page.window.title), keyboard") }
        let desk = try Desk.bright(); desk.app.perform(.status); desk.wait(1); desk.page.press("Blocked visits…"); #expect(desk.app.panels.map(\.window.title) == ["Blocked visits"]); desk.app.back(); desk.wait(1); desk.page.press("Open setup"); #expect(desk.app.panels.map(\.window.title) == ["Set up Holdfast"])
    }

    @Test func R309_pageClosesWhenLeft() throws {
        let desk = try Desk.bright(block: 5400), before = desk.mac.everything
        for action in ordinary { for (name, leave) in desk.ways { desk.app.perform(action); leave(); #expect(desk.app.now == nil, "\(action) \(name)"); #expect(desk.onScreen.isEmpty) } }
        for (name, leave) in desk.ways { desk.app.open(CountsPanel(app: desk.app)); leave(); #expect(desk.app.now == nil, "counts \(name)") }
        #expect(desk.mac.everything == before)
        // The press that opens a menu in a field, or lands in the page, is not a click elsewhere. Holdfast itself coming to the front is not another app.
        desk.app.perform(.list); let own = [NSWorkspace.applicationUserInfoKey: NSRunningApplication.current]; places.post(name: NSWorkspace.didActivateApplicationNotification, object: nil, userInfo: own); #expect(desk.app.page is ListPanel); #expect(desk.presented.last == "Your list, keyboard")
    }

    @Test func R309_pageIsGone() throws {
        let desk = try Desk.bright(); weak var page: Panel?; autoreleasepool { desk.app.perform(.help); page = desk.app.page; #expect(page != nil); desk.clickElsewhere() }; #expect(page == nil, "a closed page leaves the memory")
    }

    @Test func R309_iconClosesPage() throws {
        for action in ordinary {
            let desk = try Desk.bright(); desk.app.perform(action); desk.clickIcon(); #expect(desk.app.now == nil); desk.app.iconChosen(); #expect(desk.app.now == nil, "macOS also answers the same click"); desk.wait(0.4); desk.app.iconChosen(); #expect(desk.app.menu != nil)
            // The other way round: macOS answers first.
            let other = try Desk.bright(); other.app.perform(action); other.app.iconChosen(); #expect(other.app.now == nil); other.clickIcon(); #expect(other.app.now == nil); other.wait(0.4); other.app.iconChosen(); #expect(other.app.menu != nil)
        }
    }

    @Test func R309_iconStaysLit() throws {
        for action in ordinary { let desk = try Desk.bright(); desk.app.iconChosen(); desk.app.perform(action); desk.app.back(); desk.app.perform(action); #expect(desk.unlit == 0, "\(action)"); desk.clickElsewhere(); #expect(desk.unlit == 1) }
        // Not during Setup, so that a click on the icon reaches Holdfast and opens the panel.
        let desk = try Desk.bright(); desk.app.iconChosen(); desk.app.perform(.setup); #expect(desk.unlit == 1); desk.app.iconChosen(); #expect(desk.app.menu != nil); #expect(desk.unlit == 1)
    }

    @Test func R309_wayBack() throws {
        for isBlocking in [false, true] { for action in ordinary + [.setup] {
            let desk = try Desk.bright(block: isBlocking ? 5400 : nil); desk.app.openMenu(); desk.app.perform(action); let before = desk.asked, arrow = desk.arrow(); desk.page.column.layoutSubtreeIfNeeded(); #expect(arrow.spokenName == "Back to Holdfast"); #expect(arrow.toolTip == "Back to Holdfast"); #expect(arrow.frame.width >= 28 && arrow.frame.height >= 28)
            desk.wait(1); arrow.performClick(nil); #expect(desk.app.menu != nil, "\(action)"); #expect(desk.app.panels.isEmpty); #expect(desk.app.menu?.lit == nil); #expect(desk.asked - before == (isBlocking ? 1 : 0))
        } }
        let desk = try Desk.bright(list: "[]"); desk.app.perform(.status); desk.wait(1); desk.page.press("Blocked visits…"); #expect(desk.arrow().spokenName == "Back to Status"); desk.wait(1); desk.arrow().performClick(nil); #expect(desk.page is StatusPanel); #expect(desk.arrow().spokenName == "Back to Holdfast")
        desk.wait(1); desk.page.press("Open setup"); let setup = desk.page as! SetupPanel; while setup.step != .practice { setup.go(1) }; desk.wait(1); setup.press("Add a site…"); #expect(desk.arrow().spokenName == "Back to setup"); desk.wait(1); desk.arrow().performClick(nil); #expect(desk.page === setup); #expect(desk.presented.last == "Set up Holdfast, keyboard")
    }

    @Test func R309_backByKeyboard() throws {
        for (name, panel) in AppAccess.everyPanel(try Desk()) {
            panel.window.recalculateKeyViewLoop(); let all = Panel.controls(in: panel.column); #expect(all.first is BackButton, "\(name)"); var reached: [NSView] = [], view: NSView? = all.first; for _ in all { if let now = view { reached.append(now); view = now.nextValidKeyView } }
            #expect(reached == all, "\(name): Tab goes from top to bottom"); #expect(view === all.first)
            panel.window.makeFirstResponder(nil); panel.focus(); #expect(!(panel.window.focused is BackButton), "\(name)"); #expect((all.first as? NSButton)?.keyEquivalent == "")
        }
        let desk = try Desk.bright(); desk.app.perform(.otherLength); desk.page.window.firstResponder?.insertBacktab(nil); #expect(desk.page.window.firstResponder is BackButton); #expect(desk.page.window.performKeyEquivalent(with: key("\r", 36, [], desk.page.window)) == false); #expect(desk.page is LengthPanel)
        (desk.page.window.firstResponder as? NSButton)?.performClick(nil); #expect(desk.app.menu != nil, "what Space does")
    }

    @Test func R309_escapeFromAnywhere() throws {
        for action in ordinary + [.setup] {
            let desk = try Desk.bright(); desk.app.perform(action); let count = Panel.controls(in: desk.page.column).count
            for index in 0..<count { desk.app.perform(action); let page = desk.page; page.window.makeFirstResponder(Panel.controls(in: page.column)[index]); page.window.firstResponder?.keyDown(with: key("\u{1b}", 53, [], page.window)); #expect(desk.app.now == nil, "\(action) \(index)") }
        }
        let desk = try Desk.bright(block: 5400); desk.app.ask(.requestExit); desk.pass(600); desk.app.perform(.exit); #expect(desk.page.window.firstResponder is TypedOnlyEditor); desk.page.window.firstResponder?.keyDown(with: key("\u{1b}", 53, [], desk.page.window)); #expect(desk.app.now == nil)
    }

    @Test func R303_editKeys() throws {
        let desk = try Desk.bright(); desk.app.perform(.list); let window = desk.page.window, text = Recorder(); desk.page.column.addSubview(text); window.makeFirstResponder(text)
        for (letter, code) in [("v", 9), ("c", 8), ("x", 7), ("a", 0)] as [(String, UInt16)] { #expect(window.performKeyEquivalent(with: key(letter, code, .command, window))); #expect(!window.performKeyEquivalent(with: key(letter, code, [.command, .shift], window))); #expect(!window.performKeyEquivalent(with: key(letter, code, [], window))) }
        #expect(text.did == ["paste", "copy", "cut", "all"]); window.makeFirstResponder(nil); #expect(!window.performKeyEquivalent(with: key("v", 9, .command, window)))
    }

    @Test func R305_pasteKeyIsRefused() throws {
        let desk = try Desk.bright(block: 5400); desk.app.ask(.requestExit); desk.pass(600); desk.app.perform(.exit); let page = desk.page as! ExitPanel; page.type("I am")
        #expect(page.window.performKeyEquivalent(with: key("v", 9, .command, page.window))); #expect(page.editor.string == "I am"); #expect(page.sentence.typed == "I am"); #expect(page.note.stringValue == "Please type the sentence. Pasting is turned off here.")
    }

    @Test func R305_lateClickOnPage() throws {
        let desk = try Desk.bright(block: 5400); desk.app.ask(.requestExit); desk.app.openMenu(); #expect(desk.piece("Emergency exit: ready in 10 min…")?.choose() == true); let cancel = desk.page.views.compactMap { $0 as? KeyButton }.first { $0.title == "Cancel the exit" }!
        cancel.performClick(nil); _ = cancel.cell?.accessibilityPerformPress(); #expect(desk.mac.record?.exitWait != nil); desk.arrow().performClick(nil); #expect(desk.page is ExitPanel); desk.wait(0.6); cancel.performClick(nil); #expect(desk.mac.record?.exitWait == nil)
    }

    @Test func R304_lateClickOnPanel() throws {
        let desk = try Desk.bright(block: 5400), end = desk.mac.record!.end; desk.app.perform(.status); desk.app.back(); let more = try #require(desk.piece("15 min")); #expect(!more.choose()); #expect(!more.accessibilityPerformPress()); #expect(desk.mac.record?.end == end); desk.wait(0.6); #expect(more.choose()); #expect(desk.mac.record?.end == end + 900)
        // Opened with the icon it works at once.
        let quick = try Desk.bright(); quick.app.iconChosen(); #expect(try #require(quick.piece("25 minutes")).choose())
    }

    @Test func R303_addressComesBack() throws {
        for minutes in [9.0, 11] { let desk = try Desk.bright(); for (name, leave) in desk.ways + [("Escape", desk.escape), ("icon", desk.clickIcon), ("arrow", { desk.wait(1); desk.app.back() })] {
            desk.app.perform(.list); let page = desk.page as! ListPanel; page.window.makeFirstResponder(page.field); page.set(page.field, ""); page.type("https://exa"); (page.window.firstResponder as? NSText)?.selectedRange = NSRange(location: 3, length: 0); leave(); desk.wait(minutes * 60); desk.app.perform(.list)
            let again = desk.page as! ListPanel; #expect(again.field.stringValue == (minutes < 10 ? "https://exa" : ""), "\(name)"); if minutes < 10 { #expect((again.window.firstResponder as? NSText)?.selectedRange.location == 3, "\(name)") }; #expect(again.window.focused === again.field)
        } }
        let desk = try Desk.bright(); desk.app.perform(.list); (desk.page as! ListPanel).set((desk.page as! ListPanel).field, "example.com"); desk.page.press("Add example.com"); desk.escape(); desk.app.perform(.list); #expect((desk.page as! ListPanel).field.stringValue == "")
    }

    @Test func R303_addedMessageComesBack() throws {
        let desk = try Desk.bright(); desk.app.perform(.list); let page = desk.page as! ListPanel; page.set(page.field, "example.com"); page.press("Add example.com"); desk.clickElsewhere(); try desk.brave(sites: ["x.com"]); desk.app.perform(.list); #expect(desk.page.words.contains { $0.hasPrefix("Added example.com. One more step in Brave") })
        desk.clickElsewhere(); try desk.brave(sites: ["x.com", "twitter.com", "reddit.com", "linkedin.com", "example.com"]); desk.app.perform(.list); #expect(desk.page.words.contains("Added example.com."))
        desk.clickElsewhere(); desk.wait(601); desk.app.perform(.list); #expect(!desk.page.words.contains { $0.hasPrefix("Added") })
    }

    @Test func R305_nothingElseIsKept() throws {
        let desk = try Desk.bright(); for (_, leave) in desk.ways { desk.app.perform(.otherLength); let page = desk.page as! LengthPanel; #expect(page.hours.stringValue + page.minutes.stringValue == ""); #expect(!page.startButton.isEnabled); page.set(page.hours, "1"); page.set(page.minutes, "15"); leave() }; #expect(desk.mac.record == nil)
        for _ in 0..<3 { desk.app.counts.add(Site.defaults[1]) }; desk.app.open(CountsPanel(app: desk.app)); desk.page.press("Delete all counts…"); desk.clickElsewhere(); desk.app.open(CountsPanel(app: desk.app)); #expect(desk.page.words.first == "Blocked visits in the last 30 days."); #expect(desk.app.counts.rows().count == 1); desk.escape()
        desk.app.ask(.start(seconds: 5400)); desk.pass(40); desk.app.ask(.requestExit); desk.pass(600)
        for (name, leave) in desk.ways { desk.app.perform(.exit); let page = desk.page as! ExitPanel; #expect(page.sentence.typed == "", "\(name)"); page.type(String(exitSentence.dropLast())); #expect(page.sentence.typed.count == exitSentence.count - 1); leave() }
        desk.app.perform(.exit); let page = desk.page as! ExitPanel; page.type("."); page.confirm(); #expect(page.sentence.typed == "."); #expect(desk.mac.record != nil)
    }

    @Test func R305_waitGoesOn() throws {
        let desk = try Desk.bright(block: 5400), end = desk.mac.record!.end; desk.app.perform(.exit); desk.page.press("Start the wait"); #expect(desk.page.words[1] == "Sites stay blocked until then. The wait goes on when this closes."); desk.clickElsewhere(); desk.pass(600); #expect(desk.mac.record?.end == end); #expect(desk.menu().contains("Emergency exit: ready…"))
    }

    @Test func R311_setupStays() throws {
        let desk = try Desk.bright(); desk.app.perform(.setup); let setup = desk.page as! SetupPanel; setup.press("Start"); for (name, leave) in desk.ways { leave(); #expect(desk.page === setup, "\(name)"); #expect(setup.step == .brave) }
        // Words change without asking for the keyboard.
        let before = desk.presented.count; try desk.brave(sites: ["x.com"]); desk.app.refresh(); #expect(setup.words.contains("Brave is connected.")); desk.pass(60); #expect(desk.presented.count == before)
        // Back under the icon if a change of screens hides a part of it.
        setup.window.setFrameOrigin(NSPoint(x: 2000, y: 300)); NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil); #expect(setup.window.frame.minX == 600); #expect(setup.window.frame.maxY == 1400)
        setup.window.setFrameOrigin(NSPoint(x: 50, y: 300)); NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil); #expect(setup.window.frame.origin == NSPoint(x: 50, y: 300))
    }

    @Test func R311_setupStepsAside() throws {
        for (what, open) in [("panel", { $0.app.iconChosen() }), ("list", { $0.app.perform(.addSite) }), ("message", { $0.app.say("Something. Went wrong.") })] as [(String, (Desk) -> Void)] { for how in ["icon", "Escape", "elsewhere"] {
            let desk = try Desk.bright(); desk.app.perform(.setup); let setup = desk.page as! SetupPanel; setup.press("Start"); setup.window.setFrameOrigin(NSPoint(x: 50, y: 300)); let frame = setup.window.frame; open(desk); #expect(desk.app.page !== setup, "\(what)"); #expect(desk.app.now != nil); desk.wait(11)
            switch how { case "icon": desk.clickIcon(); case "Escape": if desk.app.menu != nil { desk.app.closeMenu() } else { desk.escape() }; default: desk.clickElsewhere() }
            #expect(desk.app.page === setup, "\(what) \(how)"); #expect(desk.onScreen == [ObjectIdentifier(setup.window)]); #expect(setup.step == .brave); #expect(setup.window.frame == frame); #expect(desk.presented.last == "Set up Holdfast", "without the keyboard"); #expect(desk.cameAlone, "macOS hands the keyboard to a window that is already there")
        } }
    }

    /// Setup may stay open for long. The hand may be somewhere else by then, or on another screen.
    @Test func R311_placeIsReadAgainOverSetup() throws {
        let desk = try Desk.bright(); desk.app.perform(.setup); let setup = desk.page, frame = setup.window.frame
        for (icon, screen) in [(NSRect(x: 500, y: 1400, width: 120, height: 30), bar), (NSRect(x: -1500, y: 976, width: 40, height: 24), NSRect(x: -1920, y: 0, width: 1920, height: 1000))] { desk.icon = (icon, screen)
            desk.app.world.screen = { _ in NSRect(x: screen.minX, y: screen.minY, width: screen.width, height: icon.minY - screen.minY) }
            desk.app.iconChosen(); #expect(desk.app.menu?.window.frame.minX == icon.minX); #expect(desk.app.menu?.window.frame.maxY == icon.minY)
            desk.app.perform(.help); #expect(desk.page.window.frame.minX == icon.minX); #expect(desk.page.window.frame.maxY == icon.minY)
            desk.app.world.screen = { _ in bar }; desk.clickElsewhere(); #expect(desk.app.page === setup); #expect(setup.window.frame == frame, "Setup is where it was")
        }
    }

    @Test func R311_setupKeepsStep() throws {
        let desk = try Desk.bright(); desk.app.perform(.setup); (desk.page as! SetupPanel).go(1); desk.page.window.setFrameOrigin(NSPoint(x: 50, y: 300))
        for leave in [desk.escape, { desk.app.back() }] { leave(); #expect(desk.app.panels.isEmpty); desk.app.closeMenu(); #expect(desk.app.now == nil); desk.app.perform(.setup); #expect((desk.page as! SetupPanel).step == .brave); #expect(desk.page.window.frame.minX == 600, "opens under the icon again") }
        while (desk.page as! SetupPanel).step != .finished { (desk.page as! SetupPanel).go(1) }; desk.page.press("Done"); #expect(desk.app.now == nil); desk.app.perform(.setup); #expect((desk.page as! SetupPanel).step == .hello)
        // At the last step the icon counts as Done, because the words there say to click it.
        while (desk.page as! SetupPanel).step != .finished { (desk.page as! SetupPanel).go(1) }; let unlit = desk.unlit; desk.app.iconChosen(); #expect(desk.unlit == unlit, "macOS closes the panel when its session ends"); #expect(desk.app.menu != nil); #expect(desk.app.panels.isEmpty); #expect(try #require(desk.piece("25 minutes")).choose()); #expect(desk.app.now == nil)
    }

    @Test func R311_openedFromFinder() throws {
        for (isNew, title) in [(true, "Set up Holdfast"), (false, "Status")] { for isActive in [true, false] {
            let desk = try Desk.bright(isNew: isNew); desk.isActive = isActive; _ = desk.app.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false); #expect(desk.presented == ["\(title)\(isActive ? ", keyboard" : "")"]); #expect(desk.page.window.frame.maxY == 1400)
            // macOS may bring Holdfast to the front only afterwards.
            places.post(name: NSWorkspace.didActivateApplicationNotification, object: nil, userInfo: [NSWorkspace.applicationUserInfoKey: NSRunningApplication.current]); #expect(desk.presented.last == "\(title), keyboard")
            // The app before Holdfast comes back, unless the user already chose another.
            if !isNew { desk.clickElsewhere(); #expect(desk.steppedBack == 0); desk.app.perform(.status) }; desk.escape(); #expect(desk.app.now == nil); #expect(desk.steppedBack == (isActive ? 1 : 0))
        } }
    }

    @Test func R301_lateProblem() throws {
        let desk = try Desk.bright(); desk.answers = false; let words = "Holdfast's service did not answer, so this may not have worked."; var let_go = desk.holdAnswers()
        desk.app.openMenu(); #expect(desk.piece("25 minutes")!.choose()); #expect(desk.app.now == nil); let_go(); #expect(desk.page.words.first == words); #expect(desk.presented.last == "Holdfast", "without the keyboard"); #expect(desk.spoken == ["\(words) Open Status to check."])
        desk.app.say("\(words) Open Status to check."); desk.wait(1); desk.page.press("Done"); #expect(desk.app.now == nil, "the same words show once")
        // It waits for an open page, and keeps what is typed there.
        let_go = desk.holdAnswers(); desk.app.openMenu(); #expect(desk.piece("50 minutes")!.choose()); desk.app.perform(.list); let list = desk.page as! ListPanel; list.type("https://exa"); let_go(); #expect(desk.page === list); desk.app.say("Another. One."); desk.clickIcon(); #expect(desk.page.words.first == words)
        // The same click on the icon never closes the message that follows.
        desk.app.iconChosen(); desk.clickIcon(); #expect(desk.page.words.first == words); desk.wait(1); desk.page.press("Done"); #expect(desk.page.words == ["Another.", "One.", "Done"]); desk.wait(1); desk.page.press("Done"); #expect(desk.app.now == nil); desk.app.perform(.list); #expect(desk.page === list); #expect(list.field.stringValue == "https://exa")
    }

    @Test func R301_lateProblemStays() throws {
        for (name, leave) in try Desk.bright().ways.map(\.0).enumerated().map({ index, name in (name, { (desk: Desk) in desk.ways[index].1() }) }) {
            let desk = try Desk.bright(); desk.app.say("One. Two."); desk.wait(5); leave(desk); #expect(desk.app.page is MessagePanel, "\(name)"); desk.wait(5.1); leave(desk); #expect(desk.app.now == nil, "\(name)")
        }
        for how in ["Done", "icon", "Escape"] { let desk = try Desk.bright(); desk.app.say("One. Two."); desk.wait(1); switch how { case "Done": desk.page.press("Done"); case "icon": desk.clickIcon(); default: desk.escape() }; #expect(desk.app.now == nil, "\(how)") }
        // One that the user asked for is an ordinary page.
        let desk = try Desk.bright(); desk.app.perform(.fix); desk.clickElsewhere(); #expect(desk.app.now == nil)
    }

    @Test func R302_problemAfterLeaving() throws {
        for what in ["length", "add", "remove", "exit", "cancel", "practice"] {
            let desk = try Desk.bright(block: ["exit", "cancel"].contains(what) ? 5400 : nil), let_go: () -> Void
            switch what {
            case "length": desk.app.perform(.otherLength); let page = desk.page as! LengthPanel; page.set(page.minutes, "15"); desk.answers = false; let_go = desk.holdAnswers(); page.press("Start")
            case "add": desk.app.perform(.list); let page = desk.page as! ListPanel; page.set(page.field, "example.com"); desk.answers = false; let_go = desk.holdAnswers(); page.press("Add example.com")
            case "remove": desk.app.perform(.list); let page = desk.page as! ListPanel; page.table.selectRowIndexes([0], byExtendingSelection: false); desk.answers = false; let_go = desk.holdAnswers(); page.press("Remove")
            case "cancel": desk.app.perform(.exit); desk.page.press("Start the wait"); desk.answers = false; let_go = desk.holdAnswers(); desk.page.press("Cancel the exit")
            case "practice": desk.app.perform(.setup); let page = desk.page as! SetupPanel; while page.step != .practice { page.go(1) }; desk.answers = false; let_go = desk.holdAnswers(); page.press("Start the practice block"); desk.escape()
            default: desk.app.perform(.exit); desk.answers = false; let_go = desk.holdAnswers(); desk.page.press("Start the wait")
            }
            if desk.app.now != nil { desk.clickElsewhere() }; #expect(desk.app.now == nil); let_go(); #expect(desk.app.page?.words.first == "Holdfast's service did not answer, so this may not have worked.", "\(what)")
        }
        // Not only after leaving: a wait that goes on is never hidden.
        let stuck = try Desk.bright(block: 5400); stuck.app.perform(.exit); stuck.page.press("Start the wait"); stuck.answers = false; stuck.page.press("Cancel the exit"); #expect(stuck.app.page?.words.first == "Holdfast's service did not answer, so this may not have worked.")
        // When it works after all, nothing is said, and the added address does not come back.
        let desk = try Desk.bright(); desk.app.perform(.list); let page = desk.page as! ListPanel; page.set(page.field, "example.com"); let let_go = desk.holdAnswers(); page.press("Add example.com"); desk.clickElsewhere(); let_go(); #expect(desk.app.now == nil); desk.app.perform(.list); #expect((desk.page as! ListPanel).field.stringValue == ""); #expect(desk.page.words.first == "4 sites are on your list.")
    }

    /// The second click of a double click comes before the first answer. It asks for nothing, so nothing can fail.
    @Test func R302_doubleClickStartsOnce() throws {
        let desk = try Desk.bright(); desk.app.perform(.otherLength); let page = desk.page as! LengthPanel; page.set(page.minutes, "15"); var let_go = desk.holdAnswers(); page.press("Start"); page.press("Start"); let_go(); #expect(desk.app.now == nil); #expect(desk.asked == 1); #expect(desk.mac.record != nil)
        let other = try Desk.bright(); other.app.perform(.setup); let setup = other.page as! SetupPanel; while setup.step != .practice { setup.go(1) }; let_go = other.holdAnswers(); setup.press("Start the practice block"); setup.press("Start the practice block"); let_go(); #expect(other.asked == 1); #expect(setup.words.first?.hasPrefix("Blocking until") == true)
    }

    @Test func R303_oldProblemIsGone() throws {
        let desk = try Desk.bright(); desk.app.perform(.list); let page = desk.page as! ListPanel; page.set(page.field, "example.com"); desk.answers = false; page.press("Add example.com"); #expect(page.note.stringValue.hasPrefix("Holdfast's service did not answer")); desk.clickElsewhere(); desk.app.perform(.list)
        #expect(desk.page === page); #expect(page.field.stringValue == "example.com"); #expect(page.note.stringValue == "This adds all of example.com to your list.")
    }

    /// It stays for 10 seconds, so it goes along when the user changes to another Space.
    @Test func R301_lateProblemFollows() throws {
        let desk = try Desk.bright(); desk.app.say("One. Two."); #expect(desk.page.window.collectionBehavior.contains(.canJoinAllSpaces)); #expect(desk.page.window.collectionBehavior.contains(.fullScreenAuxiliary)); desk.wait(1); desk.page.press("Done"); desk.app.perform(.fix); #expect(!desk.page.window.collectionBehavior.contains(.canJoinAllSpaces))
    }

    @Test func R301_closedPagesRest() throws {
        let desk = try Desk.bright(); desk.app.perform(.list); (desk.page as! ListPanel).type("https://exa"); desk.clickElsewhere(); desk.app.perform(.setup); #expect(desk.app.nextLook == 2); (desk.page as! SetupPanel).go(1); desk.escape(); #expect(desk.app.nextLook == nil); #expect(desk.asked == 0)
    }

    @Test func P02_nothingKeptOnDisk() throws {
        let desk = try Desk.bright(); func all() throws -> [String] { try FileManager.default.subpathsOfDirectory(atPath: desk.mac.folder.path).sorted().map { path in "\(path) \((try? Data(contentsOf: desk.mac.folder.appending(path: path)).base64EncodedString()) ?? "")" } + [UserDefaults.standard.persistentDomain(forName: desk.domain).map { "\($0)" } ?? "none"] }
        let before = try all(); desk.app.perform(.list); (desk.page as! ListPanel).type("https://exa"); desk.clickElsewhere(); desk.app.perform(.setup); (desk.page as! SetupPanel).go(1); desk.page.window.setFrameOrigin(NSPoint(x: 50, y: 300)); desk.escape(); desk.app.perform(.list); #expect(try all() == before)
        for file in try Project.files(in: ["Sources/HoldfastApp"]) { #expect(try !String(contentsOf: file, encoding: .utf8).contains("setFrameAutosaveName")) }
    }
}
