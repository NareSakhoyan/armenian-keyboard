import Foundation
import Testing
@testable import KeyboardCore

/// A text field, as a phone keyboard sees one.
private final class Field: TextTarget {
    var text = ""

    func insert(_ new: String) { text += new }
    func replace(_ old: String, with new: String) -> Bool {
        guard text.hasSuffix(old) else { return false }
        text.removeLast(old.count)
        text += new
        return true
    }
    func textBeforeCaret() -> String? { text }
    func isLetterAfterCaret() -> Bool { false }
}

private let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Resources")
private let touchSpeller: Speller = {
    let speller = Speller(resources: resources)!
    speller.use(TouchLayout.easternPhonetic)
    return speller
}()

@Suite(.serialized) struct TouchTypingTests {
    private let layout = TouchLayout.easternPhonetic
    private let field = Field()
    private let session = TypingSession()

    init() {
        touchSpeller.setPersonalWords([])
        touchSpeller.phrases = PhraseMemory()
        session.speller = touchSpeller
    }

    private func tap(_ text: String) {
        for key in text.map(String.init) { session.type(key, in: field) }
    }

    private func delete() {
        if !session.deleteBackward(in: field) { field.text.removeLast() }
    }

    // MARK: Layout

    @Test func everyLetterHasOneKey() {
        let keys = layout.letters.flatMap { $0 }
        #expect(keys.count == 39)
        #expect(Set(keys) == Set("աբգդեզէըթժիլխծկհձղճմյնշոչպջռսվտրցւփքօֆև".map(String.init)))
    }

    @Test func rowsFitAPhone() {
        #expect(layout.letters.map(\.count) == [10, 10, 11, 8])
        for page in [layout.numbers, layout.symbols] { #expect(page.allSatisfy { $0.count <= 10 }) }
    }

    @Test func shiftWritesYevTheArmenianWay() {
        #expect(TouchLayout.text(for: "ա", shift: .off) == "ա")
        #expect(TouchLayout.text(for: "ա", shift: .once) == "Ա")
        #expect(TouchLayout.text(for: "և", shift: .once) == "Եվ")
        #expect(TouchLayout.text(for: "և", shift: .locked) == "ԵՎ")
    }

    @Test func neighboursComeFromThePhoneRows() {
        func touch(_ a: String, _ b: String) -> Bool {
            let pair = (ArmenianText.encode(a)![0], ArmenianText.encode(b)![0])
            return layout.neighbouringLetters().contains { $0 == pair }
        }
        #expect(touch("ռ", "ե"))
        #expect(touch("ր", "ւ"))
        #expect(touch("շ", "մ"))
        #expect(!touch("ա", "պ"))
        #expect(!touch("զ", "ա")) // Shift sits between them
    }

    // MARK: Typing

    @Test func tapsGoStraightIntoTheText() {
        tap("բարև ձեզ։ ")
        #expect(field.text == "բարև ձեզ։ ")
    }

    @Test func capitalYevCountsAsLetters() {
        tap("Եվ")
        #expect(session.word == "Եվ")
    }

    @Test func spaceCorrectsAMisspelledWord() {
        tap("բարեվ ")
        #expect(field.text == "բարև ")
        tap("շնորհակալուտյուն, ")
        #expect(field.text == "բարև շնորհակալություն, ")
    }

    @Test func deleteUndoesACorrection() {
        tap("բարեվ ")
        delete()
        #expect(field.text == "բարեվ ")
        delete()
        #expect(field.text == "բարեվ")
    }

    @Test func tappingASuggestionFinishesTheWord() {
        tap("շնորհակ")
        let first = session.suggestions[0].text
        #expect(first.hasPrefix("շնորհակալ"))
        session.choose(0, in: field)
        #expect(field.text == first + " ")
        #expect(session.suggestions.isEmpty)
        tap("ես")
        #expect(field.text == first + " ես")
    }

    @Test func returnEndsTheWord() {
        tap("բարև")
        session.endLine()
        field.insert("\n")
        #expect(session.word.isEmpty)
        tap("ձեզ")
        #expect(field.text == "բարև\nձեզ")
    }
}
