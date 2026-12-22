import AppKit

/// A small label that appears briefly by the caret when digit lock changes.
final class DigitLockBadge: FloatingPanel {
    static let shared = DigitLockBadge()

    private let label = NSTextField(labelWithString: "")
    private var hideTimer: Timer?

    func show(_ text: String, near caret: NSRect) {
        if label.superview == nil {
            label.font = .systemFont(ofSize: 13, weight: .medium)
            background.addSubview(label)
        }
        label.stringValue = text
        label.sizeToFit()
        label.setFrameOrigin(NSPoint(x: 8, y: 4))
        place(size: NSSize(width: label.frame.width + 16, height: label.frame.height + 8), near: caret)

        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 0.9, repeats: false) { [weak self] _ in self?.hide() }
    }
}
