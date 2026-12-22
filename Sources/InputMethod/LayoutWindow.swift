import AppKit
import KeyboardCore

/// A picture of the keyboard, opened from the menu bar.
public final class LayoutWindow {
    public static let shared = LayoutWindow()

    private let view = LayoutView(frame: NSRect(origin: .zero, size: LayoutView.size))
    private lazy var window: NSWindow = {
        let window = NSPanel(
            contentRect: view.frame,
            styleMask: [.titled, .closable, .nonactivatingPanel, .utilityWindow],
            backing: .buffered,
            defer: true
        )
        window.title = "ԱԲԳ – Armenian Phonetic"
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.hidesOnDeactivate = false
        window.contentView = view
        window.center()
        return window
    }()

    public func show() { window.orderFrontRegardless() }

    /// Call when the user moves ր and ռ.
    func refresh() { view.layout = Settings.layout }
}

public final class LayoutView: NSView {
    private struct Cap {
        var code: UInt16?
        var latin: String
        var width: CGFloat = 1
    }

    private static func caps(_ codes: [UInt16], _ latin: String) -> [Cap] {
        zip(codes, latin).map { Cap(code: $0, latin: String($1)) }
    }

    private static let rows: [[Cap]] = [
        caps([50, 18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24], "`1234567890-=") + [Cap(latin: "delete", width: 1.5)],
        [Cap(latin: "tab", width: 1.5)] + caps([12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30, 42], "QWERTYUIOP[]\\"),
        [Cap(latin: "caps", width: 1.75)] + caps([0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39], "ASDFGHJKL;'") + [Cap(latin: "return", width: 1.75)],
        [Cap(latin: "shift", width: 2.25)] + caps([6, 7, 8, 9, 11, 45, 46, 43, 47, 44], "ZXCVBNM,./") + [Cap(latin: "shift", width: 2.25)],
    ]

    private static let unit: CGFloat = 54, gap: CGFloat = 5, margin: CGFloat = 16, footer: CGFloat = 30
    public static let size = NSSize(
        width: 14.5 * unit - gap + 2 * margin,
        height: 4 * unit - gap + 2 * margin + footer
    )

    var layout = Settings.layout { didSet { needsDisplay = true } }

    public override var isFlipped: Bool { true }

    public override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        for (y, row) in Self.rows.enumerated() {
            var x = Self.margin
            for cap in row {
                let frame = NSRect(
                    x: x, y: Self.margin + CGFloat(y) * Self.unit,
                    width: cap.width * Self.unit - Self.gap, height: Self.unit - Self.gap
                )
                draw(cap, in: frame)
                x += cap.width * Self.unit
            }
        }
        text("Blue: with Shift.  Option + number types the digit.  Double-tap Option to lock digits on or off.",
             size: 11, color: .secondaryLabelColor,
             at: NSPoint(x: Self.margin, y: bounds.height - Self.footer - 2))
    }

    private func draw(_ cap: Cap, in frame: NSRect) {
        let key = cap.code.flatMap { layout.keys[$0] }
        (key == nil ? NSColor.clear : .controlBackgroundColor).setFill()
        let shape = NSBezierPath(roundedRect: frame, xRadius: 6, yRadius: 6)
        shape.fill()
        NSColor.separatorColor.setStroke()
        shape.stroke()

        guard let key else {
            text(cap.latin, size: 11, color: .tertiaryLabelColor, at: NSPoint(x: frame.minX + 7, y: frame.maxY - 20))
            return
        }
        // Capitals are obvious, so the top corner only shows a surprising Shift.
        if key.shift != key.base.uppercased() {
            let isMark = "՜՞".contains(key.shift)
            text(key.shift, size: isMark ? 24 : 13, color: .controlAccentColor, at: NSPoint(x: frame.minX + 6, y: frame.minY + 2))
        }
        text(key.base, size: 20, color: .labelColor, centeredIn: frame)
        text(cap.latin, size: 10, color: key.isDigitKey ? .secondaryLabelColor : .tertiaryLabelColor,
             rightAlignedAt: NSPoint(x: frame.maxX - 5, y: frame.minY + 3))
    }

    private func string(_ text: String, _ size: CGFloat, _ color: NSColor) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: color])
    }

    private func text(_ text: String, size: CGFloat, color: NSColor, at point: NSPoint) {
        string(text, size, color).draw(at: point)
    }

    private func text(_ text: String, size: CGFloat, color: NSColor, rightAlignedAt point: NSPoint) {
        let string = string(text, size, color)
        string.draw(at: NSPoint(x: point.x - string.size().width, y: point.y))
    }

    private func text(_ text: String, size: CGFloat, color: NSColor, centeredIn frame: NSRect) {
        let string = string(text, size, color), bounds = string.size()
        string.draw(at: NSPoint(x: frame.midX - bounds.width / 2, y: frame.midY - bounds.height / 2 + 3))
    }
}
