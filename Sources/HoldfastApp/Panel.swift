import AppKit
import HoldfastClient

/// The window of a page. Closes with Escape.
final class PlainWindow: HandWindow {
    var editor: NSText?
    /// The part that scrolls when the screen is too low.
    weak var middle: NSScrollView?
    /// Tab goes from top to bottom: the arrow, the middle, the buttons. macOS puts the buttons before the middle.
    override func recalculateKeyViewLoop() {
        guard let contentView else { return }
        let all = Panel.controls(in: contentView, evenOff: true)
        for (one, next) in zip(all, all.dropFirst() + all.prefix(1)) { one.nextKeyView = next }
    }
    override func cancelOperation(_ sender: Any?) { (delegate as? Panel)?.leave() }
    /// Command-X, C, V and A in a field. Elsewhere an app's Edit menu does this, and Holdfast has no menus.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) { return true }
        guard event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command, let text = firstResponder as? NSText else { return false }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "x": text.cut(nil)
        case "c": text.copy(nil)
        case "v": text.paste(nil)
        case "a": text.selectAll(nil)
        default: return false
        }
        return true
    }
    override func fieldEditor(_ create: Bool, for object: Any?) -> NSText? { object is SentenceField ? editor ?? super.fieldEditor(create, for: object) : super.fieldEditor(create, for: object) }

    /// The control with the keyboard. While typing, macOS gives the keyboard to an editor inside the field.
    var focused: NSView? { (firstResponder as? NSText)?.delegate as? NSView ?? firstResponder as? NSView }
    private var box: Box? { var view = focused; while let now = view, !(now is Box) { view = now.superview }; return view as? Box }

    /// Whatever has the keyboard is in sight, and its frame shows it.
    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        let old = box, done = super.makeFirstResponder(responder)
        for box in [old, box] { box?.needsDisplay = true }
        if let focused { reveal(focused) }
        return done
    }
    /// A table scrolls to its own row, so only its frame counts here.
    func reveal(_ view: NSView) {
        var next = view is NSTableView ? view.enclosingScrollView : view
        while let now = next { now.scrollToVisible(now.bounds.insetBy(dx: 0, dy: -20)); next = now.enclosingScrollView }
    }
    /// Keys that no control wanted move the middle, so that long text can be read without a mouse.
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { return cancelOperation(nil) }
        let page = (middle?.contentView.bounds.height ?? 0) - 40
        let ways: [UInt16: CGFloat] = [125: 40, 126: -40, 121: page, 116: -page, 119: .greatestFiniteMagnitude, 115: -.greatestFiniteMagnitude]
        guard let middle, let inside = middle.documentView, inside.frame.height > middle.contentView.bounds.height, let way = ways[event.keyCode] else { return super.keyDown(with: event) }
        let clip = middle.contentView
        clip.scroll(to: NSPoint(x: 0, y: max(0, min(clip.bounds.minY + way, inside.frame.height - clip.bounds.height)))); middle.reflectScrolledClipView(clip)
    }
}

/// A window made of a column of texts, cards and fields, with its buttons below. Only macOS's own colours, fonts and controls.
@MainActor class Panel: NSObject, NSWindowDelegate {
    let app: Controller
    let window: PlainWindow
    /// Everything in the window: the middle, which scrolls if it must, and the buttons, which are always in sight.
    let column = Ground(spacing: 0)
    private let middle = Column(spacing: 12), foot = Column(spacing: 10), scroll = NSScrollView()
    private var quietUntil = -Double.infinity
    /// Where the arrow leads.
    enum Way: String { case panel = "Back to Holdfast", status = "Back to Status", setup = "Back to setup" }
    var way = Way.panel { didSet { nameArrow() } }
    private func nameArrow() { arrow.toolTip = way.rawValue; arrow.spokenName = way.rawValue }
    private let arrow = BackButton()
    /// Until then it does not close by itself.
    var staysUntil = -Double.infinity
    /// For how many seconds a closed page comes back as it was.
    var keeps: Double { 0 }
    /// The width of the text. The window has 24 more on each side.
    static var width: CGFloat { 392 * fontScale }
    static let margin: CGFloat = 24
    /// Tests make every font larger to look for text that is cut off.
    static var fontScale: CGFloat = 1

    init(app: Controller, title: String) {
        self.app = app
        let wide = Self.width + 2 * Self.margin
        // Above other apps, and below macOS's notifications, questions and menus.
        window = PlainWindow(title, width: wide, level: .floating)
        super.init()
        window.delegate = self
        middle.edgeInsets = NSEdgeInsets(top: 12, left: Self.margin, bottom: 4, right: Self.margin)
        foot.edgeInsets = NSEdgeInsets(top: 15, left: Self.margin, bottom: 26, right: Self.margin)
        column.edgeInsets.top = 32
        column.addSubview(arrow); arrow.translatesAutoresizingMaskIntoConstraints = false; nameArrow()
        arrow.act = { [weak self] in if let self, app.world.steady() >= quietUntil { app.back() } }
        NSLayoutConstraint.activate([arrow.leadingAnchor.constraint(equalTo: column.leadingAnchor, constant: 15), arrow.topAnchor.constraint(equalTo: column.topAnchor, constant: 6), arrow.widthAnchor.constraint(equalToConstant: 28), arrow.heightAnchor.constraint(equalToConstant: 28)])
        scroll.documentView = middle; scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false; scroll.horizontalScrollElasticity = .none; scroll.verticalScrollElasticity = .none
        middle.translatesAutoresizingMaskIntoConstraints = false
        // As high as its text, unless the window has no room for that.
        let whole = scroll.heightAnchor.constraint(equalTo: middle.heightAnchor); whole.priority = .init(480)
        NSLayoutConstraint.activate([column.widthAnchor.constraint(equalToConstant: wide), scroll.widthAnchor.constraint(equalToConstant: wide), foot.widthAnchor.constraint(equalToConstant: wide), whole,
                                     middle.widthAnchor.constraint(equalToConstant: wide), middle.topAnchor.constraint(equalTo: scroll.contentView.topAnchor), middle.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor)])
        column.addArrangedSubview(scroll); column.addArrangedSubview(foot)
        column.middle = scroll; window.middle = scroll
        window.contentView = column
        build()
    }

    /// Fills the window. Called again whenever its shape changes.
    func build() {}
    /// Called when anything the app knows has changed.
    func refresh() {}

    /// Builds the window again and keeps the keyboard on the control with the same name.
    func rebuild() {
        let name = window.focused?.accessibilityLabel()
        for part in [middle, foot] { part.arrangedSubviews.forEach { $0.removeFromSuperview() } }
        build()
        fit(); focus(name)
    }

    /// The height of the text, or of the screen if that is less. The top edge stays, unless the bottom would leave the screen.
    func fit() {
        let screen = app.room(window), old = window.frame
        let size = NSSize(width: Self.width + 2 * Self.margin, height: min(column.fittingSize.height, screen.height))
        window.setFrame(Self.frame(old, size, screen), display: window.isVisible)
        column.needsDisplay = true; if old.size != window.frame.size { window.invalidateShadow() }
        window.recalculateKeyViewLoop()
    }
    static func frame(_ old: NSRect, _ size: NSSize, _ screen: NSRect) -> NSRect { NSRect(x: old.minX, y: max(screen.minY, old.maxY - size.height), width: size.width, height: size.height) }

    /// The control with this name, or the first field, or the first button. A field that has the keyboard keeps its cursor.
    func focus(_ name: String? = nil) {
        let all = Panel.controls(in: column)
        guard let first = all.first(where: { name != nil && $0.accessibilityLabel() == name }) ?? all.first(where: { $0 is NSTextField }) ?? all.first(where: { !($0 is BackButton) }) ?? all.first else { return }
        window.initialFirstResponder = first
        if window.focused !== first { window.makeFirstResponder(first) }
    }

    /// Brings the page up to date. `Controller.change` puts it on the screen.
    func show() { refresh(); fit(); focus() }
    func leave() { app.panelLeft(self) }
    func windowDidResignKey(_ notification: Notification) { app.lostKeyboard(window) }

    /// Asks the service. If the page has closed and something went wrong, a message says so.
    func request(_ request: Client.Request, _ then: @escaping @MainActor (String?) -> Void) {
        app.ask(request) { [weak self, app] answer in
            let words = problem(answer, zone: app.world.zone)
            if let self, words == nil || app.panels.contains(where: { $0 === self }) { then(words) } else if let words { app.say(words) }
        }
    }

    /// Buttons do nothing for half a second. After a change, another one may be under the pointer.
    func rest() { quietUntil = app.world.steady() + 0.5 }

    /// Everything the keyboard should reach, in order.
    static func controls(in view: NSView, evenOff: Bool = false) -> [NSView] {
        view.subviews.flatMap { sub -> [NSView] in
            if sub.isHidden, !evenOff { return [] }
            if sub is NSButton || sub is NSSwitch { return evenOff || (sub as? NSControl)?.isEnabled == true ? [sub] : [] }
            if let field = sub as? NSTextField { return field.isEditable ? [field] : [] }
            if sub is NSTableView { return [sub] }
            return controls(in: sub, evenOff: evenOff)
        }
    }

    // MARK: Pieces

    static func font(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont { .systemFont(ofSize: size * fontScale, weight: weight) }

    @discardableResult func add<T: NSView>(_ view: T, after gap: CGFloat? = nil) -> T {
        if let gap, let last = middle.arrangedSubviews.last { middle.setCustomSpacing(gap, after: last) }
        middle.addArrangedSubview(view); return view
    }

    /// The large sentence, with an end in grey if it has one. One text for VoiceOver.
    @discardableResult func sentence(_ words: String, grey: String = "") -> NSTextField {
        let label = label("", Self.font(28, .semibold), width: Self.width); say(label, words, grey: grey); return add(label)
    }
    /// Changes a large sentence in place, so VoiceOver keeps its place too.
    func say(_ label: NSTextField, _ words: String, grey: String = "") {
        let font = Self.font(28, .semibold), all = NSMutableAttributedString(attributedString: Look.words(words, font, .labelColor, whole: true))
        if !grey.isEmpty { all.append(Look.words(" " + grey, font, .secondaryLabelColor, whole: true)) }
        if label.attributedStringValue != all { label.attributedStringValue = all }
    }

    @discardableResult func text(_ words: String, small: Bool = false, bold: Bool = false) -> NSTextField { add(label(words, Self.font(small ? 13 : 15, bold ? .semibold : .regular), small ? Look.grey : .labelColor, width: Self.width)) }

    func label(_ words: String, _ font: NSFont, _ colour: NSColor = .labelColor, width: CGFloat) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: words)
        label.font = font; label.textColor = colour; label.isSelectable = false; label.preferredMaxLayoutWidth = width
        label.widthAnchor.constraint(lessThanOrEqualToConstant: width).isActive = true
        return label
    }

    /// A word next to a field.
    func word(_ text: String) -> NSTextField { let label = NSTextField(labelWithString: text); label.font = Self.font(15); return label }

    func button(_ title: String, key: String = "", isEnabled: Bool = true, isAlarm: Bool = false, isSmall: Bool = false, _ act: @escaping () -> Void) -> KeyButton {
        let button = KeyButton(title: title, target: nil, action: #selector(KeyButton.pressed))
        button.target = button; button.isBordered = false; button.keyEquivalent = key; button.isEnabled = isEnabled; button.isAlarm = isAlarm; button.isSmall = isSmall
        button.act = { [weak self] in if let self, app.world.steady() >= quietUntil { act() } }
        button.font = Self.font(isSmall ? 13 : 14, .medium); button.spokenName = title
        return button
    }

    /// Puts views next to each other.
    @discardableResult func row(_ views: [NSView]) -> NSStackView {
        let row = NSStackView(views: views); row.orientation = .horizontal; row.spacing = 8
        return add(row)
    }
    /// The buttons at the bottom, which never scroll away.
    func buttons(_ views: [NSView]) { let row = NSStackView(views: views); row.orientation = .horizontal; row.spacing = 10; foot.addArrangedSubview(row) }

    @discardableResult func card(_ rows: [NSView]) -> Card {
        let card = Card(spacing: 0); card.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        for row in rows { card.addArrangedSubview(row); row.widthAnchor.constraint(equalToConstant: Self.width).isActive = true }
        return add(card)
    }
    /// A row of a card: a mark, a name, what there is to say about it, and a control at the end.
    func line(_ name: String, _ detail: String = "", mark: Mark? = nil, spoken: String = "", end: NSView? = nil) -> Row {
        let side = 14 * Self.fontScale, room = Self.width - 2 * side - (mark == nil ? 0 : 32 * Self.fontScale) - (end.map { $0.fittingSize.width + 12 } ?? 0)
        let words = Column(spacing: 2), title = label(name, Self.font(15, mark == nil ? .regular : .semibold), width: room); words.addArrangedSubview(title)
        if !detail.isEmpty { words.addArrangedSubview(label(detail, Self.font(13), Look.grey, width: room)) }
        words.widthAnchor.constraint(equalToConstant: room).isActive = true
        let row = Row(); row.orientation = .horizontal; row.spacing = 12; row.alignment = mark == nil ? .centerY : .top; row.spoken = spoken
        row.edgeInsets = NSEdgeInsets(top: 12 * Self.fontScale, left: side, bottom: 12 * Self.fontScale, right: side)
        if let mark { row.addArrangedSubview(mark.view) }
        row.addArrangedSubview(words)
        // In the middle of the name, however many lines follow.
        if mark != nil { NSLayoutConstraint.activate([row.arrangedSubviews[0].widthAnchor.constraint(equalToConstant: 20 * Self.fontScale), row.arrangedSubviews[0].heightAnchor.constraint(equalTo: title.heightAnchor)]) }
        row.heightAnchor.constraint(greaterThanOrEqualTo: words.heightAnchor, constant: 24 * Self.fontScale).isActive = true
        if let end { row.addArrangedSubview(end) }
        return row
    }

    func field(_ spoken: String, placeholder: String = "") -> NSTextField { let field = NSTextField(string: ""); prepare(field, spoken, placeholder); return field }
    func prepare(_ field: NSTextField, _ spoken: String, _ placeholder: String) {
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [.font: Self.font(15), .foregroundColor: Look.grey]); field.spokenName = spoken; field.font = Self.font(15); field.lineBreakMode = .byTruncatingTail
        field.isAutomaticTextCompletionEnabled = false; field.isBordered = false; field.isBezeled = false; field.drawsBackground = false
    }
    /// A field in its frame.
    func box(_ field: NSTextField, width: CGFloat = Panel.width) -> Box { Box(field, width: width, x: 12, y: 10 * Self.fontScale, corner: 10) }

    /// Changes a label and says it aloud for VoiceOver.
    func tell(_ label: NSTextField, _ words: String) {
        guard label.stringValue != words else { return }
        label.stringValue = words; label.isHidden = words.isEmpty
        if !words.isEmpty { app.world.speak(window, words) }
        fit()
    }
}
