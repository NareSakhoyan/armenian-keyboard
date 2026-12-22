import AppKit
import KeyboardCore

/// The list of words under the caret.
final class SuggestionPanel: FloatingPanel {
    static let shared = SuggestionPanel()

    private let list = SuggestionListView()

    func show(_ suggestions: [Suggestion], selected: Int?, near caret: NSRect) {
        if list.superview == nil { background.addSubview(list) }
        list.suggestions = suggestions
        list.selected = selected
        let size = list.fittingSize
        list.frame = NSRect(origin: .zero, size: size)
        list.needsDisplay = true
        place(size: size, near: caret)
    }
}

final class SuggestionListView: NSView {
    var suggestions: [Suggestion] = []
    var selected: Int?

    private static let rowHeight: CGFloat = 24, padding: CGFloat = 4, inset: CGFloat = 9
    private static let wordFont = NSFont.systemFont(ofSize: 14)
    private static let hintFont = NSFont.systemFont(ofSize: 11)

    override var isFlipped: Bool { true }

    /// The key that picks this row, shown on the right.
    private func hint(_ index: Int) -> String {
        if selected != nil { return index == selected ? "⏎" : "" }
        if suggestions[index].isAutomatic { return "space" }
        return index == 0 ? "tab" : ""
    }

    override var fittingSize: NSSize {
        let widest = suggestions.indices.map { index in
            let word = (suggestions[index].text as NSString).size(withAttributes: [.font: Self.wordFont]).width
            let hint = (hint(index) as NSString).size(withAttributes: [.font: Self.hintFont]).width
            return word + (hint > 0 ? hint + 18 : 0)
        }.max() ?? 0
        return NSSize(
            width: max(90, ceil(widest) + 2 * (Self.inset + Self.padding)),
            height: CGFloat(suggestions.count) * Self.rowHeight + 2 * Self.padding
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        for (index, suggestion) in suggestions.enumerated() {
            let row = NSRect(
                x: Self.padding, y: Self.padding + CGFloat(index) * Self.rowHeight,
                width: bounds.width - 2 * Self.padding, height: Self.rowHeight
            )
            let isSelected = index == selected
            if isSelected {
                NSColor.controlAccentColor.setFill()
                NSBezierPath(roundedRect: row, xRadius: 4, yRadius: 4).fill()
            }
            let color: NSColor = isSelected ? .alternateSelectedControlTextColor : .labelColor
            draw(suggestion.text, font: Self.wordFont, color: color, in: row, alignRight: false)
            draw(hint(index), font: Self.hintFont, color: isSelected ? color : .secondaryLabelColor, in: row, alignRight: true)
        }
    }

    private func draw(_ text: String, font: NSFont, color: NSColor, in row: NSRect, alignRight: Bool) {
        let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        let size = string.size()
        let x = alignRight ? row.maxX - Self.inset - size.width : row.minX + Self.inset
        string.draw(at: NSPoint(x: x, y: row.midY - size.height / 2))
    }
}
