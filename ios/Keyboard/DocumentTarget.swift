import KeyboardCore
import UIKit

/// The text field, as the typing engine sees it.
///
/// iOS reports the field's text a moment after a key is typed, so this keeps
/// its own copy of what is before the caret and checks it against the app's.
final class DocumentTarget: TextTarget {
    private unowned let keyboard: UIInputViewController
    private var proxy: UITextDocumentProxy { keyboard.textDocumentProxy }

    /// The text before the caret, counting keys the app hasn't reported back yet.
    private(set) var before = ""
    /// What `before` was a moment ago. The app may still be reporting one of these.
    private var recent: [(text: String, time: TimeInterval)] = []

    init(keyboard: UIInputViewController) {
        self.keyboard = keyboard
    }

    /// Takes the app's word for what is before the caret.
    func sync() {
        before = proxy.documentContextBeforeInput ?? ""
        recent = []
    }

    /// False when the text changed in a way this keyboard didn't type:
    /// the caret moved, a message was sent, something was pasted.
    var matchesApp: Bool {
        let actual = proxy.documentContextBeforeInput ?? ""
        let now = Date.timeIntervalSinceReferenceDate
        let typed = [before] + recent.filter { now - $0.time < 0.5 }.map(\.text)
        return typed.contains { Self.endTheSame($0, actual) }
    }

    // MARK: TextTarget

    func insert(_ text: String) {
        remember()
        proxy.insertText(text)
        before += text
    }

    func replace(_ old: String, with new: String) -> Bool {
        guard before.hasSuffix(old) else { return false }
        remember()
        // The letters both share stay, so less of the word flickers.
        let shared = zip(old, new).prefix { $0 == $1 }.count
        for _ in 0..<(old.count - shared) { proxy.deleteBackward() }
        before.removeLast(old.count - shared)
        let rest = String(new.dropFirst(shared))
        if !rest.isEmpty { proxy.insertText(rest) }
        before += rest
        return true
    }

    func textBeforeCaret() -> String? { before }

    func isLetterAfterCaret() -> Bool {
        proxy.documentContextAfterInput?.first.map(ArmenianText.isLetter) ?? false
    }

    func deleteBackward() {
        remember()
        proxy.deleteBackward()
        if !before.isEmpty { before.removeLast() }
    }

    /// Moves the caret over this many characters: back when negative.
    func moveCaret(by steps: Int) {
        remember()
        // iOS counts in UTF-16 units, so an emoji is two.
        if steps < 0 {
            let passed = before.suffix(-steps)
            // Where the app shares no text, one step still reaches the line before.
            proxy.adjustTextPosition(byCharacterOffset: passed.isEmpty ? -1 : -passed.utf16.count)
            before.removeLast(passed.count)
        } else {
            let passed = (proxy.documentContextAfterInput ?? "").prefix(steps)
            proxy.adjustTextPosition(byCharacterOffset: passed.isEmpty ? 1 : passed.utf16.count)
            before += passed
        }
    }

    private func remember() {
        recent.append((before, Date.timeIntervalSinceReferenceDate))
        if recent.count > 12 { recent.removeFirst() }
        if before.count > 400 { before = String(before.suffix(300)) }
    }

    /// The app often shares only the last sentence, so only the ends are compared.
    private static func endTheSame(_ a: String, _ b: String) -> Bool {
        let length = min(a.count, b.count, 20)
        return length == 0 ? a.isEmpty && b.isEmpty : a.suffix(length) == b.suffix(length)
    }
}
