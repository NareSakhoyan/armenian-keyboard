import AppKit
import Testing
@testable import InputMethod

/// Compares the grey text with where a real text view puts the same letters.
@MainActor @Suite(.serialized) struct InlineSuggestionTests {
    private let word = "շնորհակ", rest = "ալություն"

    private func textView(_ text: String, _ font: NSFont, _ style: NSParagraphStyle = .default) -> NSTextView {
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 900, height: 200))
        let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.textStorage!.setAttributedString(NSAttributedString(string: text, attributes: [.font: font, .paragraphStyle: style]))
        view.layoutManager!.ensureLayout(for: view.textContainer!)
        return view
    }

    private func baseline(_ view: NSTextView, at index: Int) -> NSPoint {
        let manager = view.layoutManager!, glyph = manager.glyphIndexForCharacter(at: index)
        let line = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let spot = manager.location(forGlyphAt: glyph), inset = view.textContainerOrigin
        let inView = NSPoint(x: line.minX + spot.x + inset.x, y: line.minY + spot.y + inset.y)
        return view.window!.convertPoint(toScreen: view.convert(inView, to: nil))
    }

    @Test(arguments: [("System", 13.0), ("System", 22), ("Helvetica", 12), ("Helvetica", 16), ("Times New Roman", 18), ("Menlo", 13)])
    func linesUpWithTheAppsText(name: String, size: Double) {
        let font = name == "System" ? NSFont.systemFont(ofSize: size) : NSFont(name: name, size: size)!
        let typed = textView("Ասա " + word, font), whole = textView("Ասա " + word + rest, font)
        let end = 4 + word.count
        let caret = typed.firstRect(forCharacterRange: NSRange(location: end, length: 0), actualRange: nil)
        let wordRect = typed.firstRect(forCharacterRange: NSRange(location: 4, length: word.count), actualRange: nil)
        let expected = baseline(whole, at: end)
        let expectedWidth = whole.firstRect(forCharacterRange: NSRange(location: end, length: rest.count), actualRange: nil).width

        // With and without being told the font.
        for known in [font, nil] {
            let placement = InlinePlacement(after: word, caret: caret, wordRect: wordRect, font: known)!
            let width = InlinePlacement.line(rest, placement.font).width
            #expect(abs(placement.origin.x - expected.x) < 1)
            #expect(abs(placement.origin.y - expected.y) < (known == nil ? 2.5 : 1.5))
            #expect(abs(width / expectedWidth - 1) < 0.06)
        }
    }

    /// Chat and note apps often add space between lines.
    @Test(arguments: ["multiple", "minimum", "spacing", "both"])
    func staysOnTheBaselineOfSpacedLines(kind: String) {
        let style = NSMutableParagraphStyle()
        if kind == "multiple" { style.lineHeightMultiple = 1.4 }
        if kind == "minimum" || kind == "both" { style.minimumLineHeight = 26 }
        if kind == "spacing" || kind == "both" { style.lineSpacing = 6 }
        for font in [NSFont.systemFont(ofSize: 14), NSFont(name: "Helvetica", size: 14)!] {
            // A line with more below it, and the last line.
            for (text, end) in [(word + "\n" + word, word.count), (word + "\n" + word, 2 * word.count + 1)] {
                let typed = textView(text, font, style)
                let caret = typed.firstRect(forCharacterRange: NSRange(location: end, length: 0), actualRange: nil)
                let wordRect = typed.firstRect(forCharacterRange: NSRange(location: end - word.count, length: word.count), actualRange: nil)
                let expected = baseline(typed, at: end - 1).y
                let gap = end == word.count ? style.lineSpacing : 0
                for known in [font, nil] {
                    let placement = InlinePlacement(after: word, caret: caret, wordRect: wordRect, font: known, gapBelow: gap)!
                    #expect(abs(placement.origin.y - expected) < 1.2)
                }
            }
        }
    }

    /// Telegram reports the typed word 5 points narrower than it draws it.
    @Test func keepsAFontThatFitsTheLine() {
        let font = NSFont.systemFont(ofSize: 13), short = "շն"
        let width = InlinePlacement.line(short, font).width
        let caret = NSRect(x: 600, y: 417, width: 1, height: 15)
        let narrow = NSRect(x: 605 - width, y: 432, width: width - 5, height: 15)
        #expect(InlinePlacement(after: short, caret: caret, wordRect: narrow, font: font)!.font.pointSize == 13)

        // A page zoomed to twice the size still reports the font it started from.
        let tall = NSRect(x: 600, y: 400, width: 1, height: 32)
        let wide = NSRect(x: 600 - 2 * width, y: 432, width: 2 * width, height: 32)
        let zoomed = InlinePlacement(after: short, caret: tall, wordRect: wide, font: font)!
        #expect(abs(zoomed.font.pointSize / 26 - 1) < 0.1, "\(zoomed.font.pointSize)")
    }

    @Test func refusesUnusableCarets() {
        #expect(InlinePlacement(after: word, caret: .zero, wordRect: nil, font: nil) == nil)
        #expect(InlinePlacement(after: word, caret: NSRect(x: 0, y: 0, width: 1, height: 700), wordRect: nil, font: nil) == nil)
    }

    @Test func followsTyping() {
        let inline = InlineSuggestion.shared
        let caret = NSRect(x: 300, y: 300, width: 1, height: 16)
        inline.show(rest, after: word, at: InlinePlacement(after: word, caret: caret, wordRect: nil, font: .systemFont(ofSize: 13))!)
        inline.follow(word + "ա")
        #expect(inline.isVisible)
        #expect(inline.placement!.origin.x > 300)
        inline.follow(word + "ատ")
        #expect(!inline.isVisible)
    }
}
