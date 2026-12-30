import AppKit

/// The panel's window. Its keys go to the panel first.
final class MenuWindow: HandWindow {
    var key: ((NSEvent) -> Bool)?
    override func keyDown(with event: NSEvent) { if key?(event) != true { super.keyDown(with: event) } }
}

/// The background, with a card behind each run of rows.
final class MenuGround: NSView {
    var cards: [NSRect] = [], lines: [NSRect] = []
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let isDark = Look.isDark(self)
        Look.fill(Look.ground(isDark), bounds, corner: 22 * Panel.fontScale)
        for card in cards { Look.fill(Look.card(isDark), card, corner: 14 * Panel.fontScale) }
        NSColor.separatorColor.setFill(); lines.forEach { $0.fill(using: .sourceOver) }
    }
}

/// One item of the panel. With an action it is a control, without one only words.
final class MenuPiece: NSControl {
    fileprivate(set) var item: Item { didSet { if item != oldValue { needsDisplay = true } } }
    /// Controls with the same number stand next to each other.
    fileprivate(set) var line = 0
    private weak var owner: MenuPanel?
    private var pressedAt: Int?

    init(_ item: Item, owner: MenuPanel) {
        self.item = item; self.owner = owner
        super.init(frame: .zero)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { nil }

    var canChoose: Bool { item.action != nil && item.isEnabled }
    var isLit: Bool { window?.firstResponder === self }

    // MARK: Drawing

    private var scale: CGFloat { Panel.fontScale }
    /// Space between the edge of the control and its words.
    fileprivate var side: CGFloat { switch item.kind { case .time, .row, .note, .label: 14 * scale; case .pill: 10 * scale; case .foot: 6 * scale; case .sentence: 0 } }
    var face: NSFont {
        switch item.kind {
        case .sentence: Look.font(item.lines.count > 1 ? 34 : 28, .semibold)
        case .time: Look.font(17, .medium)
        case .row, .note, .label: Look.font(15)
        case .pill, .foot: Look.font(13, .medium)
        }
    }
    var colour: NSColor {
        if !item.isEnabled { return .tertiaryLabelColor }
        return switch item.kind {
        case .foot, .note: Look.grey
        case .time where item.action == .otherLength: Look.grey
        case .row where item.action == .exit: Look.alarm
        default: .labelColor
        }
    }
    var words: NSAttributedString {
        guard item.kind == .sentence else { return Look.words(item.title, face, colour, shorten: true) }
        let all = NSMutableAttributedString()
        for (index, line) in item.lines.enumerated() { all.append(Look.words((index == 0 ? "" : "\n") + line, face, index == 2 ? .secondaryLabelColor : .labelColor)) }
        return all
    }
    var detail: NSAttributedString { Look.words(item.detail, Look.font(14), Look.grey) }
    /// Room for the words, once the detail has its own.
    var room: CGFloat { bounds.width - 2 * side - (item.detail.isEmpty ? 0 : Look.size(detail).width + 12 * scale) }

    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        if item.kind == .pill { Look.fill([Look.button], bounds, corner: bounds.height / 2) }
        if isLit {
            let shape = item.kind == .row ? bounds.insetBy(dx: 5 * scale, dy: 5 * scale) : bounds
            Look.fill([Look.highlight], shape, corner: item.kind == .pill ? bounds.height / 2 : 9 * scale)
        }
        if item.kind == .sentence { return words.draw(with: bounds, options: [.usesLineFragmentOrigin, .usesFontLeading]) }
        let size = Look.size(words)
        words.draw(with: NSRect(x: side, y: ((bounds.height - size.height) / 2).rounded(), width: room, height: size.height), options: [.usesLineFragmentOrigin, .usesFontLeading])
        guard !item.detail.isEmpty else { return }
        let small = Look.size(detail)
        detail.draw(at: NSPoint(x: bounds.width - side - small.width, y: ((bounds.height - small.height) / 2).rounded()))
    }

    // MARK: Mouse and keyboard

    override var acceptsFirstResponder: Bool { canChoose }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return canChoose }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { if canChoose { window?.makeFirstResponder(self) } }
    override func mouseExited(with event: NSEvent) { if isLit { window?.makeFirstResponder(nil) } }
    override func mouseDown(with event: NSEvent) { pressedAt = canChoose ? owner?.shape : nil }
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        defer { pressedAt = nil }
        // Not if the rows moved between pressing and letting go.
        if pressedAt != nil, pressedAt == owner?.shape, bounds.contains(convert(event.locationInWindow, from: nil)) { choose() }
    }
    @discardableResult func choose() -> Bool { owner?.choose(self) ?? false }

    // MARK: VoiceOver

    var spoken: String { item.spoken.isEmpty ? item.title : item.spoken }
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { item.action == nil ? .staticText : .button }
    override func accessibilityLabel() -> String? { item.action == nil ? nil : spoken }
    override func accessibilityValue() -> Any? { item.action == nil ? spoken : nil }
    override func isAccessibilityEnabled() -> Bool { item.isEnabled }
    override func accessibilityPerformPress() -> Bool { choose() }
}

/// The panel under the icon. `AppState.menu` says what is in it, and `fill` brings it up to date in place.
@MainActor final class MenuPanel: NSObject, NSWindowDelegate {
    static var width: CGFloat { 340 * Panel.fontScale }
    let window = MenuWindow("Holdfast", width: 340, level: .popUpMenu)
    let ground = MenuGround()
    private(set) var pieces: [MenuPiece] = []
    /// Goes up whenever a control appears or goes away.
    private(set) var shape = 0
    private var quietUntil = -Double.infinity
    private unowned let app: Controller
    /// What happens with a choice. Tests replace it.
    var act: (Action) -> Void

    init(app: Controller) {
        self.app = app
        act = { [unowned app] action in app.perform(action) }
        super.init()
        window.delegate = self
        window.contentView = ground
        window.key = { [unowned self] in key($0) }
    }

    // MARK: Contents

    func fill(_ items: [Item]) {
        guard items != pieces.map(\.item) else { return }
        func identity(_ items: [Item]) -> [String] { items.map { "\($0.kind) \($0.action.map { "\($0)" } ?? "")" } }
        let lit = lit, isNew = pieces.isEmpty
        if identity(items) == identity(pieces.map(\.item)) { for (piece, item) in zip(pieces, items) { piece.item = item } } else {
            // A control is known by its action. It is taken away and not hidden: macOS moves the highlight on from a hidden one.
            let old = Dictionary(pieces.compactMap { piece in piece.item.action.map { ($0, piece) } }) { first, _ in first }
            pieces.forEach { $0.removeFromSuperview() }
            pieces = items.map { item in
                guard let piece = item.action.flatMap({ old[$0] }) else { return MenuPiece(item, owner: self) }
                piece.item = item; return piece
            }
            pieces.forEach(ground.addSubview)
            shape += 1
            // The control under the pointer may be another one now. "15 min" cannot be undone.
            if !isNew { rest() }
        }
        place()
        light(lit.flatMap { lit in pieces.first { $0 === lit && $0.canChoose } })
    }

    /// Puts everything in its place, from the top down, and gives the window its height.
    private func place() {
        let scale = Panel.fontScale, width = Self.width
        var y: CGFloat = 0, line = 0, cards: [NSRect] = [], rules: [NSRect] = [], last: Item.Kind?
        let inCard: (Item.Kind?) -> Bool = { [.note, .row, .label, .pill].contains($0) }
        for (index, piece) in pieces.enumerated() {
            let kind = piece.item.kind
            if inCard(last), !inCard(kind) { y += 8 * scale }
            if kind != .pill, !(kind == .foot && last == .foot) { line += 1 }
            piece.line = line
            switch kind {
            case .sentence:
                y += (last == nil ? 20 : 8) * scale
                let height = Look.size(piece.words, width: width - 48 * scale).height
                piece.frame = NSRect(x: 24 * scale, y: y, width: width - 48 * scale, height: height); y += height + (piece.item.lines.count > 1 ? 18 : 10) * scale
            case .time:
                piece.frame = NSRect(x: 10 * scale, y: y, width: width - 20 * scale, height: 38 * scale); y += 40 * scale
            case .note, .row, .label:
                let height = 46 * scale
                if inCard(last) { cards[cards.count - 1].size.height += height; rules.append(NSRect(x: 28 * scale, y: y, width: width - 56 * scale, height: 1)) } else {
                    if last == nil { y = 14 * scale }
                    cards.append(NSRect(x: 14 * scale, y: y, width: width - 28 * scale, height: height))
                }
                piece.frame = NSRect(x: 14 * scale, y: y, width: width - 28 * scale, height: height); y += height
            case .pill:
                // From the right end of the line, so the last one ends where the other rows do.
                let after = pieces[(index + 1)...].prefix { $0.item.kind == .pill }.map { self.width($0) + 8 * scale }.reduce(0, +)
                let own = self.width(piece), height = 28 * scale
                piece.frame = NSRect(x: width - 28 * scale - after - own, y: y - (46 * scale + height) / 2, width: own, height: height)
                if last == .label { pieces[index - 1].frame.size.width = piece.frame.minX - 14 * scale }
            case .foot:
                if last != .foot { y += 6 * scale }
                let all = pieces.filter { $0.item.kind == .foot }, own = all.map { self.width($0) }, position = all.firstIndex { $0 === piece } ?? 0
                let gap = (width - 28 * scale - own.reduce(0, +)) / CGFloat(max(1, all.count - 1))
                piece.frame = NSRect(x: 14 * scale + own.prefix(position).reduce(0, +) + gap * CGFloat(position), y: y, width: own[position], height: 28 * scale)
            }
            last = kind
        }
        y += 38 * scale
        ground.cards = cards; ground.lines = rules; ground.needsDisplay = true
        for piece in pieces {
            let isShort = piece.item.kind != .sentence && Look.size(piece.words).width > piece.room
            let tip = !piece.item.tip.isEmpty ? piece.item.tip : isShort ? piece.item.title : nil
            if piece.toolTip != tip { piece.toolTip = tip }
        }
        // The top edge stays where it is.
        let old = window.frame, size = NSSize(width: width, height: y.rounded(.up))
        if old.size != size { window.setFrame(NSRect(x: old.minX, y: old.maxY - size.height, width: size.width, height: size.height), display: window.isVisible); window.invalidateShadow() }
    }
    private func width(_ piece: MenuPiece) -> CGFloat { Look.size(piece.words).width + 2 * piece.side }

    // MARK: The highlight

    /// The highlighted control has the keyboard, so there is never more than one.
    var lit: MenuPiece? { window.firstResponder as? MenuPiece }
    func light(_ piece: MenuPiece?) { if lit !== piece { window.makeFirstResponder(piece) } }

    func choose(_ piece: MenuPiece) -> Bool {
        guard piece.canChoose, piece.superview != nil, let action = piece.item.action, app.world.steady() >= quietUntil else { return false }
        act(action); return true
    }

    /// True if the key meant something here.
    private func key(_ event: NSEvent) -> Bool {
        let all = pieces.filter(\.canChoose), lit = lit, now = lit.flatMap { lit in all.firstIndex { $0 === lit } }
        /// The first control of the next line, up or down. At the end it stays.
        func jump(_ way: Int) -> MenuPiece? {
            guard let lit else { return way > 0 ? all.first : all.last }
            guard let line = (way > 0 ? all.first { $0.line > lit.line } : all.last { $0.line < lit.line })?.line else { return lit }
            return all.first { $0.line == line }
        }
        func beside(_ way: Int) -> MenuPiece? { now.flatMap { all.indices.contains($0 + way) && all[$0 + way].line == all[$0].line ? all[$0 + way] : nil } ?? lit }
        switch event.keyCode {
        case 53: app.closeMenu()
        case 36, 76, 49: if let lit, !event.isARepeat { _ = choose(lit) }
        case 125: light(jump(1))
        case 126: light(jump(-1))
        case 124: light(beside(1))
        case 123: light(beside(-1))
        case 48 where !all.isEmpty:
            let back = event.modifierFlags.contains(.shift)
            light(all[now.map { ($0 + (back ? all.count - 1 : 1)) % all.count } ?? (back ? all.count - 1 : 0)])
        default: return false
        }
        return true
    }

    // MARK: Leaving

    /// Late clicks do nothing for half a second.
    func rest() { quietUntil = app.world.steady() + 0.5 }
    func windowDidResignKey(_ notification: Notification) { app.lostKeyboard(window) }
    func left(mouse: NSPoint, buttons: Int, icon: NSRect) { if app.menu === self { app.left(mouse: mouse, buttons: buttons, icon: icon) } }
}
