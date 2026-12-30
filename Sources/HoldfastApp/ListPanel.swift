import AppKit
import HoldfastClient
import HoldfastCore

/// Draws the current row only while the list has the keyboard. The mouse shows it with the Remove button alone.
private final class SiteLine: NSTableRowView {
    override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }
    override var isEmphasized: Bool { didSet { needsDisplay = true } }
    override func drawBackground(in dirtyRect: NSRect) {}
    /// On the window's own background, because small grey words are too pale on the highlight over a dark card.
    override func drawSelection(in dirtyRect: NSRect) { if window?.firstResponder === superview { Look.fill(Look.ground(Look.isDark(self)) + [Look.highlight], bounds.insetBy(dx: 5, dy: 5), corner: 9 * Panel.fontScale) } }
    override func drawSeparator(in dirtyRect: NSRect) { if frame.minY > 0 { NSColor.separatorColor.setFill(); NSRect(x: 14, y: 0, width: bounds.width - 28, height: 1).fill(using: .sourceOver) } }
}

/// One site: its name, then its addresses. VoiceOver reads both, and has Remove among the row's actions.
final class SiteCell: NSTableCellView {
    let name: NSTextField, addresses: NSTextField
    init(_ site: Site, end: CGFloat, remove: (() -> Void)?) {
        name = NSTextField(labelWithString: site.displayName); addresses = NSTextField(labelWithString: site.pack == nil ? "" : site.roots.joined(separator: ", "))
        super.init(frame: .zero)
        let scale = Panel.fontScale
        name.font = Look.font(15, .semibold); addresses.font = Look.font(13); addresses.textColor = Look.grey
        let isPack = !addresses.stringValue.isEmpty
        for label in isPack ? [name, addresses] : [name] { label.lineBreakMode = .byTruncatingMiddle; label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal); label.translatesAutoresizingMaskIntoConstraints = false; addSubview(label) }
        name.setContentCompressionResistancePriority(.init(400), for: .horizontal)
        NSLayoutConstraint.activate([name.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14 * scale), name.centerYAnchor.constraint(equalTo: centerYAnchor), name.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -end)])
        let all = isPack ? "\(name.stringValue), \(addresses.stringValue)" : name.stringValue
        toolTip = all; setAccessibilityLabel(all)
        if let remove { setAccessibilityCustomActions([NSAccessibilityCustomAction(name: "Remove \(site.displayName)") { remove(); return true }]) }
        guard isPack else { return }
        // The addresses line up under each other unless a name is long.
        let near = addresses.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 102 * scale); near.priority = .defaultHigh
        NSLayoutConstraint.activate([near, addresses.leadingAnchor.constraint(greaterThanOrEqualTo: name.trailingAnchor, constant: 10 * scale), addresses.firstBaselineAnchor.constraint(equalTo: name.firstBaselineAnchor), addresses.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -end)])
    }
    required init?(coder: NSCoder) { nil }
}

/// What scrolls inside the card: the table, and one Remove button that follows the current row.
private final class SiteList: NSView {
    var pointed: ((NSPoint) -> Void)?
    override var isFlipped: Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        // Only when the mouse moves. A list that opens or scrolls under a resting mouse stays as it is.
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func mouseMoved(with event: NSEvent) { pointed?(convert(event.locationInWindow, from: nil)) }
}

/// The sites, and the field that adds one. Built once and then only changed, so typed text is never lost.
final class ListPanel: Panel, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    let table = NSTableView()
    private(set) var removeButton = KeyButton(), undoButton = KeyButton(), addButton = KeyButton(), field = NSTextField(), note = NSTextField()
    private var heading = NSTextField(), message = NSTextField(), trouble = NSTextField(), locked = NSTextField(), box: Box?, high: NSLayoutConstraint?
    private let list = SiteList()
    private var sites: [Site] = [], suggested: Site?, added: Site?

    init(app: Controller) { super.init(app: app, title: "Your list") }

    static var rowHeight: CGFloat { 46 * fontScale }

    override func build() {
        heading = sentence("")
        let scroll = NSScrollView(); scroll.documentView = list; scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.verticalScrollElasticity = .none
        table.addTableColumn(NSTableColumn(identifier: .init("site"))); table.headerView = nil; table.dataSource = self; table.delegate = self
        table.style = .plain; table.rowHeight = Self.rowHeight; table.intercellSpacing = .zero; table.backgroundColor = .clear; table.gridStyleMask = .solidHorizontalGridLineMask; table.focusRingType = .none
        table.spokenName = "Sites on your list"
        removeButton = button("Remove", isEnabled: false, isSmall: true) { [weak self] in self?.remove() }
        list.addSubview(table); list.addSubview(removeButton); list.pointed = { [weak self] in self?.point(at: $0) }
        let box = Box(scroll, width: Self.width); high = scroll.heightAnchor.constraint(equalToConstant: 0); high?.isActive = true
        self.box = add(box, after: 14)
        trouble = text("", small: true); message = text("", small: true)
        undoButton = button("Undo") { [weak self] in self?.undo() }; add(undoButton)
        locked = text("", small: true)
        field = field("Address or site", placeholder: "example.com"); field.delegate = self
        note = label("", Self.font(13), Look.grey, width: Self.width)
        let adding = Column(spacing: 8); adding.edgeInsets.top = 8; add(adding)
        for view in [label("Paste an address or type a site", Self.font(15, .semibold), width: Self.width), self.box(field), note] { adding.addArrangedSubview(view) }
        addButton = button("Add", key: "\r", isEnabled: false) { [weak self] in self?.add() }
        buttons([addButton])
        for label in [trouble, message, locked, note] { label.isHidden = true }
        undoButton.isHidden = true; box.isHidden = true
        refresh()
    }

    /// The user leaves to copy an address, or to allow a site in Brave.
    override var keeps: Double { field.stringValue.isEmpty && added == nil ? 0 : 600 }
    override func show() { tell(trouble, ""); if !field.stringValue.isEmpty { suggest() }; if let added { tell(message, addedWords(added)) }; super.show() }

    override func refresh() {
        let now = app.state.list, block = app.state.block
        say(heading, now.isEmpty ? "Your list is empty." : now.count == 1 ? "1 site is on your list." : "\(now.count) sites are on your list.")
        if sites != now || high?.constant == 0 {
            let current = current; sites = now
            table.reloadData()
            if let current, let row = sites.firstIndex(of: current) { table.selectRowIndexes([row], byExtendingSelection: false) } else { table.deselectAll(nil) }
            // Half a row more shows that there are more.
            high?.constant = Self.rowHeight * (sites.count > 6 ? 6.5 : CGFloat(sites.count)); box?.isHidden = sites.isEmpty
            if sites.isEmpty, window.focused === table || window.focused === removeButton { window.makeFirstResponder(field) }
            if !field.stringValue.isEmpty { suggest() }
        }
        if let added, !sites.contains(added) { self.added = nil; tell(message, "") }
        tell(locked, block.map { "You can remove sites when the block ends at \(app.state.time($0.end))." } ?? "")
        let undo = app.state.isEnding ? nil : app.state.undoSite.map { "Undo adding \($0.displayName)" }
        if let undo, undoButton.title != undo { undoButton.title = undo; undoButton.spokenName = undo }
        if undoButton.isHidden != (undo == nil) {
            // Never leaves the keyboard on a button that is gone.
            if undo == nil, window.focused === undoButton { window.makeFirstResponder(field) }
            undoButton.isHidden = undo == nil; rest()
        }
        place(); fit()
    }

    // MARK: The list

    /// The row that Remove belongs to.
    var current: Site? { sites.indices.contains(table.selectedRow) ? sites[table.selectedRow] : nil }

    /// Puts Remove in the current row.
    private func place() {
        let size = NSSize(width: Self.width, height: Self.rowHeight * CGFloat(sites.count)), button = removeButton.intrinsicContentSize
        list.frame.size = size; table.frame = NSRect(origin: .zero, size: size); table.tableColumns[0].width = size.width
        let can = app.state.block == nil && current != nil
        // First, because macOS hands the keyboard to the next control as soon as a button is turned off.
        if !can, window.focused === removeButton { window.makeFirstResponder(table) }
        removeButton.isEnabled = can
        removeButton.isHidden = current == nil
        guard let current else { return }
        removeButton.spokenName = "Remove \(current.displayName)"
        let row = table.rect(ofRow: table.selectedRow)
        removeButton.frame = NSRect(x: size.width - 14 * Self.fontScale - button.width, y: row.midY - button.height / 2, width: button.width, height: button.height)
    }
    private func point(at point: NSPoint) {
        let row = table.row(at: point)
        guard row >= 0, row != table.selectedRow else { return }
        // Otherwise Space would remove another site than the one the user chose with the keyboard.
        if window.focused === removeButton { window.makeFirstResponder(table) }
        table.selectRowIndexes([row], byExtendingSelection: false)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { sites.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { SiteLine() }
    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let site = sites[row]
        return SiteCell(site, end: removeButton.intrinsicContentSize.width + 26 * Self.fontScale, remove: app.state.block == nil ? { [weak self] in self?.remove(site) } : nil)
    }
    func tableViewSelectionDidChange(_ notification: Notification) { place() }

    func remove() { current.map(remove) }
    private func remove(_ site: Site) {
        guard app.state.block == nil else { return }
        rest()
        request(.remove(site.domain)) { [weak self] words in guard let self else { return }; tell(trouble, words ?? ""); rest() }
    }

    // MARK: Adding

    func controlTextDidChange(_ notification: Notification) { suggest() }

    /// Shows what would be added. Nothing is added before the button is pressed.
    func suggest() {
        suggested = nil
        do {
            let site = try Suggest.site(from: field.stringValue)
            suggested = site
            tell(note, app.state.list.contains(site) ? "\(site.displayName) is already on your list." : "This adds all of \(site.domain) to your list.")
        } catch { tell(note, field.stringValue.isEmpty ? "" : Wording.refusal(error, field.stringValue)) }
        let canAdd = suggested.map { !app.state.list.contains($0) } ?? false, title = canAdd ? "Add \(suggested!.domain)" : "Add"
        addButton.isEnabled = canAdd
        if addButton.title != title { addButton.title = title; addButton.toolTip = title; addButton.spokenName = title }
    }

    private func add() {
        guard let site = suggested else { return }
        rest()
        request(.add(site.domain)) { [weak self] words in
            guard let self else { return }
            if let words { return tell(note, words) }
            added = site; field.stringValue = ""; suggest(); tell(trouble, "")
            tell(message, addedWords(site))
            if let row = sites.firstIndex(of: site) { list.scrollToVisible(table.rect(ofRow: row)) }
            window.makeFirstResponder(field); rest()
        }
    }
    private func addedWords(_ site: Site) -> String {
        "Added \(site.displayName)." + (app.needsOK([site]) ? " One more step in Brave: click the Holdfast button and allow \(site.displayName). Until then, new visits are blocked, but open tabs do not switch." : "")
    }
    private func undo() {
        rest()
        request(.undoAdd) { [weak self] words in guard let self else { return }; tell(trouble, words ?? ""); rest() }
    }
}
