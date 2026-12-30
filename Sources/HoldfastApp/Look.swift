import AppKit

/// The look that the user chose: docs/plan/look.md. Only macOS's own font and colours.
@MainActor enum Look {
    static func font(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont { Panel.font(size, weight) }

    static func isDark(_ view: NSView) -> Bool { view.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    /// The panel is a little darker than a card in light mode, and a card a little lighter than the panel in dark mode. macOS has no
    /// pair of colours that does both, so its thin grey goes over one or the other. Always drawn, never kept in a layer: a layer
    /// would not follow a change of mode.
    static func ground(_ isDark: Bool) -> [NSColor] { [.windowBackgroundColor] + (isDark ? [] : [.tertiarySystemFill]) }
    static func card(_ isDark: Bool) -> [NSColor] { [.windowBackgroundColor] + (isDark ? [.tertiarySystemFill] : []) }
    static let button = NSColor.secondarySystemFill
    static var highlight: NSColor { .controlAccentColor.withAlphaComponent(0.15) }
    /// macOS's plain red is too pale to read on white. This is the same red, darker in light mode and lighter in dark mode.
    static let alarm = NSColor.systemRed.withSystemEffect(.deepPressed)
    /// Small grey words. macOS's own grey is only 3.9 to 1 in light mode, which is enough for large words alone.
    static let grey = NSColor.secondaryLabelColor.withSystemEffect(.pressed)

    static func fill(_ colours: [NSColor], _ rect: NSRect, corner: CGFloat) {
        let shape = NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner)
        for colour in colours { colour.setFill(); shape.fill() }
    }

    /// Large words sit closer together and on closer lines. `whole` keeps the last word of a sentence from standing alone on its line.
    static func words(_ text: String, _ font: NSFont, _ colour: NSColor, shorten: Bool = false, whole: Bool = false) -> NSAttributedString {
        let style = NSMutableParagraphStyle(); style.lineBreakMode = shorten ? .byTruncatingMiddle : .byWordWrapping
        var looks: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: colour]
        if whole { style.lineBreakStrategy = .pushOut }
        if font.pointSize >= 24 {
            looks[.kern] = font.pointSize * -0.018; style.minimumLineHeight = font.pointSize * 1.15; style.maximumLineHeight = style.minimumLineHeight
        }
        looks[.paragraphStyle] = style
        return NSAttributedString(string: text, attributes: looks)
    }
    static func size(_ words: NSAttributedString, width: CGFloat = .greatestFiniteMagnitude) -> NSSize {
        let size = words.boundingRect(with: NSSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading]).size
        return NSSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
    }
}
