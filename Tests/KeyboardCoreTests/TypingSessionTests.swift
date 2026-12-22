import Foundation
import Testing
@testable import KeyboardCore

/// A text field that behaves like a normal app.
private final class Field: TextTarget {
    var text = ""
    var after = ""
    var sharesText = true

    func insert(_ new: String) { text += new }
    func replace(_ old: String, with new: String) -> Bool {
        guard sharesText, text.hasSuffix(old) else { return false }
        text.removeLast(old.count)
        text += new
        return true
    }
    func textBeforeCaret() -> String? { sharesText ? text : nil }
    func isLetterAfterCaret() -> Bool { after.first?.isLetter ?? false }
}

private let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Resources")
private let sharedSpeller = Speller(resources: resources)!

/// Key code and modifiers for every character the layout can type.
private let keys: [String: (UInt16, KeyModifiers)] = {
    var result: [String: (UInt16, KeyModifiers)] = [" ": (49, [])]
    for (code, key) in KeyLayout.easternPhonetic.keys where code != 10 {
        if let option = key.option { result[option] = (code, .option) }
    }
    for (code, key) in KeyLayout.easternPhonetic.keys where code != 10 {
        result[key.shift] = (code, .shift)
        result[key.base] = (code, [])
    }
    return result
}()

@Suite(.serialized) struct TypingSessionTests {
    private let field = Field()
    private let session = TypingSession()
    private let tab: UInt16 = 48, returnKey: UInt16 = 36, down: UInt16 = 125, up: UInt16 = 126
    private let escape: UInt16 = 53, left: UInt16 = 123

    init() {
        sharedSpeller.setPersonalWords([])
        sharedSpeller.phrases = PhraseMemory()
        session.speller = sharedSpeller
    }

    @discardableResult
    private func press(_ code: UInt16, _ modifiers: KeyModifiers = []) -> Bool {
        session.press(code, modifiers: modifiers, in: field)
    }

    private func type(_ text: String) {
        for character in text.map(String.init) {
            let (code, modifiers) = keys[character]!
            if !press(code, modifiers) { field.text += character }
        }
    }

    private func delete() {
        if !press(51) { field.text.unicodeScalars.removeLast() }
    }

    // MARK: Plain typing

    @Test func textGoesStraightIntoTheApp() {
        type("բարև")
        #expect(field.text == "բարև")
    }

    @Test func returnAlwaysReachesTheApp() {
        type("բարև")
        #expect(press(returnKey) == false)
        type("բարեվ")
        #expect(press(returnKey) == false)
        #expect(field.text == "բարևբարեվ") // not corrected, because Return may send it
    }

    @Test func typingWorksWithoutADictionary() {
        session.speller = nil
        type("բարեվ ինչո՞ւ, 2026թ։")
        #expect(field.text == "բարեվ ինչո՞ւ, 2026թ։")
    }

    // MARK: Correction

    @Test func spaceCorrectsAMisspelledWord() {
        type("բարեվ ")
        #expect(field.text == "բարև ")
        type("շնորհակալուտյուն ")
        #expect(field.text == "բարև շնորհակալություն ")
    }

    @Test func punctuationCorrectsToo() {
        type("բարեվ, ")
        #expect(field.text == "բարև, ")
    }

    @Test func correctWordsAreLeftAlone() {
        let text = "ես գնում եմ տուն, իսկ դու ինչո՞ւ չես գալիս։ Եվ վերջ։ "
        type(text)
        #expect(field.text == text)
    }

    @Test func capitalIsKeptAtTheStartOfASentence() {
        type("Բարեվ ")
        #expect(field.text == "Բարև ")
    }

    @Test func capitalisedWordsInsideASentenceAreLeftAlone() {
        type("ես Բարեվ ")
        #expect(field.text == "ես Բարեվ ")
    }

    @Test func deleteUndoesACorrectionAndRemembersTheWord() {
        var learned: String?
        session.onLearn = { learned = $0 }
        type("բարեվ ")
        delete()
        #expect(field.text == "բարեվ ")
        #expect(learned == "բարեվ")
        type("բարեվ ")
        #expect(field.text == "բարեվ բարեվ ")
    }

    @Test func nothingIsReplacedWhenTheAppHidesItsText() {
        field.sharesText = false
        type("բարեվ ")
        #expect(field.text == "բարեվ ")
    }

    @Test func correctionCanBeTurnedOff() {
        session.correctsWords = false
        type("բարեվ ")
        #expect(field.text == "բարեվ ")
        #expect(session.suggestions.allSatisfy { !$0.isAutomatic })
    }

    @Test func fixesSeveralFastTypingMistakes() {
        type("շոնակլաությոն ")
        #expect(field.text == "շնորհակալություն ")
    }

    @Test func slangAndLoanwordsAreLeftAlone() {
        let text = "տենց դավայ լինկը մեսիջ կարողա ստեղից միթինգի սթորի հլը "
        type(text)
        #expect(field.text == text)
    }

    @Test func fixesSpellingsOfYev() {
        type("արեվ եւ թեվ ")
        #expect(field.text == "արև և թև ")
    }

    @Test func splitsJoinedWords() {
        type("գնումեմ ինչպեսես ")
        #expect(field.text == "գնում եմ ինչպես ես ")
    }

    @Test func midSentenceCapitalIsNotLabelledAutomatic() {
        type("ես Բարեվ")
        #expect(session.suggestions.allSatisfy { !$0.isAutomatic })
    }

    @Test func correctsWhenTheAppReportsItsTextLate() {
        field.sharesText = false
        type("բարեվ ")
        type("ջա")
        #expect(field.text == "բարեվ ջա")
        field.sharesText = true
        #expect(session.finishWaitingCorrection(in: field) == false)
        #expect(field.text == "բարև ջա")
        type("ն ")
        #expect(field.text == "բարև ջան ")
    }

    @Test func lateCorrectionIsDroppedWhenTheCaretMoves() {
        field.sharesText = false
        type("բարեվ ")
        press(left)
        field.sharesText = true
        #expect(session.finishWaitingCorrection(in: field) == false)
        #expect(field.text == "բարեվ ")
    }

    // MARK: Suggestions

    @Test func commonShortWordsDoNotOfferRareLongOnes() {
        type("էլ")
        #expect(session.suggestions.isEmpty)
    }

    @Test func tabFinishesTheWord() {
        type("շնորհակ")
        let first = session.suggestions[0].text
        #expect(first.hasPrefix("շնորհակալ"))
        #expect(press(tab) == true)
        #expect(field.text == first)
        #expect(session.suggestions.isEmpty)
    }

    @Test func inlineCompletionIsWhatTabAdds() {
        type("շնորհակ")
        let rest = session.inlineCompletion!
        press(tab)
        #expect(field.text == "շնորհակ" + rest)
    }

    @Test func correctionsAndListChoicesAreNotInline() {
        type("բարեվ")
        #expect(session.inlineCompletion == nil)
        type(" շնորհ")
        press(down)
        #expect(session.inlineCompletion == nil)
        press(up)
        #expect(session.inlineCompletion != nil)
    }

    @Test func tabWorksNormallyWithoutSuggestions() {
        #expect(press(tab) == false)
    }

    @Test func arrowsPickFromTheList() {
        type("շնորհ")
        let second = session.suggestions[1].text
        #expect(press(down) == true)
        #expect(press(down) == true)
        #expect(press(returnKey) == true)
        #expect(field.text == second)
    }

    @Test func upLeavesTheList() {
        type("շնորհ")
        #expect(press(up) == false) // nothing selected, so the app moves the caret
        type(" շնորհ")
        press(down)
        #expect(press(up) == true)
        #expect(session.selectedIndex == nil)
    }

    @Test func escapeHidesSuggestionsForThisWord() {
        type("շնո")
        #expect(press(escape) == true)
        type("րհ")
        #expect(session.suggestions.isEmpty)
        type(" շնոր")
        #expect(!session.suggestions.isEmpty)
    }

    @Test func pendingCorrectionIsShownFirst() {
        type("բարեվ")
        #expect(session.suggestions.contains(Suggestion(text: "բարև", isAutomatic: true)))
    }

    @Test func namesAreCapitalised() {
        type("երևա")
        #expect(session.suggestions.contains { $0.text.hasPrefix("Երևան") })
    }

    // MARK: Moving around

    @Test func continuesAWordAfterTheCaretMoves() {
        type("շնոր")
        #expect(press(left) == false)
        type("հակ")
        #expect(session.suggestions.first?.text.hasPrefix("շնորհակ") == true)
    }

    @Test func noSuggestionsInTheMiddleOfAWord() {
        field.text = "շնոր"
        field.after = "ություն"
        type("հ")
        #expect(session.suggestions.isEmpty)
        type(" ")
        #expect(field.text == "շնորհ ")
    }

    @Test func deletingUpdatesSuggestions() {
        type("շնորհակա")
        delete()
        #expect(field.text == "շնորհակ")
        #expect(session.suggestions.allSatisfy { $0.text.hasPrefix("շնորհակ") })
    }

    // MARK: Phrases

    private func habits(after word: String) -> [String: Double] {
        var context = WordContext.unknown
        context.add(word)
        return sharedSpeller.phrases.followers(of: context)
    }

    @Test func learnsPhrasesWhileTyping() {
        type("լավ ախպեր լավ ախպեր ")
        #expect(habits(after: "լավ").isEmpty) // not until the user moves on
        type("լ")
        #expect(habits(after: "լավ").keys.sorted() == ["ախպեր"])
    }

    @Test func learnsTheLastWordOfASentMessage() {
        for _ in 0..<2 { type("լավ ախպեր"); press(returnKey); field.text = "" }
        #expect(habits(after: "լավ").keys.sorted() == ["ախպեր"])
    }

    @Test func doesNotLearnHalfWordsOrWhenOff() {
        for _ in 0..<3 { type("լավ տուն"); press(left); session.caretMoved(); field.text = "" }
        #expect(habits(after: "լավ").isEmpty)
        sharedSpeller.phrases = PhraseMemory()
        session.learnsPhrases = false
        type("լավ ախպեր լավ ախպեր լավ ախպեր ")
        #expect(sharedSpeller.phrases.isEmpty)
    }

    @Test func learnsTheTypedWordAfterAnUndo() {
        type("լավ բարեվ ")
        #expect(field.text == "լավ բարև ")
        delete()
        #expect(field.text == "լավ բարեվ ")
        type("լավ բարեվ լ")
        #expect(habits(after: "լավ").keys.sorted() == ["բարեվ"])
    }

    @Test func usesTheTextAlreadyInTheApp() {
        field.text = "Հայաստանի "
        type("հ")
        #expect(session.inlineCompletion?.lowercased() == "անրապետության")
    }
}

@Suite struct DoubleTapDetectorTests {
    @Test func twoQuickTaps() {
        var detector = DoubleTapDetector()
        detector.keyDown(at: 0)
        #expect(detector.keyUp(at: 0.1) == false)
        detector.keyDown(at: 0.2)
        #expect(detector.keyUp(at: 0.3) == true)
    }

    @Test func slowTapsDoNotCount() {
        var detector = DoubleTapDetector()
        detector.keyDown(at: 0); _ = detector.keyUp(at: 0.1)
        detector.keyDown(at: 1)
        #expect(detector.keyUp(at: 1.1) == false)
    }

    @Test func longHoldDoesNotCount() {
        var detector = DoubleTapDetector()
        detector.keyDown(at: 0); _ = detector.keyUp(at: 0.1)
        detector.keyDown(at: 0.2)
        #expect(detector.keyUp(at: 0.9) == false)
    }

    @Test func typingDigitsIsNotATap() {
        var detector = DoubleTapDetector()
        for start in [0.0, 0.2] {
            detector.keyDown(at: start)
            detector.reset() // Option+1
            #expect(detector.keyUp(at: start + 0.1) == false)
        }
    }
}
