import AppKit
import HoldfastClient
import HoldfastCore

final class ExitPanel: Panel, NSTextFieldDelegate {
    private(set) var step: AppState.ExitStep?
    private(set) var sentence = SentenceField(), note = NSTextField(), endButton = KeyButton()
    let editor = TypedOnlyEditor()
    private var line = NSTextField()

    init(app: Controller) {
        super.init(app: app, title: "Emergency exit")
        editor.prepare(); editor.refused = { [weak self] in self?.pasteRefused() }
        window.editor = editor
    }

    override func build() {
        let now = app.state.exitStep, later = "Sites stay blocked until then."
        step = now
        func cancelExit() -> KeyButton { button("Cancel the exit") { [weak self, app] in app.ask(.cancelExit) { answer in self?.leave(); if let words = problem(answer, zone: app.world.zone) { app.say(words) } } } }
        switch now {
        case .start:
            sentence("You can end this block in 10 minutes."); text(later)
            note = text("", small: true); note.isHidden = true
            buttons([button("Keep blocking") { [weak self] in self?.leave() }, button("Start the wait", isAlarm: true) { [weak self] in self?.startWait() }])
        case .tooLate(let time):
            sentence("This block ends by itself at \(time), before a 10-minute wait would be over.")
            buttons([button("Keep blocking", key: "\r") { [weak self] in self?.leave() }])
        case .waiting(let minutes):
            line = sentence(Self.waiting(minutes)); text(later + " The wait goes on when this closes.")
            buttons([cancelExit(), button("Close") { [weak self] in self?.leave() }])
        case .ready:
            text("Type this sentence.", small: true)
            sentence = SentenceField(string: ""); prepare(sentence, "Type the sentence: \(exitSentence)", ""); sentence.prepare(width: Self.width - 40)
            sentence.refused = { [weak self] in self?.pasteRefused() }; sentence.delegate = self
            add(Box(sentence, width: Self.width, x: 20, y: 16), after: 10)
            note = text("", small: true); note.isHidden = true
            text("There is no hurry. This stays ready until the block ends.", small: true)
            // Return does nothing until the sentence matches.
            endButton = button("End the block", isAlarm: true) { [weak self] in self?.confirm() }
            buttons([cancelExit(), endButton])
        case .done:
            sentence("The block has ended.")
            buttons([button("Done", key: "\r") { [weak self] in self?.leave() }])
        }
    }
    private static func waiting(_ minutes: Int) -> String { "You can end this block in \(minutes) min." }

    override func refresh() {
        let now = app.state.exitStep
        if case .waiting(let minutes) = now, case .waiting = step { step = now; say(line, Self.waiting(minutes)); return }
        if now != step { rebuild() }
    }

    private func startWait() {
        request(.requestExit) { [weak self] words in if let self, let words { tell(note, words) } }
    }

    private var typed: String { sentence.typed.trimmingCharacters(in: .whitespaces) }
    func controlTextDidChange(_ notification: Notification) { endButton.keyEquivalent = typed == exitSentence ? "\r" : ""; tell(note, ""); fit() }
    /// Return in the field. Without this, macOS selects everything typed, and the next letter replaces it.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard command == #selector(NSResponder.insertNewline) else { return false }
        if typed == exitSentence { confirm() }
        return true
    }

    func confirm() {
        request(.confirmExit(typed)) { [weak self] words in if let self, let words { tell(note, words) } }
    }
    private func pasteRefused() { tell(note, "Please type the sentence. Pasting is turned off here.") }
}
