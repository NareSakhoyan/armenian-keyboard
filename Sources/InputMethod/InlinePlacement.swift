import AppKit
import InputMethodKit
import os

private let placementLog = Logger(subsystem: "io.github.armkeyboard", category: "placement")

/// Where and how to draw text so that it looks like part of the app's own line.
struct InlinePlacement: Equatable {
    var font: NSFont
    /// Left end of the text's baseline, in screen coordinates.
    var origin: NSPoint
    /// The caret this was worked out from. If it moves, the placement is wrong.
    var caret: NSRect

    /// - Parameters:
    ///   - word: what is already typed, right before the caret
    ///   - wordRect: where the app shows that word, if it says
    ///   - font: the app's font, if it says
    ///   - gapBelow: line spacing included at the bottom of the caret
    init?(
        after word: String, caret: NSRect, wordRect: NSRect?, font: NSFont?,
        gapBelow: CGFloat = 0
    ) {
        guard caret.height >= 8, caret.height <= 120 else { return nil }
        let reported = font
        var font = font ?? .systemFont(ofSize: caret.height * 0.8)
        // A reported font as tall as the line is the right one. Telegram reports
        // words 5 points narrower than it draws them, so their width can't be trusted.
        let fitsLine = reported != nil && (0.85...1.25).contains(caret.height / (font.ascender - font.descender))

        // Otherwise the word's real width gives the true size, even on a zoomed page.
        if !fitsLine, let wordRect, wordRect.width > 0, wordRect.height < caret.height * 1.5, abs(wordRect.maxX - caret.minX) < 3 {
            for _ in 0..<2 {
                let ratio = wordRect.width / Self.line(word, font).width
                guard (0.4...3).contains(ratio) else { break }
                font = font.withSize(font.pointSize * ratio)
            }
        }

        let line = Self.line(word, font)
        // A size this different from the line height means we were told nonsense.
        guard line.ascent + line.descent < caret.height * 1.6, line.ascent + line.descent > caret.height * 0.4 else { return nil }
        self.font = font
        self.caret = caret

        // Mac text puts extra line height above the letters, so measure from
        // the bottom, above any gap before the next line.
        let descent = max(line.descent, -font.descender)
        let spare = max(0, caret.height - max(line.ascent, font.ascender) - descent)
        origin = NSPoint(x: caret.minX, y: caret.minY + descent + min(spare, gapBelow))
    }

    static func line(_ text: String, _ font: NSFont, color: NSColor = .gray)
        -> (line: CTLine, width: CGFloat, ascent: CGFloat, descent: CGFloat) {
        let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        let line = CTLineCreateWithAttributedString(string)
        var ascent: CGFloat = 0, descent: CGFloat = 0
        let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
        return (line, width, ascent, descent)
    }
}

extension IMKTextInput {
    /// Returns nil when grey text could cover something or end up misplaced.
    func inlinePlacement(after word: String, for text: String) -> InlinePlacement? {
        func refuse(_ reason: String) -> InlinePlacement? {
            logPlacement("not shown: \(reason)")
            return nil
        }
        let selection = selectedRange(), length = word.utf16.count
        guard selection.location != NSNotFound, selection.length == 0, selection.location >= length else {
            return refuse("no caret")
        }
        let wordRange = NSRange(location: selection.location - length, length: length)
        guard let typed = attributedSubstring(from: wordRange), typed.string == word else {
            return refuse("the app doesn't report the typed word")
        }
        let next = NSRange(location: selection.location, length: 1)
        let following = next.location < self.length() ? attributedSubstring(from: next)?.string.first : nil
        if let following, !following.isNewline { return refuse("text after the caret") }

        guard let caret = exactCaretRect() else { return refuse("no clear caret position, \(caretRect())") }
        let reported = attributes(forCharacterIndex: 0, lineHeightRectangle: nil) ?? [:]
        let font = typed.attribute(.font, at: 0, effectiveRange: nil) as? NSFont ?? reported["NSFont"] as? NSFont
        let style = typed.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        let wordRect = firstRect(forCharacterRange: wordRange, actualRange: nil)
        // Only lines with another line below them include the spacing.
        let gap = following == nil ? 0 : style?.lineSpacing ?? 0
        let details = "caret \(caret), word \(wordRect), font \(font?.fontName ?? "none") \(font?.pointSize ?? 0), gap \(gap)"
        guard let placement = InlinePlacement(after: word, caret: caret, wordRect: wordRect, font: font, gapBelow: gap) else {
            return refuse("sizes don't fit, \(details)")
        }
        let end = placement.origin.x + InlinePlacement.line(text, placement.font).width
        guard let edge = Self.rightEdgeOfWindow(at: NSPoint(x: caret.minX, y: caret.midY)), end < edge - 6 else {
            return refuse("no room in the window, \(details)")
        }
        logPlacement("at \(placement.origin), \(details)")
        return placement
    }

    /// Positions and font only. Never the text.
    private func logPlacement(_ message: @autoclosure () -> String) {
        guard Settings.logsPlacement else { return }
        let report = "app \(bundleIdentifier() ?? "?"), \(message())"
        placementLog.notice("Placement: \(report, privacy: .public)")
    }

    private static func rightEdgeOfWindow(at point: NSPoint) -> CGFloat? {
        guard let primary = NSScreen.screens.first else { return nil }
        // The window list measures from the top of the main screen.
        let flipped = CGPoint(x: point.x, y: primary.frame.maxY - point.y)
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        for window in windows ?? [] where window[kCGWindowOwnerPID as String] as? Int32 != getpid() {
            guard let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds), frame.contains(flipped) else { continue }
            return frame.maxX
        }
        return nil
    }
}
