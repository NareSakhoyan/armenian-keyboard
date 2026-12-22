// Draws the menu bar icon: swift scripts/make-icon.swift Resources/MenuIcon.pdf
import AppKit

var box = CGRect(x: 0, y: 0, width: 16, height: 16)
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let context = CGContext(url as CFURL, mediaBox: &box, nil)!
context.beginPDFPage(nil)
let line = CTLineCreateWithAttributedString(NSAttributedString(
    string: "Հ",
    attributes: [.font: NSFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: NSColor.black]
))
let glyph = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
context.textPosition = CGPoint(x: 8 - glyph.midX, y: 8 - glyph.midY)
CTLineDraw(line, context)
context.endPDFPage()
context.closePDF()
