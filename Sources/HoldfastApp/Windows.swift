import AppKit
import HoldfastClient
import HoldfastCore

/// A message with one button.
final class MessagePanel: Panel {
    let words: String
    init(app: Controller, _ words: String) { self.words = words; super.init(app: app, title: "Holdfast") }
    override func build() {
        // The first sentence is large. The rest, often a command to copy, is easier to read small.
        let end = words.range(of: ". ")
        sentence(String(end.map { words[..<$0.lowerBound] + "." } ?? words[...])); if let end { text(String(words[end.upperBound...])) }
        buttons([button("Done", key: "\r") { [weak self] in self?.leave() }])
    }
}

final class LengthPanel: Panel, NSTextFieldDelegate {
    private(set) var hours = NSTextField(), minutes = NSTextField(), note = NSTextField(), startButton = KeyButton()

    init(app: Controller) { super.init(app: app, title: "Other length") }

    override func build() {
        let count = app.state.list.count
        sentence("Block \(count == 1 ? "1 site" : "\(count) sites") for how long?")
        hours = field("hours", placeholder: "0"); minutes = field("minutes", placeholder: "50")
        hours.delegate = self; minutes.delegate = self
        row([box(hours, width: 70 * Self.fontScale), word("hours"), box(minutes, width: 70 * Self.fontScale), word("minutes")])
        note = text("From 1 minute to \(Wording.longest).", small: true)
        startButton = button("Start", key: "\r", isEnabled: false) { [weak self] in self?.start() }
        buttons([startButton, button("Cancel") { [weak self] in self?.leave() }])
    }

    /// Nil unless both fields hold a sensible number. An empty field counts as 0.
    var seconds: Int? {
        func number(_ field: NSTextField) -> Int? {
            let text = field.stringValue.trimmingCharacters(in: .whitespaces)
            if text.isEmpty { return 0 }
            return text.utf8.count <= 4 && text.utf8.allSatisfy { (48...57).contains($0) } ? Int(text) : nil
        }
        guard let h = number(hours), let m = number(minutes) else { return nil }
        let total = h * 3600 + m * 60
        return blockLength.contains(total) ? total : nil
    }
    func controlTextDidChange(_ notification: Notification) { startButton.isEnabled = seconds != nil }

    private func start() {
        guard let seconds else { return }
        rest()
        request(.start(seconds: seconds)) { [weak self] words in
            guard let self else { return }
            if let words { tell(note, words) } else { leave() }
        }
    }
}
