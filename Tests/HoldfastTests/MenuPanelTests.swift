import AppKit
import Testing
@testable import HoldfastApp
@testable import HoldfastClient
@testable import HoldfastCore
@testable import holdfast
@testable import holdfastd

/// The panel under the icon (docs/plan/chunk-11.md). It is built, laid out and used, and never shown.
@MainActor private extension MenuPanel {
    func press(_ code: UInt16, shift: Bool = false) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: shift ? .shift : [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: code)!
        (window.firstResponder ?? window).keyDown(with: event)
    }
    func mouse(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent { NSEvent.mouseEvent(with: type, location: ground.convert(point, to: nil), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
    /// Presses and lets go of whatever is at this place.
    func click(_ point: NSPoint) { ground.hitTest(ground.convert(point, to: ground.superview)).map { $0.mouseDown(with: mouse(.leftMouseDown, point)); $0.mouseUp(with: mouse(.leftMouseUp, point)) } }
    var litTitle: String? { lit?.item.title }
}
private extension NSRect { var middle: NSPoint { NSPoint(x: midX, y: midY) } }
private let down: UInt16 = 125, up: UInt16 = 126, right: UInt16 = 124, left: UInt16 = 123, tab: UInt16 = 48, enter: UInt16 = 36, space: UInt16 = 49, escape: UInt16 = 53

@MainActor @Suite(.serialized) struct AppMenuPanel {
    /// Every row of the plan's table of words, with the panel open. The words come from the plan, not from the app.
    static func everyState() throws -> [(name: String, desk: Desk, words: [String])] {
        let foot = ["Your list…", "Status…", "Help", "Quit"], times = ["25 minutes", "until 14:26", "50 minutes", "until 14:51", "90 minutes", "until 15:31", "Other length…"], more = ["Add time", "15 min", "30 min", "60 min", "Add a site…"]
        var all: [(String, Desk, [String])] = []
        func add(_ name: String, _ desk: Desk, _ words: [String]) { desk.app.openMenu(); all.append((name, desk, words + foot)) }
        add("idle", try Desk(), ["Block 3 sites for"] + times)
        add("one site", try Desk(list: #"["reddit.com"]"#), ["Block 1 site for"] + times)
        add("empty", try Desk(list: "[]"), ["Your list is empty.", "Add a site…", "25 minutes", "50 minutes", "90 minutes", "Other length…"])
        add("setup", try Desk(isNew: true), ["Finish setup…", "Block 3 sites for"] + times)
        let started = try Desk(); started.app.ask(.start(seconds: 3000)); add("started", started, ["Blocking 3 sites until 14:51. 51 min left.", "Undo"] + more + ["Emergency exit…"])
        let blocking = try Desk(list: #"["reddit.com"]"#); blocking.app.ask(.start(seconds: 3000)); blocking.pass(31); add("blocking", blocking, ["Blocking 1 site until 14:51. 50 min left."] + more + ["Emergency exit…"])
        let added = try Desk(); added.app.ask(.add("example.com")); add("added", added, ["Added example.com.", "Undo adding example.com", "Block 4 sites for"] + times)
        let waiting = try Desk(); waiting.app.ask(.start(seconds: 3000)); waiting.pass(31); waiting.app.ask(.requestExit); waiting.pass(200); add("exit waiting", waiting, ["Blocking 3 sites until 14:51. 47 min left."] + more + ["Emergency exit: ready in 7 min…"])
        let ready = try Desk(); ready.app.ask(.start(seconds: 3000)); ready.pass(31); ready.app.ask(.requestExit); ready.pass(600); add("exit ready", ready, ["Blocking 3 sites until 14:51. 40 min left."] + more + ["Emergency exit: ready…"])
        let full = try Desk(); full.app.ask(.start(seconds: 43_200 - 1200)); full.pass(31); add("little room", full, ["Blocking 3 sites until 01:41. 700 min left."] + more + ["Emergency exit…"])
        let most = try Desk(); most.app.ask(.start(seconds: 43_200)); most.pass(31); add("no room", most, ["Blocking 3 sites until 02:01. 720 min left."] + more + ["Emergency exit…"])
        let gone = try Desk(); gone.app.world.files.service = "/nowhere"; add("unreachable", gone, ["Holdfast can't reach its service.", "How to fix this…"])
        return all
    }

    @Test func R301_everyPanelState() throws {
        let states = try Self.everyState(); for (name, desk, words) in states { #expect(desk.drawn() == words, "\(name)") }
        func disabled(_ name: String) -> [String] { states.first { $0.name == name }!.desk.app.menu!.pieces.filter { !$0.item.isEnabled }.map(\.item.title) }
        #expect(disabled("idle") == []); #expect(disabled("empty") == ["25 minutes", "50 minutes", "90 minutes", "Other length…"]); #expect(disabled("little room") == ["30 min", "60 min"]); #expect(disabled("no room") == ["Add time", "15 min", "30 min", "60 min"])
        // The block is over and the hosts file is not clean yet. Only the state itself can say so.
        let ending = AppState(block: CurrentBlock(sites: ["x.com"], end: 100), details: Details(answer: { var answer = Answer(.ok); answer.state = .ending; answer.end = 100; return answer }(), at: 0), list: Site.defaults, now: 200, steady: 0)
        #expect(ending.menu.map(\.title) == ["The block has ended. Holdfast is still cleaning up.", "Your list…", "Status…", "Help", "Quit"]); #expect(ending.menu.last?.spoken == "Quit Holdfast")
    }

    @Test func R301_opensUnderMenuBar() {
        let size = NSSize(width: 340, height: 420)
        for screen in [NSRect(x: 0, y: 0, width: 1512, height: 982), NSRect(x: -1920, y: -300, width: 1920, height: 1080), NSRect(x: 200, y: 982, width: 2560, height: 1440), NSRect(x: 0, y: -900, width: 1440, height: 900)] {
            for bar: CGFloat in [24, 30, 33, 37] { for (x, expected): (CGFloat, CGFloat) in [(700, 700), (screen.width - 30, screen.width - 348), (0, 8)] {
                let place = Place.frame(size: size, icon: NSRect(x: screen.minX + x, y: screen.maxY - bar, width: 60, height: bar), screen: screen)
                #expect(place.maxY == screen.maxY - bar, "touches the bar"); #expect(place.minX == screen.minX + expected); #expect(place.size == size); #expect(screen.contains(place))
            } }
        }
    }

    @Test func R301_iconClickCloses() throws {
        let icon = NSRect(x: 100, y: 1410, width: 60, height: 30), on = NSPoint(x: 120, y: 1420)
        #expect(Place.isIconClick(mouse: on, buttons: 1, icon: icon)); #expect(!Place.isIconClick(mouse: on, buttons: 0, icon: icon)); #expect(!Place.isIconClick(mouse: NSPoint(x: 90, y: 1420), buttons: 1, icon: icon)); #expect(!Place.isIconClick(mouse: on, buttons: 1, icon: .null))
        // Seen in macOS's log on 28 December 2026: a click on the icon while the panel is open brings no signal at all. So the panel closes itself.
        let desk = try Desk(); desk.app.openMenu(); let first = try #require(desk.app.menu); #expect(!desk.app.isSameClick); first.left(mouse: on, buttons: 1, icon: icon); #expect(desk.app.menu == nil)
        // The same click also takes the keyboard away, and macOS may still answer it by opening. Neither opens the panel again.
        first.left(mouse: on, buttons: 1, icon: icon); #expect(desk.app.menu == nil); #expect(desk.app.isSameClick)
        // The next click opens it. A click anywhere else closes it and never holds up the next one.
        desk.mac.wall += 0.4; desk.mac.continuous += 0.4; #expect(!desk.app.isSameClick); desk.app.openMenu(); let second = try #require(desk.app.menu); second.left(mouse: NSPoint(x: 5, y: 5), buttons: 1, icon: icon); #expect(desk.app.menu == nil); #expect(!desk.app.isSameClick)
        // When macOS does end it, that is fine too, also twice.
        desk.app.openMenu(); desk.app.closeMenu(); desk.app.closeMenu(); #expect(desk.app.menu == nil); #expect(!desk.app.isSameClick)
    }

    @Test func R301_closesWhenLeft() throws {
        let desk = try Desk(); desk.app.ask(.start(seconds: 3000)); let before = desk.mac.everything, places = NSWorkspace.shared.notificationCenter
        let ways: [(String, (MenuPanel) -> Void)] = [
            ("Space", { _ in places.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil) }), ("app", { _ in places.post(name: NSWorkspace.didActivateApplicationNotification, object: nil) }),
            ("sleep", { _ in places.post(name: NSWorkspace.willSleepNotification, object: nil) }), ("screen sleep", { _ in places.post(name: NSWorkspace.screensDidSleepNotification, object: nil) }),
            ("screens", { _ in NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil) }), ("keyboard", { $0.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification)) }),
            ("click outside", { $0.left(mouse: .zero, buttons: 1, icon: NSRect(x: 100, y: 100, width: 10, height: 10)) }), ("Escape", { $0.press(escape) }),
        ]
        for (name, leave) in ways { desk.app.openMenu(); let panel = try #require(desk.app.menu); leave(panel); #expect(desk.app.menu == nil, "\(name)"); #expect(!panel.window.isVisible) }
        #expect(desk.mac.everything == before)
        // A click on words, empty space or a disabled control changes nothing.
        let full = try Desk(); full.app.ask(.start(seconds: 43_200)); full.pass(31); full.app.openMenu(); let panel = try #require(full.app.menu), end = full.mac.record?.end
        for title in ["Add time", "15 min"] { panel.click(try #require(full.piece(title)).frame.middle) }; panel.click(panel.pieces[0].frame.middle); panel.click(NSPoint(x: 3, y: 60)); #expect(full.app.menu === panel); #expect(full.mac.record?.end == end)
    }

    @Test func R301_updatesWhileOpen() throws {
        let desk = try Desk(); desk.app.openMenu(); let panel = desk.app.menu
        desk.pass(60); #expect(desk.drawn().prefix(3) == ["Block 3 sites for", "25 minutes", "until 14:27"])
        // From Terminal: the app learns it from the files.
        _ = desk.serve(.add("example.com")); desk.app.changed(); #expect(desk.drawn().contains("Block 4 sites for"))
        _ = desk.serve(.start(seconds: 1500)); desk.app.changed(); #expect(desk.drawn().contains("Blocking 4 sites until 14:27. 26 min left.")); desk.pass(31)
        #expect(desk.drawn() == ["Blocking 4 sites until 14:27. 25 min left.", "Add time", "15 min", "30 min", "60 min", "Add a site…", "Emergency exit…", "Your list…", "Status…", "Help", "Quit"])
        desk.app.ask(.requestExit); #expect(desk.drawn().contains("Emergency exit: ready in 10 min…")); desk.pass(300); #expect(desk.drawn().contains("Emergency exit: ready in 5 min…")); desk.pass(300); #expect(desk.drawn().contains("Emergency exit: ready…"))
        desk.pass(900); #expect(desk.drawn().first == "Block 4 sites for"); #expect(desk.app.menu === panel)
    }

    @Test func R301_panelSameNumber() throws {
        let desk = try Desk(); desk.app.ask(.start(seconds: 5400)); var command = Command(ask: { request, _ in desk.serve(request) })
        command.files = desk.app.world.files; command.now = { desk.mac.wall }; command.zone = desk.app.world.zone; command.isRoot = false; command.isBraveOpen = { false }
        let end = desk.mac.record!.end; desk.app.openMenu()
        for left in [5000, 3601, 3600, 3599, 600, 61, 60, 59, 30, 1] {
            desk.pass(Int(end - desk.mac.wall) - left); let minutes = Wording.minutesLeft(end, desk.mac.wall)
            #expect(desk.drawn().contains("Blocking 3 sites until 15:31. \(minutes) min left.")); #expect(desk.app.state.title.text == "\(minutes) min"); #expect(command.run(["status"]).out.contains(" \(minutes) min left."))
        }
    }

    @Test func R301_openIdleDoesNotWake() throws {
        let desk = try Desk(); #expect(desk.app.nextLook == nil); desk.app.openMenu(); #expect(abs(try #require(desk.app.nextLook) - 59.65) < 0.001)
        for _ in 0..<18 { desk.pass(10) }; #expect(desk.asked == 0); desk.app.closeMenu(); #expect(desk.app.nextLook == nil); #expect(desk.asked == 0)
    }

    @Test func R301_asksOncePerOpening() throws {
        let desk = try Desk(); desk.app.ask(.start(seconds: 3000)); desk.pass(40); let before = desk.asked; desk.app.openMenu(); #expect(desk.app.nextLook == 1); for _ in 0..<60 { desk.pass(1) }; #expect(desk.asked == before + 1)
    }

    @Test func R301_panelIsNotAWindow() throws { let desk = try Desk(); desk.app.openMenu(); #expect(desk.app.menu != nil); #expect(desk.app.panels.isEmpty) }

    @Test func R301_noKeyWatching() throws {
        for file in try Project.files(in: ["Sources"]) {
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(!text.contains("AXIsProcessTrusted")); #expect(!text.contains("CGEvent")); for line in text.split(separator: "\n") where line.contains("addGlobalMonitor") { #expect(line.firstMatch(of: /[kK]ey|flags|any/) == nil, "\(file.lastPathComponent)") }
        }
    }

    @Test func R302_endTimes() throws {
        for wall in [1_800_021_600.0, 1_800_021_600.4, 1_800_021_599.7] { for title in ["25 minutes", "50 minutes", "90 minutes"] {
            let desk = try Desk(); desk.mac.wall = wall; desk.app.openMenu(); let until = try #require(desk.piece(title)).item.detail; #expect(until.hasPrefix("until ")); #expect(try #require(desk.piece(title)).choose())
            #expect(desk.menu()[0].contains(" \(until). "), "\(wall) \(title)")
        } }
    }

    @Test func R302_returnAloneStartsNothing() throws {
        let desk = try Desk(); desk.app.openMenu(); let panel = try #require(desk.app.menu); #expect(panel.lit == nil); panel.press(enter); panel.press(space); #expect(desk.mac.record == nil); #expect(desk.app.menu === panel)
    }

    @Test func R304_undoGoesWhileOpen() throws {
        let desk = try Desk(); desk.app.ask(.start(seconds: 3000)); desk.pass(25); desk.app.openMenu(); let panel = try #require(desk.app.menu), undo = try #require(desk.piece("Undo")), height = undo.frame.midY, end = desk.mac.record!.end
        panel.light(undo); undo.mouseDown(with: panel.mouse(.leftMouseDown, undo.frame.middle)); desk.pass(6); #expect(desk.piece("Undo") == nil); #expect(panel.lit == nil)
        undo.mouseUp(with: panel.mouse(.leftMouseUp, undo.frame.middle)); panel.press(enter)
        let more = try #require(desk.piece("15 min")); #expect(more.frame.minY < height && height < more.frame.maxY, "15 min took the place of Undo"); let place = NSPoint(x: more.frame.midX, y: height)
        panel.click(place); #expect(desk.mac.record?.end == end); #expect(desk.app.menu === panel); #expect(!more.accessibilityPerformPress())
        desk.mac.wall += 0.6; desk.mac.continuous += 0.6; panel.click(place); #expect(desk.mac.record?.end == end + 900); #expect(desk.app.menu == nil)
        // Pressed before the rows moved, let go after it.
        let late = try Desk(); late.app.ask(.start(seconds: 3000)); late.pass(25); late.app.openMenu(); let other = try #require(late.app.menu), site = try #require(late.piece("15 min")), was = late.mac.record!.end
        site.mouseDown(with: other.mouse(.leftMouseDown, site.frame.middle)); late.pass(20); late.pass(1); site.mouseUp(with: other.mouse(.leftMouseUp, site.frame.middle)); #expect(late.mac.record?.end == was)
    }

    @Test func R207_quitKeepsItsMeaning() throws {
        let desk = try Desk()
        for words in ["Quit Holdfast", "Quit Holdfast (the block continues)"] { desk.app.openMenu(); let quit = try #require(desk.piece("Quit")); #expect(quit.accessibilityLabel() == words); #expect(quit.toolTip == words); #expect(desk.app.menu?.window.allowsToolTipsWhenApplicationIsInactive == true); desk.app.closeMenu(); desk.app.ask(.start(seconds: 3000)) }
    }

    @Test func R309_panelKeyboard() throws {
        for (name, desk, _) in try Self.everyState() {
            let panel = try #require(desk.app.menu), all = panel.pieces.filter { $0.item.action != nil && $0.item.isEnabled }; var chosen: [Action] = []; panel.act = { chosen.append($0) }
            panel.light(nil); var reached: [MenuPiece] = []
            for _ in all { panel.press(tab); reached.append(try #require(panel.lit)) }; #expect(reached.map(\.item.title) == all.map(\.item.title), "\(name)"); panel.press(tab); #expect(panel.lit === all.first)
            panel.press(tab, shift: true); #expect(panel.lit === all.last); panel.light(nil); panel.press(tab, shift: true); #expect(panel.lit === all.last)
            // Down each line, and right along it.
            panel.light(nil); reached = []; panel.press(up); #expect(panel.lit === all.last); panel.light(nil); panel.press(down)
            while true {
                let first = try #require(panel.lit); reached.append(first)
                while true { let now = panel.lit; panel.press(right); if panel.lit === now { break }; reached.append(try #require(panel.lit)) }
                while true { let now = panel.lit; panel.press(left); if panel.lit === now { break } }; #expect(panel.lit === first)
                panel.press(down); if panel.lit === first { break }
            }
            #expect(reached.map(\.item.title) == all.map(\.item.title), "\(name)"); for _ in all { panel.press(up) }; #expect(panel.lit === all.first)
            for key in [enter, space] { chosen = []; for piece in all { panel.light(piece); panel.press(key) }; #expect(chosen == all.compactMap(\.item.action), "\(name)") }
            chosen = []; for piece in all { #expect(piece.accessibilityPerformPress()); panel.click(piece.frame.middle) }; #expect(chosen == all.compactMap(\.item.action).flatMap { [$0, $0] }, "\(name)")
            panel.press(escape); #expect(desk.app.menu == nil)
        }
    }

    @Test func R309_panelNamed() throws {
        for (name, desk, _) in try Self.everyState() {
            let panel = try #require(desk.app.menu); #expect(panel.window.title == "Holdfast"); let children = (panel.ground.accessibilityChildren() ?? []).compactMap { $0 as? MenuPiece }; #expect(children.map(\.item.title) == panel.pieces.map(\.item.title), "\(name)")
            for piece in children {
                #expect(piece.isAccessibilityElement()); #expect(piece.isAccessibilityEnabled() == piece.item.isEnabled)
                if piece.item.action == nil { #expect(piece.accessibilityRole() == .staticText); #expect(piece.accessibilityValue() as? String == piece.item.title) } else { #expect(piece.accessibilityRole() == .button); #expect(piece.accessibilityLabel()?.contains(piece.item.title) == true) }
            }
        }
        let desk = try Desk(); desk.app.openMenu(); #expect(desk.piece("25 minutes")?.accessibilityLabel() == "25 minutes, until 14:26"); desk.app.closeMenu()
        desk.app.ask(.start(seconds: 3000)); desk.app.openMenu(); #expect(desk.piece("15 min")?.accessibilityLabel() == "Add 15 min"); #expect(desk.app.menu?.pieces.first?.accessibilityValue() as? String == "Blocking 3 sites until 14:51. 51 min left.")
    }

    @Test func R309_highlightStays() throws {
        let desk = try Desk(); desk.app.ask(.start(seconds: 3000)); desk.app.openMenu(); let panel = try #require(desk.app.menu), exit = try #require(desk.piece("Emergency exit…")); panel.light(exit)
        desk.pass(60); #expect(panel.lit === exit); desk.app.ask(.requestExit); #expect(panel.lit === exit); #expect(panel.litTitle == "Emergency exit: ready in 10 min…")
    }

    @Test func R309_oneHighlight() throws {
        let desk = try Desk(); desk.app.openMenu(); let panel = try #require(desk.app.menu), first = try #require(desk.piece("25 minutes")), second = try #require(desk.piece("50 minutes")), move = panel.mouse(.mouseMoved, .zero)
        first.mouseEntered(with: move); #expect(panel.lit === first); panel.press(down); #expect(panel.lit === second); #expect(panel.pieces.filter(\.isLit).count == 1)
        first.mouseExited(with: move); #expect(panel.lit === second, "leaving another row changes nothing"); second.mouseExited(with: move); #expect(panel.lit == nil); panel.press(enter); #expect(desk.mac.record == nil)
    }

    @Test func R309_highlightNeedsEnabled() throws {
        let desk = try Desk(); desk.app.ask(.start(seconds: 43_200 - 3700)); desk.pass(31); desk.app.openMenu(); let panel = try #require(desk.app.menu); panel.light(desk.piece("60 min")); #expect(panel.litTitle == "60 min")
        desk.app.ask(.extend(seconds: 900)); #expect(desk.piece("60 min")?.item.isEnabled == false); #expect(panel.lit == nil)
    }

    @Test func R309_panelSizes() throws {
        let states = try Self.everyState(); func piece(_ state: String, _ title: String) -> MenuPiece { states.first { $0.name == state }!.desk.piece(title)! }
        #expect(piece("idle", "Block 3 sites for").face == .systemFont(ofSize: 28, weight: .semibold)); #expect(piece("idle", "25 minutes").face == .systemFont(ofSize: 17, weight: .medium)); #expect(piece("blocking", "Blocking 1 site until 14:51. 50 min left.").face == .systemFont(ofSize: 34, weight: .semibold))
        #expect(piece("blocking", "Add a site…").face == .systemFont(ofSize: 15)); #expect(piece("blocking", "15 min").face == .systemFont(ofSize: 13, weight: .medium)); #expect(piece("idle", "Help").face == .systemFont(ofSize: 13, weight: .medium))
        for (name, desk, _) in states { let words = desk.app.menu!.pieces, heading = words.first { $0.item.kind == .sentence }!.face.pointSize; for other in words where other.item.kind != .sentence { #expect(other.face.pointSize < heading, "\(name)") } }
    }

    /// The contrast of the emergency exit's red on its card, plain and highlighted.
    @Test func R309_redIsReadable() {
        for (name, isDark) in [(NSAppearance.Name.aqua, false), (.darkAqua, true)] { NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
            func parts(_ colour: NSColor) -> [Double] { let c = colour.usingColorSpace(.sRGB)!; return [c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent].map(Double.init) }
            func over(_ base: [Double], _ colour: NSColor) -> [Double] { let c = parts(colour); return (0..<3).map { c[$0] * c[3] + base[$0] * (1 - c[3]) } }
            func light(_ c: [Double]) -> Double { let l = c.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }; return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2] }
            let card = Look.card(isDark).reduce([0, 0, 0]) { over($0, $1) }
            for ground in [card, over(card, Look.highlight)] { let a = light(over(ground, Look.alarm)), b = light(ground); #expect((max(a, b) + 0.05) / (min(a, b) + 0.05) >= 4.5, "\(name.rawValue)") }
        } }
    }

    /// Saves a picture of every state, light, dark and larger, and checks that no words are cut off.
    @Test func R309_panelLightAndDark() throws {
        let folder = Project.root.appending(path: "build/pictures"); try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { Panel.fontScale = 1 }
        let long = (Array(repeating: String(repeating: "a", count: 60), count: 4).joined(separator: ".") + ".com"), many = "[" + (0..<100).map { "\"site\($0).example.com\"" }.joined(separator: ",") + "]"
        for scale in [1.0, 1.5] {
            Panel.fontScale = scale
            var states = try Self.everyState().map { ($0.name, $0.desk) }
            let crowd = try Desk(list: many); crowd.app.ask(.start(seconds: 43_200)); crowd.app.openMenu(); states.append(("100 sites", crowd))
            let tall = try Desk(isNew: true); tall.app.ask(.start(seconds: 43_200)); tall.app.ask(.requestExit); tall.app.ask(.add(long)); tall.app.openMenu(); #expect(tall.drawn().count == 15, "\(tall.drawn().map { $0.prefix(30) })"); states.append(("tallest", tall))
            for (name, desk) in states {
                let panel = try #require(desk.app.menu), size = panel.ground.bounds.size; #expect(size.width == CGFloat(340 * scale)); if scale == 1 { #expect(size.height <= 600, "\(name) is \(size.height)") }
                for piece in panel.pieces {
                    #expect(panel.ground.bounds.contains(piece.frame), "\(name): \(piece.item.title)"); for other in panel.pieces where other !== piece { #expect(!other.frame.insetBy(dx: 0.5, dy: 0.5).intersects(piece.frame), "\(name): \(piece.item.title) and \(other.item.title)") }
                    if piece.item.kind == .sentence { #expect(Look.size(piece.words, width: piece.bounds.width).height <= piece.bounds.height); #expect(piece.item.lines.count == 1 || piece.words.string.split(separator: "\n").allSatisfy { Look.size(Look.words(String($0), piece.face, .labelColor)).width <= piece.bounds.width }, "\(name): a line breaks twice") }
                    else if piece.item.title.contains(long) { #expect(piece.toolTip == piece.item.title); #expect(piece.accessibilityLabel() ?? piece.accessibilityValue() as? String == piece.item.title) }
                    else { #expect(Look.size(piece.words).width <= piece.room, "\(name): \(piece.item.title) is cut off") }
                }
                for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                    panel.window.appearance = NSAppearance(named: appearance); panel.light(name == "idle" ? desk.piece("50 minutes") : nil)
                    let picture = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)); picture.size = size
                    panel.ground.cacheDisplay(in: panel.ground.bounds, to: picture)
                    try picture.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "panel-\(name.replacingOccurrences(of: " ", with: "-"))-\(mode)\(scale > 1 ? "-large" : "").png"))
                }
            }
        }
    }
}
