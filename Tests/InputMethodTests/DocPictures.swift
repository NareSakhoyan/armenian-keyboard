import AppKit
import Foundation
import KeyboardCore
import Testing
@testable import InputMethod

/// Redraws the pictures in the README from the app's own views, so they can't
/// drift from what the keyboard does. Skipped unless asked for:
///
///     DOC_PICTURES=docs scripts/test.sh --filter DocPictures
@Suite struct DocPictures {
    private static let folder = ProcessInfo.processInfo.environment["DOC_PICTURES"]

    @MainActor @Test(.enabled(if: folder != nil))
    func redraw() throws {
        let folder = URL(fileURLWithPath: Self.folder ?? ".")
        // The pictures show the layout people get before they change anything.
        #expect(!Settings.reOnR)

        let layout = LayoutView(frame: NSRect(origin: .zero, size: LayoutView.size))
        try save(layout, to: folder.appendingPathComponent("layout.png"))

        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let setup = SetupWindow(installer: Installer(source: root.appendingPathComponent("Armenian Keyboard.app"), home: root))
        setup.showReady(.ready)
        let page = try #require(setup.window.contentView)
        try save(page, to: folder.appendingPathComponent("setup.png"))
    }

    /// Light mode, at twice the size, as on a Retina screen.
    @MainActor private func save(_ view: NSView, to file: URL) throws {
        view.appearance = NSAppearance(named: .aqua)
        view.layoutSubtreeIfNeeded()
        let size = view.bounds.size
        let drawn = try canvas(size)
        view.cacheDisplay(in: view.bounds, to: drawn)

        // A view has no background of its own; the window paints it. Without one
        // the dark text disappears on a dark page.
        let picture = try canvas(size)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = try #require(NSGraphicsContext(bitmapImageRep: picture))
        let whole = NSRect(origin: .zero, size: size)
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            NSColor.windowBackgroundColor.setFill()
            whole.fill()
        }
        // Plain draw(in:) copies, and would bring the see-through pixels along.
        drawn.draw(in: whole, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        try #require(picture.representation(using: .png, properties: [:])).write(to: file)
    }

    private func canvas(_ size: NSSize) throws -> NSBitmapImageRep {
        let canvas = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        canvas.size = size
        return canvas
    }
}
