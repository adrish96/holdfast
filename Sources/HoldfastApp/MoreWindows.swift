import AppKit
import HoldfastClient
import HoldfastCore
import HoldfastStatus

extension Panel {
    /// "Brave: not open. Holdfast checks it." as a mark, a name and the rest.
    func browser(_ words: String) -> Row {
        if words == Wording.tor { return line("Brave's Tor windows", "Not covered.", mark: Mark.none, spoken: words) }
        let parts = words.split(separator: ": ", maxSplits: 1).map(String.init), detail = parts.last!.prefix(1).uppercased() + parts.last!.dropFirst()
        let mark: Mark = parts[0] == "Needs attention" || detail.hasPrefix("Needs attention") ? .attention : detail.hasPrefix("Fully") ? .full : detail.hasPrefix("Basic") ? .basic : .none
        return line(parts[0], detail, mark: mark, spoken: words)
    }
}

/// How things are: the block, each browser, and the two switches.
final class StatusPanel: Panel {
    private var shown: [String] = [], heading = NSTextField()
    private(set) var notices = NSSwitch(), counting = NSSwitch()

    init(app: Controller) { super.init(app: app, title: "Status") }

    /// The large sentence, and what follows it.
    private var opening: (String, String) { let words = shown[0], cut = words.range(of: ". ")!; return (words[..<cut.lowerBound] + ".", String(words[cut.upperBound...])) }

    override func build() {
        shown = app.statusRows
        let (first, rest) = opening
        heading = sentence(first, grey: app.state.isEnding ? "" : rest); if app.state.isEnding { text(rest) }
        card(shown.dropFirst().map(browser))
        notices = toggle("Notifications", app.world.settings.wantsNotices) { [weak self] on in self?.app.setNotices(on) }
        counting = toggle("Count blocked visits", app.counts.isOn) { [weak self] on in self?.app.counts.turn(on: on) }
        let refused = "macOS is not letting Holdfast show notifications. To change that, open System Settings, then Notifications, then Holdfast."
        card([line("Notifications", app.areNoticesRefused ? refused : "", end: notices), line("Count blocked visits", end: counting)])
        buttons([button("Open setup") { [weak self] in self?.app.perform(.setup) }, button("Blocked visits…") { [weak self] in self.map { $0.app.open(CountsPanel(app: $0.app)) } }])
    }

    private final class Switch: NSSwitch {
        var act: ((Bool) -> Void)?
        override var canBecomeKeyView: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }
        @objc func flipped() { act?(state == .on) }
    }
    private func toggle(_ title: String, _ isOn: Bool, _ act: @escaping (Bool) -> Void) -> NSSwitch {
        let toggle = Switch(); toggle.state = isOn ? .on : .off; toggle.target = toggle; toggle.action = #selector(Switch.flipped); toggle.act = act
        toggle.spokenName = title; return toggle
    }
    override func refresh() {
        let now = app.statusRows
        guard now != shown else { return }
        // Only the minutes changed: nothing else moves, and the keyboard and VoiceOver stay where they are.
        if !app.state.isEnding, now.dropFirst() == shown.dropFirst() { shown = now; let (first, rest) = opening; say(heading, first, grey: rest); fit() } else { rebuild() }
    }
}

/// The blocked visits of the last 30 days.
final class CountsPanel: Panel, NSTableViewDataSource, NSTableViewDelegate {
    let table = NSTableView()
    private(set) var rows: [VisitCounts.Row] = []
    private var isAsking = false

    init(app: Controller) { super.init(app: app, title: "Blocked visits") }

    override func build() {
        rows = app.counts.rows()
        if isAsking {
            sentence("Delete all counts?"); text("This can't be undone.")
            return buttons([button("Cancel") { [weak self] in self?.isAsking = false; self?.rebuild() }, button("Delete", isAlarm: true) { [weak self] in self?.isAsking = false; self?.app.counts.deleteAll(); self?.rebuild() }])
        }
        let isOn = app.counts.isOn
        sentence(!isOn ? "Counting is off." : rows.isEmpty ? "No blocked visits counted." : "Blocked visits in the last 30 days.")
        if !isOn { text("Older counts stay until you delete them.") }
        if rows.isEmpty { if !isOn { text("No blocked visits counted.") } } else {
            let scale = Self.fontScale, high = 34 * scale
            table.tableColumns.forEach(table.removeTableColumn)
            for (name, width) in [("Day", 120.0), ("Site", 180), ("Visits", 60)] {
                let column = NSTableColumn(identifier: .init(name)); column.width = width * scale; column.headerCell.attributedStringValue = Look.words(name, Self.font(13, .medium), Look.grey); table.addTableColumn(column)
            }
            table.dataSource = self; table.delegate = self; table.rowHeight = high; table.intercellSpacing = NSSize(width: 0, height: 0); table.style = .inset; table.backgroundColor = .clear; table.gridStyleMask = .solidHorizontalGridLineMask
            table.selectionHighlightStyle = .none; table.focusRingType = .none; table.spokenName = "Blocked visits by day and site"; table.reloadData()
            let scroll = NSScrollView(); scroll.documentView = table; scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.verticalScrollElasticity = .none
            // Half a row more shows that there are more.
            scroll.heightAnchor.constraint(equalToConstant: high * (rows.count > 6 ? 6.5 : CGFloat(rows.count)) + (table.headerView?.frame.height ?? 0) + 14).isActive = true
            add(Box(scroll, width: Self.width), after: 14)
            text("Brave only. Kept on this Mac for 30 days. Holdfast counts the site, not the page.", small: true)
        }
        buttons([button("Delete all counts…", isEnabled: !rows.isEmpty) { [weak self] in self?.isAsking = true; self?.rebuild() }, button("Close") { [weak self] in self?.leave() }])
    }
    override func refresh() { if app.counts.rows() != rows { rebuild() } }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func cell(_ row: Int, _ name: String) -> String {
        let entry = rows[row]
        return name == "Day" ? entry.day : name == "Site" ? (try? Site(entry.site))?.displayName ?? entry.site : "\(entry.count)"
    }
    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? { column.map { word(cell(row, $0.identifier.rawValue)) } }
}

/// First-time setup, one step at a time. It moves on by watching the same facts as the status window.
final class SetupPanel: Panel {
    enum Step: Int, CaseIterable { case hello, brave, details, sites, notices, practice, finished }
    private(set) var step = Step.hello
    private var before: [String] = [], practised = false

    init(app: Controller) {
        super.init(app: app, title: "Set up Holdfast")
        // The user goes to Brave and back, so it stays, on every Space, and can be dragged out of the way.
        staysUntil = .infinity; window.isMovableByWindowBackground = true; window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }
    /// The step is kept until the user is done.
    var isDone = false
    override var keeps: Double { isDone ? 0 : .infinity }

    static let folder = "/Library/Application Support/Holdfast/Extension"

    /// Sites that the user added and Brave has not allowed yet.
    private var waiting: [Site] { if case .needsOK(let sites) = app.brave(app.state.list).normal { return sites }; return [] }
    private var isConnected: Bool { switch app.brave(app.state.list).normal { case .full, .needsOK: true; default: false } }

    /// Everything that can change what this step shows. Not the minutes: they would build the window again each time.
    private var facts: [String] { ["\(step)", "\(isConnected)", waiting.map(\.domain).joined(), step == .sites ? app.browserRows.first ?? "" : "", "\(app.state.block?.end ?? 0)", "\(app.state.list.isEmpty)", practised || step == .finished ? app.browserRows.joined() : "", app.message ?? ""] }

    override func refresh() { if facts != before { rebuild() } }

    override func build() {
        before = facts
        func next() -> KeyButton { button("Next", key: "\r") { [weak self] in self?.go(1) } }
        var main: [NSView] = []
        switch step {
        case .hello:
            sentence("Holdfast blocks distracting sites for a time you set."); text("Setup takes about five minutes. Nothing you do here leaves this Mac.")
            return buttons([button("Start", key: "\r") { [weak self] in self?.go(1) }])
        case .brave:
            sentence("Add Holdfast to Brave."); text("This lets it switch open tabs to a block page."); text("If this is in the way, drag it aside.", small: true)
            card(["1. In Brave, go to brave://extensions.",
                  "2. Turn on Developer mode, at the top right. Brave needs this for any extension that is not from its store. Leave it on, or Brave turns Holdfast off.",
                  "3. Click Load unpacked, press Command-Shift-G, paste the folder and press Return twice."].map { line($0) })
            row([button("Copy brave://extensions") { [weak self] in self?.app.world.copy("brave://extensions") }, button("Copy the folder") { [weak self] in self?.app.world.copy(Self.folder) }])
            text("Brave may ask if Holdfast can access X, Reddit and LinkedIn. This lets it block them. It cannot see any other site.", small: true)
            if isConnected { text("Brave is connected.", bold: true); main = [next()] }
        case .details:
            sentence("Cover private windows too.")
            text("In brave://extensions, open Holdfast's details and turn on \"Allow in Private\". Check that \"Allow access to file URLs\" is on: Holdfast's block page is a file on this Mac.")
            main = [next()]
        case .sites:
            sentence("Allow the sites you added.")
            switch app.brave(app.state.list).normal {
            case .needsOK(let sites): text("Click the Holdfast button in Brave, then click Allow \(sites.count == 1 ? sites[0].displayName : "for each site").")
            case .full: text("Brave is ready for every site on your list.")
            case .off, .notOpen: app.browserRows.prefix(1).forEach { text($0) }
            }
            main = [next()]
        case .notices:
            sentence("Holdfast can tell you when five minutes are left, when a block ends, and when it may be time for a break."); text("macOS will ask if that is all right.")
            main = [button("Turn on notifications", key: "\r") { [weak self] in self?.app.setNotices(true, asking: true); self?.go(1) }, button("No thanks") { [weak self] in self?.app.setNotices(false); self?.go(1) }]
        case .practice:
            if let block = app.state.block {
                if practised { sentence("Blocking until \(app.state.time(block.end))."); card(app.browserRows.map(browser)) }
                else { sentence("A block is already running until \(app.state.time(block.end)), so there is no need for a practice one.") }
                main = [next()]
            } else if app.state.list.isEmpty {
                sentence("Your list is empty."); text("Add a site first."); main = [button("Add a site…", key: "\r") { [weak self] in self?.app.perform(.addSite) }]
            } else {
                sentence("Try it."); text("This blocks \(Wording.names(app.state.list)) for 2 minutes. Open one of them in Brave and in Safari to see what happens.")
                main = [practised ? next() : button("Start the practice block", key: "\r") { [weak self] in self?.practise() }]
            }
        case .finished:
            let brave = app.brave(app.state.list)
            if brave.normal == .full, brave.privateWindows { sentence("You are set."); text("To start a block, click the Holdfast icon in the menu bar and pick a time.") } else {
                sentence("Holdfast works, but Brave is not fully covered yet."); card(app.browserRows.map(browser))
                text("You can come back to this: choose Status, then Open setup.")
            }
            return buttons([button("Done", key: "\r") { [weak self] in self?.isDone = true; self?.leave() }, button("Back") { [weak self] in self?.go(-1) }])
        }
        if let message = app.message { text(message) }
        if !main.isEmpty { buttons(main) }
        buttons([button("Back") { [weak self] in self?.go(-1) }, button("Skip this step") { [weak self] in self?.go(1) }])
    }

    func go(_ by: Int) {
        app.message = nil
        var next = step.rawValue + by
        // Only worth a step if there is something to allow.
        if Step(rawValue: next) == .sites, waiting.isEmpty { next += by }
        step = Step(rawValue: next) ?? step
        rebuild()
    }
    private func practise() { rest(); request(.start(seconds: 120)) { [weak self] words in guard let self else { return }; app.message = words; practised = words == nil; rebuild() } }
}

/// The help text, the same as "holdfast help limits" prints.
final class HelpPanel: Panel {
    init(app: Controller) { super.init(app: app, title: "Holdfast Help") }
    override func build() {
        for (index, section) in Help.sections.enumerated() {
            if index == 0 { sentence(section.title) } else { text(section.title, bold: true) }
            add(label(section.lines.joined(separator: "\n"), Self.font(13), width: Self.width), after: index == 0 ? nil : 6)
        }
        buttons([button("Done", key: "\r") { [weak self] in self?.leave() }])
    }
}
