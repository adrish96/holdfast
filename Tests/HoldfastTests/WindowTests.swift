import AppKit
import Testing
@testable import HoldfastApp
@testable import HoldfastClient
@testable import HoldfastCore
@testable import HoldfastStatus
@testable import holdfastd

/// The windows in the new look (docs/plan/chunk-12.md), never shown.
private enum Key: UInt16 {
    case tab = 48, enter = 36, space = 49, down = 125, up = 126, pageDown = 121, end = 119, home = 115
    var characters: String {
        func special(_ code: Int) -> String { String(UnicodeScalar(code)!) }
        return switch self { case .tab: "\t"; case .enter: "\r"; case .space: " "; case .down: special(NSDownArrowFunctionKey); case .up: special(NSUpArrowFunctionKey); case .pageDown: special(NSPageDownFunctionKey); case .end: special(NSEndFunctionKey); case .home: special(NSHomeFunctionKey) }
    }
}
@MainActor private extension Panel {
    /// A key press. In a window that is not shown, macOS does nothing with some of them, so this makes the call that it makes for them.
    func press(_ key: Key) {
        if key == .tab, !(window.firstResponder is NSText) { return window.selectNextKeyView(nil) }
        if key == .space, let button = window.firstResponder as? NSButton { return button.performClick(nil) }
        if key == .enter, !(self is ExitPanel && window.firstResponder is NSText) { main?.performClick(nil); return }
        window.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key.characters, charactersIgnoringModifiers: key.characters, isARepeat: false, keyCode: key.rawValue)!)
    }
    var allButtons: [KeyButton] { views.compactMap { $0 as? KeyButton } }
    /// The one that Return presses.
    var main: KeyButton? { allButtons.first { $0.keyEquivalent == "\r" && $0.isEnabled } }
    var focus: String { (window.focused as? NSControl)?.spokenName ?? "nothing" }
    func click(_ title: String) { let found = allButtons.first { $0.title == title }; #expect(found != nil, "no button \(title)"); found?.performClick(nil) }
    /// Every text field that is a label, from top to bottom.
    var labels: [NSTextField] { views.compactMap { $0 as? NSTextField }.filter { !$0.isEditable && !$0.stringValue.isEmpty } }
}

@MainActor @Suite(.serialized) struct WindowList {
    private func open(_ list: String? = nil) throws -> (Desk, ListPanel) { let desk = try Desk(list: list); desk.app.perform(.list); return (desk, try #require(desk.panel(ListPanel.self))) }
    private func names(_ panel: ListPanel) -> [String] { (0..<panel.table.numberOfRows).map { let cell = panel.table.view(atColumn: 0, row: $0, makeIfNecessary: true) as! SiteCell; return cell.name.stringValue + (cell.addresses.stringValue.isEmpty ? "" : " " + cell.addresses.stringValue) } }

    @Test func R303_addOpensList() throws {
        for isBlocking in [false, true] {
            // When nothing is blocked, the panel offers this only for an empty list.
            let desk = try Desk(list: isBlocking ? nil : "[]"); if isBlocking { desk.app.ask(.start(seconds: 3000)) }; #expect(desk.choose("Add a site…")); let panel = try #require(desk.panel(ListPanel.self)); #expect(panel.focus == "Address or site"); panel.type("https://exa"); #expect(desk.choose("Your list…"))
            #expect(desk.app.panels.count == 1); #expect(desk.panel(ListPanel.self) === panel); #expect(panel.focus == "Address or site"); #expect(panel.window.fieldEditor(false, for: panel.field)?.string == "https://exa"); if !isBlocking { #expect(desk.asked == 0) }
        }
    }

    @Test func R303_listWords() throws {
        let label = "Paste an address or type a site"
        for (list, first, rows) in [("[]", "Your list is empty.", [String]()), (#"["reddit.com"]"#, "1 site is on your list.", ["Reddit reddit.com"]), (#"["x.com","example.com","linkedin.com"]"#, "3 sites are on your list.", ["X x.com, twitter.com", "example.com", "LinkedIn linkedin.com"])] {
            let (desk, panel) = try open(list); #expect(panel.words == [first, label, "Add"]); #expect(names(panel) == rows); guard !rows.isEmpty else { continue }
            desk.app.ask(.start(seconds: 3000)); #expect(panel.words == [first, "You can remove sites when the block ends at 14:51.", label, "Add"]); #expect(names(panel) == rows)
        }
        let (_, many) = try open("[" + (0..<200).map { "\"site\($0).example.com\"" }.joined(separator: ",") + "]"); #expect(many.words.first == "200 sites are on your list."); #expect(many.table.numberOfRows == 200)
        many.column.layoutSubtreeIfNeeded(); for control in [many.field, many.addButton] as [NSView] { #expect(many.column.bounds.contains(control.convert(control.bounds, to: many.column))) }; #expect(many.window.frame.height < 700)
    }

    @Test func R303_addTwice() throws {
        let (desk, panel) = try open(); panel.type("example.com"); #expect(panel.main?.title == "Add example.com"); panel.press(.enter); #expect(desk.mac.list?.last == "example.com"); #expect(panel.field.stringValue == ""); #expect(panel.focus == "Address or site")
        panel.type("bbc.co.uk/news"); #expect(panel.words.contains { $0.hasPrefix("Added example.com. One more step in Brave") }); #expect(panel.words.contains("This adds all of bbc.co.uk to your list.")); desk.rest(); panel.press(.enter)
        #expect(desk.mac.list?.suffix(2) == ["example.com", "bbc.co.uk"]); #expect(panel.field.stringValue == ""); #expect(panel.focus == "Address or site"); #expect(panel.words.contains { $0.hasPrefix("Added bbc.co.uk.") })
    }

    @Test func R303_typedTextStays() throws {
        let (desk, panel) = try open(); panel.type("https://exam"); let editor = try #require(panel.window.firstResponder as? NSTextView); editor.setSelectedRange(NSRange(location: 5, length: 0))
        func same(_ when: String) { #expect(panel.window.firstResponder === editor, "\(when)"); #expect(editor.string == "https://exam", "\(when)"); #expect(editor.selectedRange() == NSRange(location: 5, length: 0), "\(when)") }
        desk.app.ask(.start(seconds: 1500)); same("start"); _ = desk.serve(.add("example.org")); desk.app.changed(); same("added in Terminal"); #expect(panel.table.numberOfRows == 4); desk.pass(1600); same("end"); desk.app.perform(.addSite); same("opened again")
    }

    @Test func R303_doubleClickRemove() throws {
        let (desk, panel) = try open(); panel.table.selectRowIndexes([1], byExtendingSelection: false); panel.click("Remove"); #expect(desk.mac.list == ["x.com", "linkedin.com"]); #expect(panel.current == nil)
        panel.table.selectRowIndexes([1], byExtendingSelection: false); panel.click("Remove"); #expect(desk.mac.list?.count == 2); desk.rest(); panel.click("Remove"); #expect(desk.mac.list == ["x.com"])
    }

    @Test func R303_doubleClickAdd() throws {
        let (desk, panel) = try open(); panel.set(panel.field, "example.com"); panel.click("Add example.com"); panel.click("Undo adding example.com"); #expect(desk.mac.list?.count == 4); desk.rest(); panel.click("Undo adding example.com"); #expect(desk.mac.list?.count == 3)
        #expect(!panel.words.contains { $0.hasPrefix("Added") || $0.hasPrefix("Undo") })
    }

    @Test func R303_removeByKeyboard() throws {
        let (desk, panel) = try open(); panel.window.makeFirstResponder(panel.table); panel.press(.down); panel.press(.down); #expect(panel.current?.domain == "reddit.com"); panel.press(.tab); #expect(panel.focus == "Remove Reddit"); panel.press(.space)
        #expect(desk.mac.list == ["x.com", "linkedin.com"]); #expect(panel.current == nil); #expect(panel.window.firstResponder === panel.table); desk.rest(); panel.press(.space); #expect(desk.mac.list?.count == 2)
        // The last one: the list is gone, so the keyboard goes to the field.
        for _ in 0..<2 { desk.rest(); panel.press(.up); panel.press(.tab); panel.press(.space) }; #expect(desk.mac.list == []); #expect(panel.focus == "Address or site"); #expect(panel.words.first == "Your list is empty.")
    }

    @Test func R303_mouseMovesRow() throws {
        let (desk, panel) = try open(); panel.column.layoutSubtreeIfNeeded(); panel.table.selectRowIndexes([0], byExtendingSelection: false); panel.window.makeFirstResponder(panel.removeButton); #expect(panel.focus == "Remove X")
        let list = try #require(panel.table.superview), place = list.convert(NSPoint(x: 40, y: panel.table.rect(ofRow: 1).midY), to: nil)
        list.mouseMoved(with: NSEvent.mouseEvent(with: .mouseMoved, location: place, modifierFlags: [], timestamp: 0, windowNumber: panel.window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!)
        #expect(panel.current?.domain == "reddit.com"); #expect(panel.window.firstResponder === panel.table); panel.press(.space); #expect(desk.mac.list == nil, "the saved list was never touched")
    }

    @Test func R303_rowNames() throws {
        let long = Array(repeating: String(repeating: "a", count: 60), count: 4).joined(separator: ".") + ".com", (desk, panel) = try open("[\"x.com\",\"example.com\",\"\(long)\"]")
        for (row, spoken) in ["X, x.com, twitter.com", "example.com", long].enumerated() { let cell = try #require(panel.table.view(atColumn: 0, row: row, makeIfNecessary: true) as? SiteCell); #expect(cell.accessibilityLabel() == spoken); #expect(cell.toolTip == spoken); panel.table.selectRowIndexes([row], byExtendingSelection: false); #expect(panel.removeButton.spokenName == "Remove \(["X", "example.com", long][row])") }
        // VoiceOver can also remove from the row itself, but not in a block.
        #expect((panel.table.view(atColumn: 0, row: 1, makeIfNecessary: true)?.accessibilityCustomActions() ?? []).map(\.name) == ["Remove example.com"]); desk.app.ask(.start(seconds: 3000)); panel.table.reloadData()
        #expect(panel.table.view(atColumn: 0, row: 1, makeIfNecessary: true)?.accessibilityCustomActions()?.first?.handler?() != true || desk.mac.list?.count == 3); #expect(desk.mac.list?.count == 3)
    }

    @Test func R304_undoInList() throws {
        for isBlocking in [false, true] {
            let (desk, panel) = try open(); if isBlocking { desk.app.ask(.start(seconds: 3000)) }; let hosts = desk.mac.hosts; panel.set(panel.field, "example.com"); desk.rest(); panel.click("Add example.com"); #expect(desk.mac.hosts.contains("example.com") == isBlocking); desk.pass(10); panel.click("Undo adding example.com"); #expect(desk.mac.list?.count ?? 3 == 3); #expect(desk.mac.hosts == hosts)
            desk.rest(); panel.set(panel.field, "example.com"); panel.click("Add example.com"); for _ in 0..<31 { desk.pass(1) }; #expect(panel.undoButton.isHidden); #expect(panel.words.contains { $0.hasPrefix("Added example.com.") }); #expect(desk.mac.list?.count == 4)
        }
    }
}

@MainActor @Suite(.serialized) struct WindowExit {
    private func ready() throws -> (Desk, ExitPanel) {
        let desk = try Desk(); desk.app.ask(.start(seconds: 5400)); desk.pass(40); desk.app.perform(.exit); let panel = try #require(desk.panel(ExitPanel.self)); panel.press("Start the wait"); desk.pass(600); panel.window.makeFirstResponder(panel.sentence); return (desk, panel)
    }

    @Test func R305_sentenceColours() throws {
        func parts(_ typed: String) -> [String] { let all = Typing(typed, of: exitSentence); return [all.right, all.wrong, all.next] }
        #expect(parts("") == ["", "", exitSentence]); #expect(parts("I am cho") == ["I am cho", "", "osing to stop working now."]); #expect(parts("I am chosing") == ["I am cho", "sing", "osing to stop working now."]); #expect(parts("i") == ["", "i", exitSentence])
        #expect(parts("  ") == ["  ", "", exitSentence]); #expect(parts(exitSentence + " ") == [exitSentence + " ", "", ""]); #expect(parts(exitSentence + "x") == [exitSentence, "x", ""]); #expect(parts("I  am") == ["I ", " am", "am choosing to stop working now."])
        // In the window, letter by letter, and back again.
        let (_, panel) = try ready()
        for letter in "I am chosing" { panel.type(String(letter)); let now = panel.sentence.parts; #expect(now == Typing(panel.editor.string, of: exitSentence)); #expect(now.right + now.next == exitSentence) }
        #expect(panel.sentence.parts.wrong == "sing"); for _ in 0..<4 { panel.editor.deleteBackward(nil) }; #expect(panel.sentence.parts == Typing("I am cho", of: exitSentence)); #expect(panel.sentence.parts.wrong == "")
        // The wrong letters are underlined too, so the red is not needed.
        panel.type("x"); let looks = try #require(panel.editor.textStorage); #expect(looks.attribute(.underlineStyle, at: 8, effectiveRange: nil) as? Int == NSUnderlineStyle.thick.rawValue); #expect(looks.attribute(.underlineStyle, at: 7, effectiveRange: nil) == nil)
    }

    @Test func R305_greyIsNotTyped() throws {
        let (desk, panel) = try ready(); func values() -> [String] { [panel.editor.string, panel.sentence.stringValue, panel.sentence.accessibilityValue() as? String ?? "nil", panel.editor.accessibilityValue() as? String ?? "nil"] }
        #expect(values() == ["", "", "", ""]); panel.type("I am cho"); #expect(values() == Array(repeating: "I am cho", count: 4)); panel.editor.selectAll(nil); #expect(panel.editor.selectedRange() == NSRange(location: 0, length: 8))
        panel.press(.tab); #expect(panel.sentence.stringValue == "I am cho"); #expect(panel.focus == "Cancel the exit", "\(panel.focus)"); #expect(panel.sentence.spokenName == "Type the sentence: \(exitSentence)"); #expect(desk.mac.record != nil)
    }

    /// Where each typed letter stands in the editor, against where it stands in the whole grey sentence.
    @Test func R305_wordsDoNotMove() throws {
        let (_, panel) = try ready(), editor = panel.editor; panel.column.layoutSubtreeIfNeeded()
        let page = NSLayoutManager(), room = NSTextContainer(size: NSSize(width: Panel.width - 40, height: 1e6)), whole = NSTextStorage(attributedString: Look.words(exitSentence, Panel.font(28, .semibold), .labelColor)); room.lineFragmentPadding = 2; page.addTextContainer(room); whole.addLayoutManager(page); page.ensureLayout(for: room)
        var worst: CGFloat = 0, heights: Set<CGFloat> = []
        for (index, letter) in exitSentence.enumerated() {
            panel.type(String(letter)); panel.column.layoutSubtreeIfNeeded(); heights.insert(panel.window.frame.height); #expect(editor.string == String(exitSentence.prefix(index + 1)))
            for at in 0...index {
                let real = panel.sentence.convert(panel.window.convertFromScreen(editor.firstRect(forCharacterRange: NSRange(location: at, length: 1), actualRange: nil)), from: nil), glyph = page.glyphIndexForCharacter(at: at)
                worst = max(worst, abs(real.minX - page.location(forGlyphAt: glyph).x), abs(real.midY - page.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).midY))
            }
        }
        #expect(worst < 1.5); #expect(heights.count == 1)
    }

    @Test func R305_returnOnlyWhenRight() throws {
        let desk = try Desk(); desk.app.ask(.start(seconds: 5400)); desk.pass(40); desk.app.perform(.exit); let panel = try #require(desk.panel(ExitPanel.self)); panel.press(.enter); #expect(panel.step == .start); #expect(desk.mac.record?.exitWait == nil)
        panel.press("Start the wait"); panel.press(.enter); #expect(desk.mac.record?.exitWait != nil); #expect(desk.app.panels.count == 1); desk.pass(600); panel.window.makeFirstResponder(panel.sentence)
        for letter in exitSentence { panel.press(.enter); #expect(desk.mac.record != nil); panel.type(String(letter)) }; #expect(panel.editor.string == exitSentence, "Return never loses what was typed"); panel.press(.enter); #expect(desk.mac.isClean)
    }

    /// Security review 5, N2: Control-K in another field and Control-Y here, and the selected text through Accessibility.
    @Test func R305_noWayAroundTyping() throws {
        let (desk, panel) = try ready(), other = NSTextView(), check = NSTextView(); other.string = exitSentence; other.setSelectedRange(NSRange(location: 0, length: 0)); other.deleteToEndOfParagraph(nil); #expect(other.string == ""); check.yank(nil); #expect(check.string == exitSentence, "the cut text can be put back elsewhere")
        for (name, trick) in [("yank", { panel.editor.yank(nil) }), ("selected text", { panel.editor.setAccessibilitySelectedText(exitSentence) })] as [(String, () -> Void)] { panel.tell(panel.note, ""); trick(); #expect(panel.editor.string == "", "\(name)"); #expect(panel.note.stringValue == "Please type the sentence. Pasting is turned off here.", "\(name)") }
        // Other programs meet the cell, so there as well, and with the keyboard elsewhere.
        for isFocused in [true, false] { panel.window.makeFirstResponder(isFocused ? panel.sentence : panel.endButton); for target in [panel.sentence, try #require(panel.sentence.cell)] as [NSObject] { (target as? any NSAccessibilityProtocol)?.setAccessibilitySelectedText(exitSentence); target.accessibilitySetValue(exitSentence, forAttribute: .selectedText); #expect(panel.sentence.typed == "", "\(isFocused) \(type(of: target))") } }
        // Text put straight into the editor, whole or in place of typed letters, is thrown out. What was typed stays.
        panel.window.makeFirstResponder(panel.sentence); panel.type("I am cho"); for text in [exitSentence, "I am choo", "I am chx"] { panel.editor.textStorage?.replaceCharacters(in: NSRange(location: 0, length: panel.editor.string.utf16.count), with: text); #expect(panel.sentence.typed == "I am cho"); #expect(panel.editor.string == "I am cho") }
        panel.editor.textStorage?.append(NSAttributedString(string: "osing to stop working now")); panel.type("."); #expect(panel.sentence.typed != exitSentence, "a key press does not make it count")
        panel.confirm(); #expect(desk.mac.record != nil)
    }

    /// Other programs meet the field's cell and not the field. Neither may fill in the sentence, wherever the keyboard is.
    @Test func R305_onlyTheEditorCounts() throws {
        for isFocused in [true, false] { for isCell in [true, false] {
            let (desk, panel) = try ready(); panel.window.makeFirstResponder(isFocused ? panel.sentence : panel.endButton); let target: NSObject = isCell ? try #require(panel.sentence.cell) : panel.sentence
            (target as? any NSAccessibilityProtocol)?.setAccessibilityValue(exitSentence); target.accessibilitySetValue(exitSentence, forAttribute: .value); #expect(panel.sentence.typed == "", "\(isFocused) \(isCell)")
            panel.confirm(); #expect(desk.mac.record != nil); panel.window.makeFirstResponder(panel.sentence); #expect(panel.editor.string == ""); panel.confirm(); #expect(desk.mac.record != nil); panel.type(exitSentence); panel.confirm(); #expect(desk.mac.isClean)
        } }
    }
}

@MainActor @Suite(.serialized) struct WindowStatus {
    private func rows(_ panel: Panel) -> [(words: String, mark: String, spoken: String)] { panel.views.compactMap { $0 as? Row }.compactMap { row in row.subviews.compactMap { $0 as? NSImageView }.first.map { mark in (row.subviews.flatMap(\.subviews).compactMap { ($0 as? NSTextField)?.stringValue }.joined(separator: "|"), mark.identifier?.rawValue ?? "", row.spoken) } } }
    private let safari = "New visits are blocked. Open tabs may keep working, and a VPN can get around it."

    /// The marks and the spoken rows. What is spoken is the whole line that the app showed before.
    @Test func R307_marks() throws {
        let desk = try Desk(); desk.app.world.otherBrowsers = { ["Arc"] }; desk.app.perform(.status); let panel = try #require(desk.panel(StatusPanel.self))
        func write(_ on: Bool, _ hidden: Bool, _ sites: [String]) throws { desk.isBraveOpen = true; try JSONEncoder().encode([BrowserRow(browser: "Brave", on: on, sites: sites, seen: desk.mac.wall - 1), BrowserRow(browser: "Brave private", on: hidden, sites: sites, seen: desk.mac.wall - 1)]).write(to: URL(filePath: desk.app.world.files.user + "/status.json")); desk.app.refresh() }
        let four = ["x.com", "twitter.com", "reddit.com", "linkedin.com"], tick = "checkmark.circle.fill", triangle = "exclamationmark.triangle.fill", half = "circle.lefthalf.filled", empty = "circle"
        var now = rows(panel); #expect(now.map(\.mark) == [empty, half, half, empty]); #expect(now[0].words == "Brave|Not open. Holdfast checks it when you open it."); #expect(now[0].spoken == "Brave: not open. Holdfast checks it when you open it.")
        #expect(now[1].words == "Safari|Basic cover only. \(safari)"); #expect(now[2].spoken == "Arc: basic cover only. \(safari)"); #expect(now[3].words == "Brave's Tor windows|Not covered."); #expect(now[3].spoken == "Brave's Tor windows are not covered.")
        try write(true, true, four); now = rows(panel); #expect(now[0].mark == tick); #expect(now[0].spoken == "Brave: fully covered.")
        try write(true, false, four); now = rows(panel); #expect(now.map(\.mark) == [tick, triangle, half, half, empty]); #expect(now[1].spoken == "Brave, private windows: needs attention. In brave://extensions, open Holdfast's details and turn on \"Allow in Private\".")
        try write(true, true, []); #expect(rows(panel)[0].mark == triangle); try write(false, true, four); #expect(rows(panel)[0].mark == triangle)
        #expect(rows(panel).allSatisfy { ($0.mark == tick) == $0.words.hasSuffix("|Fully covered.") })
    }

    @Test func R307_troubleRows() throws {
        for (health, words) in [(Health.hostsNotBlocking, "The hosts file could not be changed, so some sites may open. Check that /etc/hosts is an ordinary, unlocked file. Holdfast keeps trying."), (.cannotSave, "The block could not be saved, so restarting the Mac may end it early. Check that your disk is not full. Holdfast keeps trying."),
                                (.notRunning, "The service is not running, so the block may not end by itself. Restart the Mac. If sites are still blocked after 14:51, run: sudo /usr/local/libexec/holdfast/rescue.sh")] {
            let desk = try Desk(); desk.app.ask(.start(seconds: 3000)); desk.pass(31); desk.health = health; desk.app.askStatus(); desk.app.perform(.status); let panel = try #require(desk.panel(StatusPanel.self))
            #expect(panel.words.first == "Blocking X, Reddit and LinkedIn until 14:51. 50 min left."); let first = try #require(rows(panel).first); #expect(first.words == "Needs attention|" + words); #expect(first.mark == "exclamationmark.triangle.fill"); #expect(first.spoken.hasPrefix("Needs attention: "))
        }
        let ended = try Desk(); ended.app.ask(.start(seconds: 3000)); ended.isEnding = true; ended.app.askStatus(); ended.app.perform(.status)
        #expect(try #require(ended.panel(StatusPanel.self)).words.prefix(2) == ["The block has ended, but the hosts file could not be cleaned.", "Holdfast is still trying. To fix it now, run: sudo /usr/local/libexec/holdfast/rescue.sh"])
    }

    @Test func R309_keyboardStays() throws {
        let desk = try Desk(); desk.app.ask(.start(seconds: 5400)); desk.app.perform(.status); let panel = try #require(desk.panel(StatusPanel.self)); panel.window.setFrameOrigin(NSPoint(x: 100, y: 200)); let button = try #require(panel.allButtons.last), top = panel.window.frame.maxY, before = panel.words
        panel.window.makeFirstResponder(button); desk.pass(61); #expect(panel.words != before); #expect(panel.window.firstResponder === button, "only the minutes changed"); #expect(panel.window.frame.maxY == top)
        desk.isBraveOpen = true; desk.app.refresh(); #expect(panel.focus == "Blocked visits…", "built again"); #expect(panel.window.frame.maxY == top); panel.window.makeFirstResponder(panel.counting); desk.isBraveOpen = false; desk.app.refresh(); #expect(panel.focus == "Count blocked visits")
        let setup = try Desk(); setup.app.perform(.setup); let steps = try #require(setup.panel(SetupPanel.self)); steps.press("Start"); while steps.step != .practice { steps.press("Skip this step") }; steps.press("Start the practice block"); let skip = try #require(steps.allButtons.first { $0.title == "Skip this step" }); steps.window.makeFirstResponder(skip); setup.pass(61); #expect(steps.window.firstResponder === skip)
    }

    @Test func R310_deleteIsDeliberate() throws {
        let desk = try Desk(); for _ in 0..<3 { desk.app.counts.add(Site.defaults[1]) }; let panel = CountsPanel(app: desk.app); panel.show(); #expect(panel.words == ["Blocked visits in the last 30 days.", "Brave only. Kept on this Mac for 30 days. Holdfast counts the site, not the page.", "Delete all counts…", "Close"])
        panel.window.makeFirstResponder(panel.allButtons.first); #expect(panel.focus == "Delete all counts…"); panel.press(.space); #expect(panel.words.first == "Delete all counts?"); #expect(panel.focus == "Cancel"); panel.press(.space); #expect(panel.words.first == "Blocked visits in the last 30 days."); panel.press(.enter); #expect(desk.app.counts.rows().count == 1)
    }

    @Test func R311_emptyListMovesOn() throws {
        let desk = try Desk(list: "[]"); desk.app.perform(.setup); let panel = try #require(desk.panel(SetupPanel.self)); panel.press("Start"); while panel.step != .practice { panel.press("Skip this step") }
        #expect(panel.words.first == "Your list is empty."); desk.app.ask(.add("example.com")); #expect(panel.words.prefix(2) == ["Try it.", "This blocks example.com for 2 minutes. Open one of them in Brave and in Safari to see what happens."])
    }
}

@MainActor @Suite(.serialized) struct WindowLook {
    /// The large text of every state and the button that Return presses, from the plan.
    @Test func R309_returnMatchesTable() throws {
        let table: [String: (large: String, main: String?)] = [
            "length": ("Block 3 sites for how long?", nil), "list": ("3 sites are on your list.", nil), "add": ("3 sites are on your list.", "Add youtube.com"), "message": ("Holdfast may not be fully installed.", "Done"), "status": ("Nothing is blocked. 3 sites are on your list.", nil), "help": ("Using Holdfast", "Done"),
            "counts empty": ("No blocked visits counted.", nil), "counts": ("Blocked visits in the last 30 days.", nil), "counts off": ("Counting is off.", nil), "counts question": ("Delete all counts?", nil),
            "setup hello": ("Holdfast blocks distracting sites for a time you set.", "Start"), "setup brave": ("Add Holdfast to Brave.", nil), "setup details": ("Cover private windows too.", "Next"), "setup notices": ("Holdfast can tell you when five minutes are left, when a block ends, and when it may be time for a break.", "Turn on notifications"),
            "setup practice": ("Try it.", "Start the practice block"), "setup finished": ("Holdfast works, but Brave is not fully covered yet.", "Done"), "list empty": ("Your list is empty.", nil), "list added": ("4 sites are on your list.", nil),
            "exit too late": ("This block ends by itself at 14:06, before a 10-minute wait would be over.", "Keep blocking"), "exit done": ("The block has ended.", "Done"), "status trouble": ("Blocking X, Reddit and LinkedIn until 15:31. 90 min left.", nil), "status in a block": ("Blocking X, Reddit and LinkedIn until 15:31. 90 min left.", nil),
            "list in a block": ("3 sites are on your list.", nil), "exit": ("You can end this block in 10 minutes.", nil), "exit waiting": ("You can end this block in 10 min.", nil),
        ]
        var seen: Set<String> = []
        for (name, panel) in AppAccess.everyPanel(try Desk()) {
            #expect(panel.allButtons.filter(\.isMain).count <= 1, "\(name)"); #expect(panel.allButtons.first(where: \.isMain) === panel.main, "\(name): filled exactly when Return presses it")
            guard let (large, main) = table[name] else { #expect(["exit half typed", "exit wrong letter", "exit ready"].contains(name)); #expect(panel.main == nil); continue }
            seen.insert(name); #expect(panel.labels.first?.stringValue == large, "\(name)"); #expect(panel.main?.title == main, "\(name)")
        }
        #expect(seen == Set(table.keys)); #expect(table.count == 25)
    }

    @Test func R309_windowSizes() throws {
        for (name, panel) in AppAccess.everyPanel(try Desk()) {
            panel.column.layoutSubtreeIfNeeded(); #expect(panel.window.frame.width == 440, "\(name)"); #expect(panel.window.styleMask == [.borderless, .nonactivatingPanel])
            let sizes = panel.labels.map { ($0.attributedStringValue.attribute(.font, at: 0, effectiveRange: nil) as? NSFont ?? $0.font!).pointSize }, isTyping = panel is ExitPanel && name.contains(/typed|letter|ready/)
            #expect(sizes.filter { $0 == 28 }.count == (isTyping ? 0 : 1), "\(name) \(sizes)"); if !isTyping { #expect(sizes.first == 28, "\(name)") }; #expect(sizes.allSatisfy { [13, 15, 28].contains($0) }, "\(name) \(sizes)")
            for button in panel.allButtons { #expect(button.frame.height == (button.isSmall ? 28 : 32), "\(name) \(button.title)"); if button.isMain { #expect(!button.isDescendant(of: panel.window.middle!), "\(name) \(button.title)") } }
        }
    }

    @Test func R309_fitsTheScreen() throws {
        let desk = try Desk(list: "[" + (0..<200).map { "\"site\($0).example.com\"" }.joined(separator: ",") + "]"), screen = NSRect(x: 0, y: 60, width: 1200, height: 600); desk.app.world.otherBrowsers = { ["Arc", "Firefox", "Google Chrome", "Orion", "Vivaldi", "Zen"] }; desk.app.world.screen = { _ in screen }
        for (name, action) in [("help", Action.help), ("status", .status), ("list", .list), ("message", .fix)] {
            desk.app.perform(action); let panel = try #require(desk.app.panels.last), scroll = try #require(panel.window.middle); panel.column.layoutSubtreeIfNeeded(); #expect(panel.window.frame.height <= 600, "\(name)"); #expect(screen.contains(panel.window.frame)); #expect(panel.column.fittingSize.height <= 600 || panel.window.frame.height == 600)
            for control in Panel.controls(in: panel.column) { panel.window.makeFirstResponder(control); panel.column.layoutSubtreeIfNeeded(); if control.isDescendant(of: scroll), !(control is NSTableView) { #expect(scroll.contentView.bounds.contains(control.convert(control.bounds, to: scroll.documentView)), "\(name): \(control.accessibilityLabel() ?? "")") } else if !(control is NSTableView) { #expect(panel.column.bounds.contains(control.convert(control.bounds, to: panel.column)), "\(name)") } }
            guard name == "help" else { continue }
            let clip = scroll.contentView; #expect(clip.bounds.minY == 0); panel.press(.down); #expect(clip.bounds.minY == 40); panel.press(.pageDown); #expect(clip.bounds.minY > 40); panel.press(.end); #expect(abs(clip.bounds.maxY - scroll.documentView!.frame.height) < 1); panel.press(.home); #expect(clip.bounds.minY == 0)
        }
        // The top edge stays, unless the bottom would leave the screen.
        #expect(Panel.frame(NSRect(x: 5, y: 300, width: 440, height: 200), NSSize(width: 440, height: 400), NSRect(x: 0, y: 0, width: 1000, height: 700)) == NSRect(x: 5, y: 100, width: 440, height: 400)); #expect(Panel.frame(NSRect(x: 5, y: 100, width: 440, height: 200), NSSize(width: 440, height: 400), NSRect(x: 0, y: 50, width: 1000, height: 700)).minY == 50)
    }

    /// From the colours and not from pictures, for words, large words and marks, on both backgrounds.
    @Test func R309_windowContrast() {
        for (name, isDark) in [(NSAppearance.Name.aqua, false), (.darkAqua, true)] { NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
            func parts(_ colour: NSColor) -> [Double] { let c = colour.usingColorSpace(.sRGB)!; return [c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent].map(Double.init) }
            func over(_ base: [Double], _ colour: NSColor) -> [Double] { let c = parts(colour); return (0..<3).map { c[$0] * c[3] + base[$0] * (1 - c[3]) } }
            func light(_ c: [Double]) -> Double { let l = c.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }; return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2] }
            func contrast(_ colour: NSColor, _ ground: [Double]) -> Double { let a = light(over(ground, colour)), b = light(ground); return (max(a, b) + 0.05) / (min(a, b) + 0.05) }
            let ground = Look.ground(isDark).reduce([0, 0, 0]) { over($0, $1) }, card = Look.card(isDark).reduce([0, 0, 0]) { over($0, $1) }
            for (place, base) in [("ground", ground), ("card", card), ("lit row", over(ground, Look.highlight))] {
                for (what, colour, least) in [("words", NSColor.labelColor, 4.5), ("small grey", Look.grey, 4.5), ("red", Look.alarm, 4.5), ("large grey", .secondaryLabelColor, 3.0)] { #expect(contrast(colour, base) >= least, "\(name.rawValue) \(what) on \(place)") }
            }
            #expect(contrast(.controlAccentColor, card) >= 3, "\(name.rawValue) marks"); #expect(contrast(Look.grey, card) >= 3)
        } }
    }
}
