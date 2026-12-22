import AppKit
import InputMethodKit
import Testing
@testable import InputMethod

/// Stands in for a text field in another app.
private final class FakeClient: NSObject, IMKTextInput {
    var text = ""
    var usedMarkedText = false
    var keyboard: String?
    /// The line the caret is on. `firstRect` reports its top as the origin, as
    /// InputMethodKit does for real apps.
    var line = NSRect.zero
    var firstRectOffset = NSPoint.zero

    func insertText(_ string: Any!, replacementRange: NSRange) {
        let new = string as? String ?? ""
        guard replacementRange.location != NSNotFound else { return text += new }
        text = (text as NSString).replacingCharacters(in: replacementRange, with: new)
    }
    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) { usedMarkedText = true }
    func overrideKeyboard(withKeyboardNamed name: String!) { keyboard = name }

    func selectedRange() -> NSRange { NSRange(location: text.utf16.count, length: 0) }
    func markedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        NSAttributedString(string: (text as NSString).substring(with: range))
    }
    func length() -> Int { text.utf16.count }
    func characterIndex(for point: NSPoint, tracking: IMKLocationToOffsetMappingMode,
                        inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { 0 }
    func attributes(forCharacterIndex index: Int,
                    lineHeightRectangle: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
        lineHeightRectangle?.pointee = line
        return [:]
    }
    func validAttributesForMarkedText() -> [Any]! { [] }
    func selectMode(_ modeIdentifier: String!) {}
    func supportsUnicode() -> Bool { true }
    func bundleIdentifier() -> String! { "test" }
    func windowLevel() -> CGWindowLevel { 0 }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
    func uniqueClientIdentifierString() -> String! { "test" }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer!) -> NSRect {
        line == .zero ? .zero : NSRect(x: line.minX + firstRectOffset.x, y: line.maxY + firstRectOffset.y, width: 0, height: line.height)
    }
}

@MainActor @Suite(.serialized) struct ControllerTests {
    private let client = FakeClient()
    private let controller = ArmenianInputController()

    init() { ArmenianInputController.digitLock = false }

    private func key(_ code: UInt16, _ flags: NSEvent.ModifierFlags = []) -> Bool {
        controller.handle(event(.keyDown, code, flags, at: 0), client: client)
    }

    private func event(_ type: NSEvent.EventType, _ code: UInt16, _ flags: NSEvent.ModifierFlags,
                       at time: TimeInterval) -> NSEvent {
        NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags, timestamp: time, windowNumber: 0,
                         context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                         keyCode: code)!
    }

    @Test func lettersAreInsertedWithoutUnderline() {
        #expect(key(0)); #expect(key(1))
        #expect(client.text == "աս")
        #expect(client.usedMarkedText == false)
        #expect(key(36) == false) // Return goes straight to the app, so chats send
        #expect(client.text == "աս")
    }

    @Test func replacesOnlyTheWordBeforeTheCaret() {
        client.text = "լավ բարեվ"
        let target = ClientTextTarget(client: client)
        #expect(target.replace("բարեվ", with: "բարև"))
        #expect(client.text == "լավ բարև")
        #expect(target.replace("ուրիշ", with: "x") == false)
        #expect(target.replace("շատ երկար բառ", with: "x") == false)
        #expect(client.text == "լավ բարև")
    }

    /// Numbers reported by Notes on macOS 27.
    @Test func usesTheLineTheCaretIsOn() {
        client.line = NSRect(x: 1146.5, y: 758, width: 1, height: 16)
        #expect(client.firstRect(forCharacterRange: NSRange(), actualRange: nil).minY == 774)
        #expect(client.caretRect() == client.line)
        #expect(client.exactCaretRect() == client.line)
    }

    @Test func distrustsCaretsThatDisagree() {
        client.line = NSRect(x: 100, y: 758, width: 1, height: 16)
        client.firstRectOffset = NSPoint(x: 40, y: 0)
        #expect(client.exactCaretRect() == nil)
        client.firstRectOffset = NSPoint(x: 0, y: 200)
        #expect(client.exactCaretRect() == nil)
        client.line = .zero
        #expect(client.exactCaretRect() == nil)
    }

    @Test func shortcutsReachTheApp() {
        _ = key(0)
        #expect(key(8, .command) == false)
        #expect(key(18, .command) == false)
        #expect(client.text == "ա")
    }

    @Test func movingReToTheRKeyChangesWhatIsTyped() {
        defer { Settings.reOnR = false }
        Settings.reOnR = false
        #expect(key(15)); #expect(key(28))
        #expect(client.text == "ռր")

        controller.toggleReOnR(nil)
        #expect(Settings.reOnR)
        #expect(key(15)); #expect(key(28))
        #expect(client.text == "ռրրռ")

        controller.toggleReOnR(nil)
        #expect(key(15))
        #expect(client.text == "ռրրռռ")
    }

    @Test func usesLatinLayoutForShortcuts() {
        controller.activateServer(client)
        #expect(client.keyboard == "com.apple.keylayout.ABC")
    }

    @Test func doubleTapOptionTogglesDigitLock() {
        for start in [1.0, 1.2] {
            _ = controller.handle(event(.flagsChanged, 58, .option, at: start), client: client)
            _ = controller.handle(event(.flagsChanged, 58, [], at: start + 0.05), client: client)
        }
        #expect(ArmenianInputController.digitLock)
        _ = key(18)
        #expect(client.text == "1")
        ArmenianInputController.digitLock = false
    }
}
