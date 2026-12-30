import AppKit

/// A round button in the approved look. Reachable with Tab whatever the keyboard setting in macOS.
/// The one that Return presses is filled, so what the user sees and what the keyboard does cannot differ.
final class KeyButton: NSButton {
    var act: (() -> Void)?
    /// Red words. Never filled, also when Return presses it.
    var isAlarm = false
    /// Inside a row of a card.
    var isSmall = false
    @objc func pressed() { act?() }

    var isMain: Bool { keyEquivalent == "\r" && isEnabled && !isAlarm }
    var colour: NSColor { !isEnabled ? .tertiaryLabelColor : isMain ? .alternateSelectedControlTextColor : isAlarm ? Look.alarm : .labelColor }
    private var words: NSAttributedString { Look.words(title, font ?? Look.font(14, .medium), colour, shorten: true) }
    private var side: CGFloat { (isSmall ? 10 : 14) * Panel.fontScale }

    override var isEnabled: Bool { didSet { needsDisplay = true } }
    override var keyEquivalent: String { didSet { needsDisplay = true } }
    override var title: String { didSet { invalidateIntrinsicContentSize(); needsDisplay = true } }
    override var canBecomeKeyView: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }
    override var intrinsicContentSize: NSSize { NSSize(width: min(Look.size(words).width + 2 * side, Panel.width), height: (isSmall ? 28 : 32) * Panel.fontScale) }
    override func draw(_ dirtyRect: NSRect) {
        let words = words, height = Look.size(words).height
        Look.fill([isMain ? .controlAccentColor : Look.button] + (isHighlighted ? [Look.button] : []), bounds, corner: bounds.height / 2)
        let room = bounds.width - 2 * side, width = min(Look.size(words).width, room)
        words.draw(with: NSRect(x: ((bounds.width - width) / 2).rounded(), y: ((bounds.height - height) / 2).rounded(), width: width, height: height), options: [.usesLineFragmentOrigin, .usesFontLeading])
    }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill() }
}

/// The small arrow at the top left of a page. Not a `KeyButton`: Return never presses it, and the keyboard never starts on it.
final class BackButton: NSButton {
    var act: (() -> Void)?
    @objc func pressed() { act?() }
    convenience init() {
        let look = NSImage.SymbolConfiguration(pointSize: 14 * Panel.fontScale, weight: .semibold)
        self.init(image: NSImage(systemSymbolName: "chevron.left", accessibilityDescription: nil)?.withSymbolConfiguration(look) ?? NSImage(), target: nil, action: #selector(pressed))
        target = self; title = ""; imagePosition = .imageOnly; isBordered = false; contentTintColor = Look.grey
    }
    override var canBecomeKeyView: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }
}

extension NSControl {
    /// What VoiceOver says for this control. If the control has a cell, VoiceOver meets that, and a name set on the control alone does not
    /// reach it. Switches and tables have none.
    var spokenName: String { get { (cell == nil ? accessibilityLabel() : cell?.accessibilityLabel()) ?? "" } set { setAccessibilityLabel(newValue); cell?.setAccessibilityLabel(newValue) } }
}

/// A column that starts at the top, also inside a scroll view.
class Column: NSStackView {
    override var isFlipped: Bool { true }
    convenience init(spacing: CGFloat) {
        self.init(); orientation = .vertical; alignment = .leading; self.spacing = spacing
        setHuggingPriority(.required, for: .vertical)
    }
}

/// The background of a page. A thin line shows where the middle goes on under the buttons.
final class Ground: Column {
    weak var middle: NSScrollView?
    override func draw(_ dirtyRect: NSRect) {
        Look.fill(Look.ground(Look.isDark(self)), bounds, corner: 22 * Panel.fontScale)
        guard let middle, let inside = middle.documentView, inside.frame.height > middle.frame.height + 1 else { return }
        NSColor.separatorColor.setFill(); NSRect(x: 0, y: middle.frame.maxY, width: bounds.width, height: 1).fill(using: .sourceOver)
    }
}

/// Rows with a thin line between them.
final class Card: Column {
    override func draw(_ dirtyRect: NSRect) {
        Look.fill(Look.card(Look.isDark(self)), bounds, corner: 14 * Panel.fontScale)
        NSColor.separatorColor.setFill()
        for row in arrangedSubviews.dropFirst() where !row.isHidden { NSRect(x: 14, y: row.frame.minY, width: bounds.width - 28, height: 1).fill(using: .sourceOver) }
    }
}

/// A row that VoiceOver reads as one line.
final class Row: NSStackView {
    var spoken = ""
    override func isAccessibilityElement() -> Bool { !spoken.isEmpty }
    override func accessibilityRole() -> NSAccessibility.Role? { spoken.isEmpty ? super.accessibilityRole() : .staticText }
    override func accessibilityValue() -> Any? { spoken.isEmpty ? super.accessibilityValue() : spoken }
    override func accessibilityChildren() -> [Any]? { spoken.isEmpty ? super.accessibilityChildren() : nil }
}

/// The frame around a field or a list. Its edge has the accent colour while the keyboard is in there.
final class Box: NSView {
    let content: NSView
    private let corner: CGFloat
    init(_ content: NSView, width: CGFloat, x: CGFloat = 0, y: CGFloat = 0, corner: CGFloat = 14) {
        self.content = content; self.corner = corner
        super.init(frame: .zero)
        content.translatesAutoresizingMaskIntoConstraints = false; addSubview(content); (content as? NSTextField)?.focusRingType = .none
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant: width), content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: x), content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -x),
                                     content.topAnchor.constraint(equalTo: topAnchor, constant: y), content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -y)])
    }
    required init?(coder: NSCoder) { nil }

    /// A button inside shows its own ring.
    var isLit: Bool { (window?.firstResponder as? NSView).map { $0.isDescendant(of: self) && !($0 is NSButton) } ?? false }
    override func draw(_ dirtyRect: NSRect) {
        Look.fill(Look.card(Look.isDark(self)), bounds, corner: corner * Panel.fontScale)
        guard isLit || content is NSTextField else { return }
        let line: CGFloat = isLit ? 2 : 1, edge = NSBezierPath(roundedRect: bounds.insetBy(dx: line / 2, dy: line / 2), xRadius: corner * Panel.fontScale - line / 2, yRadius: corner * Panel.fontScale - line / 2)
        edge.lineWidth = line; (isLit ? NSColor.controlAccentColor : .separatorColor).setStroke(); edge.stroke()
    }
    override func mouseDown(with event: NSEvent) { if content is NSTextField { window?.makeFirstResponder(content) } }
}

/// How well a browser is covered. The shapes differ, so the colour is never needed.
enum Mark: String {
    case full = "checkmark.circle.fill", attention = "exclamationmark.triangle.fill", basic = "circle.lefthalf.filled", none = "circle"
    @MainActor var view: NSImageView {
        let colours: [NSColor] = switch self {
        case .full: [.alternateSelectedControlTextColor, .controlAccentColor]
        case .attention: [.windowBackgroundColor, Look.alarm]
        case .basic: [.controlAccentColor]
        case .none: [Look.grey]
        }
        let look = NSImage.SymbolConfiguration(pointSize: 17 * Panel.fontScale, weight: .medium).applying(.init(paletteColors: colours))
        let view = NSImageView(image: NSImage(systemSymbolName: rawValue, accessibilityDescription: nil)?.withSymbolConfiguration(look) ?? NSImage())
        view.identifier = .init(rawValue); view.setAccessibilityElement(false); return view
    }
}
