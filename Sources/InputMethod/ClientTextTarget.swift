import AppKit
import InputMethodKit
import KeyboardCore

/// Connects the typing session to the text field in the current app.
struct ClientTextTarget: TextTarget {
    let client: IMKTextInput

    private static let atCaret = NSRange(location: NSNotFound, length: NSNotFound)

    func insert(_ text: String) {
        client.insertText(text, replacementRange: Self.atCaret)
    }

    func replace(_ old: String, with new: String) -> Bool {
        let caret = client.selectedRange(), length = old.utf16.count
        guard caret.location != NSNotFound, caret.length == 0, caret.location >= length else { return false }
        let range = NSRange(location: caret.location - length, length: length)
        // Never overwrite text unless the app confirms it is the word we typed.
        guard client.attributedSubstring(from: range)?.string == old else { return false }
        client.insertText(new, replacementRange: range)
        return true
    }

    func textBeforeCaret() -> String? {
        let caret = client.selectedRange()
        guard caret.location != NSNotFound else { return nil }
        let length = min(caret.location, 60)
        if length == 0 { return "" }
        return client.attributedSubstring(from: NSRange(location: caret.location - length, length: length))?.string
    }

    func isLetterAfterCaret() -> Bool {
        let caret = client.selectedRange()
        guard caret.location != NSNotFound else { return false }
        let next = NSRange(location: caret.location + caret.length, length: 1)
        guard next.location < client.length() else { return false }
        return client.attributedSubstring(from: next)?.string.first?.isLetter ?? false
    }
}

extension IMKTextInput {
    /// The caret on screen, or zero if the app doesn't say.
    ///
    /// The line rectangle is the one to trust. Through InputMethodKit,
    /// `firstRect` comes back with the top of the line as its origin, so it
    /// describes the space above the line.
    func caretRect() -> NSRect {
        let line = lineRect(), first = firstRectAtCaret()
        return line.height > 0 ? line : first
    }

    /// The caret, only if both of the app's answers describe the same place.
    func exactCaretRect() -> NSRect? {
        let line = lineRect(), first = firstRectAtCaret()
        guard line.height > 0 else { return nil }
        if first.height > 0 {
            guard abs(first.minX - line.minX) < 3, abs(first.minY - line.minY) < 1.5 * line.height else { return nil }
        }
        return line
    }

    private func lineRect() -> NSRect {
        var rect = NSRect.zero
        _ = attributes(forCharacterIndex: 0, lineHeightRectangle: &rect)
        return rect
    }

    private func firstRectAtCaret() -> NSRect {
        let caret = selectedRange()
        guard caret.location != NSNotFound else { return .zero }
        return firstRect(forCharacterRange: NSRange(location: caret.location, length: 0), actualRange: nil)
    }
}
