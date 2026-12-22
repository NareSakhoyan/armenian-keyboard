import AppKit

/// Shows the rest of a word in grey, right after the caret. It is drawn in a
/// see-through window over the app, so the app's own text never changes.
final class InlineSuggestion {
    static let shared = InlineSuggestion()

    private(set) var placement: InlinePlacement?
    private var word = "", rest = ""
    private let view = InlineTextView()

    private lazy var panel: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = view
        return panel
    }()

    var isVisible: Bool { placement != nil }

    func show(_ rest: String, after word: String, at placement: InlinePlacement) {
        self.word = word
        self.rest = rest
        self.placement = placement
        draw()
    }

    func hide() {
        guard isVisible else { return }
        placement = nil
        panel.orderOut(nil)
    }

    /// Keeps up with typing right away, before the next look-up: the grey text
    /// gives up the letters just typed, or disappears if they don't match.
    func follow(_ newWord: String) {
        guard var placement, newWord != word else { return }
        guard newWord.hasPrefix(word), rest.hasPrefix(newWord.dropFirst(word.count)), newWord.count < word.count + rest.count else {
            return hide()
        }
        let typed = String(newWord.dropFirst(word.count))
        let step = InlinePlacement.line(typed, placement.font).width
        placement.origin.x += step
        placement.caret.origin.x += step
        show(String(rest.dropFirst(typed.count)), after: newWord, at: placement)
    }

    private func draw() {
        guard let placement else { return }
        let line = InlinePlacement.line(rest, placement.font, color: InlineTextView.color)
        let margin: CGFloat = 2
        // Whole points keep the window sharp; the remainder moves the text inside.
        let corner = NSPoint(
            x: (placement.origin.x - margin).rounded(.down),
            y: (placement.origin.y - line.descent - margin).rounded(.down)
        )
        view.line = line.line
        view.baseline = NSPoint(x: placement.origin.x - corner.x, y: placement.origin.y - corner.y)
        view.needsDisplay = true
        let size = NSSize(width: ceil(line.width) + 2 * margin + 1, height: ceil(line.ascent + line.descent) + 2 * margin + 1)
        panel.setFrame(NSRect(origin: corner, size: size), display: true)
        panel.orderFrontRegardless()
    }
}

final class InlineTextView: NSView {
    /// Readable on both light and dark pages, since we can't see which it is.
    static let color = NSColor(white: 0.55, alpha: 0.95)

    var line: CTLine?
    var baseline = NSPoint.zero

    override func draw(_ dirtyRect: NSRect) {
        guard let line, let context = NSGraphicsContext.current?.cgContext else { return }
        context.textPosition = baseline
        CTLineDraw(line, context)
    }
}
