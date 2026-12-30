import AppKit
import HoldfastCore

/// A text editor that takes one typed character at a time. Paste, drag, Services, dictation, text replacement and other
/// programs cannot put the sentence in. This is a pause for thought, not a lock.
final class TypedOnlyEditor: NSTextView {
    var refused: (() -> Void)?
    private var isTyping = false, kept = ""

    /// What was typed, key by key. macOS offers other programs several ways to change a text, and not all of them can be refused one by
    /// one. So text that is here without a key press is thrown out. Taking letters away is always fine.
    var typed: String {
        guard !isTyping, string != kept else { return string }
        var rest = kept[...]
        let isOnlyLess = string.allSatisfy { letter in rest.firstIndex(of: letter).map { rest = rest[rest.index(after: $0)...]; return true } ?? false }
        if isOnlyLess { kept = string } else { string = kept; refused?() }
        return kept
    }
    override func keyDown(with event: NSEvent) { _ = typed; isTyping = true; super.keyDown(with: event); isTyping = false; kept = string }
    override func insertText(_ text: Any, replacementRange: NSRange) {
        let typed = (text as? String) ?? (text as? NSAttributedString)?.string ?? ""
        guard isTyping, typed.count == 1 else { refused?(); return }
        super.insertText(text, replacementRange: replacementRange)
    }
    override func paste(_ sender: Any?) { refused?() }
    override func pasteAsPlainText(_ sender: Any?) { refused?() }
    override func pasteAsRichText(_ sender: Any?) { refused?() }
    override func readSelection(from pasteboard: NSPasteboard) -> Bool { refused?(); return false }
    override func readSelection(from pasteboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool { refused?(); return false }
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [] }
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { [] }
    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?, returnType: NSPasteboard.PasteboardType?) -> Any? { nil }
    override func setAccessibilityValue(_ value: Any?) { refused?() }
    override func setAccessibilitySelectedText(_ text: String?) { refused?() }
    /// Control-Y puts back what Control-K cut, also in another field.
    override func yank(_ sender: Any?) { refused?() }

    // AppKit turns some of these on again each time editing starts, so they cannot be turned on at all.
    override var isAutomaticTextReplacementEnabled: Bool { get { false } set {} }
    override var isAutomaticSpellingCorrectionEnabled: Bool { get { false } set {} }
    override var isAutomaticQuoteSubstitutionEnabled: Bool { get { false } set {} }
    override var isAutomaticDashSubstitutionEnabled: Bool { get { false } set {} }
    override var isAutomaticTextCompletionEnabled: Bool { get { false } set {} }
    override var isContinuousSpellCheckingEnabled: Bool { get { false } set {} }
    override var allowsUndo: Bool { get { false } set {} }

    func prepare() { isFieldEditor = true; inlinePredictionType = .no; writingToolsBehavior = .none }
}

/// The sentence, split by what has been typed so far. What is typed and still right, then what is wrong, then what should come next.
/// The first and the last part together always spell the sentence.
struct Typing: Equatable {
    var right: String, wrong = "", next = ""
    init(_ typed: String, of sentence: String) {
        func isBlank(_ character: Character) -> Bool { character.unicodeScalars.allSatisfy(CharacterSet.whitespaces.contains) }
        // The service leaves out spaces before and after.
        let start = typed.prefix(while: isBlank).count, same = zip(typed.dropFirst(start), sentence).prefix { $0 == $1 }.count, rest = typed.dropFirst(start + same)
        right = String(typed.prefix(start + same)); next = String(sentence.dropFirst(same))
        if next.isEmpty, rest.allSatisfy(isBlank) { right += rest } else { wrong = String(rest) }
    }
}

/// What VoiceOver and other programs meet is the cell. Without this they could fill in the sentence while another control has the keyboard.
private final class SentenceCell: NSTextFieldCell {
    override func setAccessibilityValue(_ value: Any?) { (controlView as? SentenceField)?.refused?() }
}

/// Shows the whole sentence in grey and darkens it as it is typed. The grey is drawn by the field, behind the editor. It is never in the
/// editor or in the field's value, so it cannot be selected, copied or read as typed.
final class SentenceField: NSTextField {
    override class var cellClass: AnyClass? { get { SentenceCell.self } set {} }
    var refused: (() -> Void)?
    override func setAccessibilityValue(_ value: Any?) { refused?() }

    /// Only what came through the editor counts, whatever the field's own value says.
    var typed: String { (currentEditor() as? TypedOnlyEditor)?.typed ?? kept }
    private var kept = ""
    var parts: Typing { Typing(typed, of: exitSentence) }

    private let page = NSLayoutManager(), room = NSTextContainer(size: .zero), whole = NSTextStorage()
    private var face: NSFont { Panel.font(28, .semibold) }

    func prepare(width: CGFloat) {
        room.lineFragmentPadding = 2; room.size = NSSize(width: width, height: .greatestFiniteMagnitude); page.addTextContainer(room); whole.addLayoutManager(page)
        font = face; usesSingleLineMode = false; cell?.wraps = true; cell?.isScrollable = false; lineBreakMode = .byWordWrapping; update()
    }

    /// Lays out the whole sentence, and makes the typed letters break where it does.
    private func update() {
        kept = typed
        let parts = parts, all = NSMutableAttributedString()
        all.append(Look.words(parts.right, face, .labelColor))
        let red = NSMutableAttributedString(attributedString: Look.words(parts.wrong, face, Look.alarm)); red.addAttribute(.underlineStyle, value: NSUnderlineStyle.thick.rawValue, range: NSRange(location: 0, length: red.length)); all.append(red)
        let count = all.length
        // Without a place to break here, a wrong letter would pull the right ones down to the next line.
        if red.length > 0 { all.append(Look.words("\u{200B}", face, .labelColor)) }
        all.append(Look.words(parts.next, face, .secondaryLabelColor))
        whole.setAttributedString(all)
        if let editor = currentEditor() as? NSTextView, let storage = editor.textStorage, storage.length == count {
            all.enumerateAttributes(in: NSRange(location: 0, length: count)) { looks, range, _ in storage.setAttributes(looks, range: range) }
            editor.typingAttributes = Look.words(" ", face, .labelColor).attributes(at: 0, effectiveRange: nil)
            // The rest of each line but the last is closed, so a new word starts where its grey letters are.
            var ends: [NSBezierPath] = []
            page.enumerateLineFragments(forGlyphRange: page.glyphRange(for: room)) { line, used, _, _, _ in ends.append(NSBezierPath(rect: NSRect(x: used.maxX + 1, y: line.minY + 1, width: 10_000, height: line.height - 2))) }
            editor.textContainer?.exclusionPaths = Array(ends.dropLast())
        }
        invalidateIntrinsicContentSize(); needsDisplay = true
    }

    /// As wide as its frame, so that the editor and the grey letters have the same lines.
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsetsZero }
    override var intrinsicContentSize: NSSize { page.ensureLayout(for: room); return NSSize(width: NSView.noIntrinsicMetric, height: page.usedRect(for: room).height.rounded(.up)) }
    override func draw(_ dirtyRect: NSRect) {
        let glyphs = page.glyphRange(for: room), dark = (parts.right + parts.wrong).utf16.count
        // While typing, the editor draws the typed letters itself.
        page.drawGlyphs(forGlyphRange: currentEditor() == nil ? glyphs : NSRange(location: dark, length: glyphs.length - dark), at: .zero)
    }

    override func becomeFirstResponder() -> Bool { stringValue = kept; defer { update() }; return super.becomeFirstResponder() }
    override func textDidChange(_ notification: Notification) { update(); super.textDidChange(notification) }
    override func textDidEndEditing(_ notification: Notification) { super.textDidEndEditing(notification); update() }
}
