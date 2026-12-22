// Draws the iPhone app icon, a white key with ԱԲԳ on apricot:
// swift scripts/make-app-icon.swift ios/App/Assets.xcassets/AppIcon.appiconset/AppIcon.png
import AppKit
import UniformTypeIdentifiers

let size = 1024.0
let colors = CGColorSpace(name: CGColorSpace.sRGB)!
// No transparency: the App Store refuses icons that have any.
let context = CGContext(
    data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
    space: colors, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
)!

func color(_ hex: Int) -> CGColor {
    CGColor(
        srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
        blue: Double(hex & 0xFF) / 255, alpha: 1
    )
}

func fill(from top: Int, to bottom: Int, in rect: CGRect) {
    let gradient = CGGradient(colorsSpace: colors, colors: [color(top), color(bottom)] as CFArray, locations: nil)!
    context.drawLinearGradient(
        gradient, start: CGPoint(x: 0, y: rect.maxY), end: CGPoint(x: 0, y: rect.minY),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
}

// iOS rounds the corners itself, so the background fills the square.
fill(from: 0xF9B347, to: 0xEC7A1E, in: CGRect(x: 0, y: 0, width: size, height: size))

let key = CGRect(x: 122, y: 262, width: 780, height: 520)
let shape = CGPath(roundedRect: key, cornerWidth: 120, cornerHeight: 120, transform: nil)
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -26), blur: 50, color: CGColor(gray: 0, alpha: 0.28))
context.addPath(shape)
context.setFillColor(color(0xFFFFFF))
context.fillPath()
context.restoreGState()
context.saveGState()
context.addPath(shape)
context.clip()
fill(from: 0xFFFFFF, to: 0xECEFF3, in: key)
context.restoreGState()

let line = CTLineCreateWithAttributedString(NSAttributedString(
    string: "ԱԲԳ",
    attributes: [.font: NSFont.systemFont(ofSize: 300, weight: .bold), .foregroundColor: NSColor(cgColor: color(0x2A2E35))!]
))
let letters = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
// As large as fits with room to spare at the sides.
let scale = min(1, key.width * 0.76 / letters.width)
context.translateBy(x: key.midX, y: key.midY)
context.scaleBy(x: scale, y: scale)
context.textPosition = CGPoint(x: -letters.midX, y: -letters.midY)
CTLineDraw(line, context)

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(file, context.makeImage()!, nil)
guard CGImageDestinationFinalize(file) else { fatalError("Could not write \(url.path)") }
