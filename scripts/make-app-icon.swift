// Draws the iPhone app icon, an apricot Ա, in the three looks iOS picks from:
// on white, on black for a dark Home Screen, and in greys for a tinted one.
// swift scripts/make-app-icon.swift ios/App/Assets.xcassets/AppIcon.appiconset
import AppKit
import UniformTypeIdentifiers

let size = 1024.0
let colors = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: Int) -> CGColor {
    CGColor(
        srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
        blue: Double(hex & 0xFF) / 255, alpha: 1
    )
}

/// One look of the icon. Each pair of colours runs from the top to the bottom.
struct Look {
    let file: String
    let background: (Int, Int)
    let letter: (Int, Int)
}

let looks = [
    // The apricot is deeper on white, where the lighter one would look faint.
    Look(file: "AppIcon.png", background: (0xFFFFFF, 0xF3F4F6), letter: (0xF6A532, 0xE9831C)),
    Look(file: "AppIcon-Dark.png", background: (0x1E2127, 0x0B0C0F), letter: (0xFBBE5A, 0xF4A335)),
    // iOS colours this one itself, from how light each part is.
    Look(file: "AppIcon-Tinted.png", background: (0x000000, 0x000000), letter: (0xFFFFFF, 0xD9D9D9)),
]

func draw(_ look: Look) -> CGImage {
    // No transparency: the App Store refuses icons that have any.
    let context = CGContext(
        data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
        space: colors, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!

    func fill(_ pair: (Int, Int), in rect: CGRect) {
        let gradient = CGGradient(colorsSpace: colors, colors: [color(pair.0), color(pair.1)] as CFArray, locations: nil)!
        context.drawLinearGradient(
            gradient, start: CGPoint(x: 0, y: rect.maxY), end: CGPoint(x: 0, y: rect.minY),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    // iOS rounds the corners itself, so the background fills the square.
    let square = CGRect(x: 0, y: 0, width: size, height: size)
    fill(look.background, in: square)

    let font = NSFont.systemFont(ofSize: 400, weight: .bold)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Ա", attributes: [.font: font]))
    let letter = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    // As large as fits with room to spare around it.
    let scale = min(size * 0.60 / letter.width, size * 0.56 / letter.height)
    let height = letter.height * scale
    let bottom = (size - height) / 2

    // The letter is a window onto its colours, so they can run from top to bottom.
    context.saveGState()
    context.translateBy(x: size / 2, y: size / 2)
    context.scaleBy(x: scale, y: scale)
    context.textPosition = CGPoint(x: -letter.midX, y: -letter.midY)
    context.setTextDrawingMode(.clip)
    CTLineDraw(line, context)
    context.concatenate(context.ctm.inverted())
    fill(look.letter, in: CGRect(x: 0, y: bottom, width: size, height: height))
    context.restoreGState()
    return context.makeImage()!
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for look in looks {
    let url = folder.appendingPathComponent(look.file)
    let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(file, draw(look), nil)
    guard CGImageDestinationFinalize(file) else { fatalError("Could not write \(url.path)") }
}
