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

    @Test func holdingAVowelOffersItsMarks() {
        for vowel in "աեէըիոօւ".map(String.init) {
            #expect(layout.more[vowel] == ["\(vowel)\u{055E}", "\(vowel)\u{055C}", "\(vowel)\u{055B}"])
        }
        #expect(layout.more["բ"] == nil)
        #expect(TouchLayout.text(for: "ի\u{055E}", shift: .once) == "Ի\u{055E}")
        #expect(TouchLayout.text(for: "ի\u{055E}", shift: .locked) == "Ի\u{055E}")
    }

    @Test func heldKeysAreOnTheKeyboard() {
        let keys = Set((layout.letters + layout.numbers + layout.symbols).flatMap { $0 })
        for (key, extra) in layout.more {
            #expect(keys.contains(key), "\(key) is not a key")
            // One row holds four. Only the full stop has two rows of five.
            #expect(!extra.isEmpty && extra.count <= (key == "։" ? 10 : 4), "\(key) offers \(extra.count)")
            #expect(!extra.contains(key) && Set(extra).count == extra.count, "\(key) repeats itself")
        }
    }

    @Test(arguments: [TouchLayout.easternPhonetic, .typewriter])
    func theTopRowOffersTheDigits(layout: TouchLayout) {
        let top = layout.letters[0]
        #expect(top.map { layout.held($0, onLetters: true).first } == ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"])
        for key in top {
            // Its marks, if it has any, come after the digit, and all fit one row.
            #expect(Array(layout.held(key, onLetters: true).dropFirst()) == layout.more[key] ?? [])
            #expect(layout.held(key, onLetters: true).count <= 4)
            // The same sign on the number page is not a digit.
            #expect(layout.held(key, onLetters: false) == layout.more[key] ?? [])
        }
        for key in layout.letters.dropFirst().joined() { #expect(layout.digit(for: key) == nil) }
    }

    @Test(arguments: [TouchLayout.easternPhonetic, .typewriter])
    func theFullStopOffersTheOtherSigns(layout: TouchLayout) {
        // It is on the letter page, so no sign is more than a hold away.
        #expect(layout.letters.joined().contains("։") || layout.numbers.joined().contains("։"))
        let signs = layout.more["։"] ?? []
        // The Armenian signs fill the first row, the one nearest the finger.
        #expect(Array(signs.prefix(5)) == ["\u{055D}", "\u{2024}", "\u{055E}", "\u{055C}", "\u{055B}"])
        #expect(Set(signs.dropFirst(5)) == [".", "?", "!", "…", ":"])
    }

    @Test func aHeldVowelKeepsItsWordTogether() {
        // The letter and its mark arrive as two keys.
        tap("ի\u{055E}նչ ")
        #expect(field.text == "ի\u{055E}նչ ")
    }

    @Test func typewriterHasEveryLetterOnce() {
        let rows = TouchLayout.typewriter.letters
        let letters = rows.flatMap { $0 }.filter { $0.allSatisfy(ArmenianText.isLetter) }
        #expect(letters.count == 39)
        #expect(Set(letters) == Set(layout.letters.flatMap { $0 }))
        #expect(rows.map(\.count) == [10, 12, 11, 10])
        #expect(rows[1].joined() == "ճփբսմուկըթծց")
        #expect(rows[2].joined() == "ջվգեանիտհպր")
        #expect(rows[3].joined() == "ժդչյզլքխշռ")
    }

    @Test func typewriterKeysTouchOtherLetters() {
        func touch(_ a: String, _ b: String, on layout: TouchLayout) -> Bool {
            let pair = (ArmenianText.encode(a)![0], ArmenianText.encode(b)![0])
            return layout.neighbouringLetters().contains { $0 == pair }
        }
        #expect(touch("ա", "ե", on: .typewriter))
        #expect(touch("ա", "մ", on: .typewriter) && touch("ա", "ո", on: .typewriter)) // the two above it
        #expect(!touch("ա", "ս", on: .typewriter))
        #expect(touch("ա", "ս", on: .easternPhonetic))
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

    // MARK: Two spaces

    @Test func twoSpacesEndTheSentence() {
        tap("բարև ")
        #expect(session.endSentence(in: field))
        #expect(field.text == "բարև։ ")
        // Delete takes the space back and nothing more.
        delete()
        #expect(field.text == "բարև։")
    }

    @Test func twoSpacesKeepACorrection() {
        tap("բարեվ ")
        #expect(session.endSentence(in: field))
        #expect(field.text == "բարև։ ")
    }

    @Test func aFullStopNeedsAWordBeforeIt() {
        #expect(!session.endSentence(in: field))
        tap("այո, ")
        #expect(!session.endSentence(in: field))
        tap(" ")
        #expect(!session.endSentence(in: field))
        #expect(field.text == "այո,  ")
    }

    // MARK: Deleting a word

    @Test func deleteSlidSidewaysTakesAWord() {
        tap("բարև ձեզ")
        #expect(session.deleteWord(in: field))
        #expect(field.text == "բարև ")
        // The space after a word goes with it.
        #expect(session.deleteWord(in: field))
        #expect(field.text == "")
        #expect(!session.deleteWord(in: field))
    }

    @Test func aDeletedWordTakesItsSignsAlong() {
        tap("այո, իհարկե։ ")
        #expect(session.deleteWord(in: field))
        #expect(field.text == "այո, ")
        #expect(session.deleteWord(in: field))
        #expect(field.text == "")
    }

    @Test func deletingAWordStopsAtTheLine() {
        tap("մեկ")
        session.endLine()
        field.insert("\n")
        tap("երկու")
        #expect(session.deleteWord(in: field))
        #expect(field.text == "մեկ\n")
        // The line break goes alone, and the word above it stays.
        #expect(session.deleteWord(in: field))
        #expect(field.text == "մեկ")
    }

    @Test func typingGoesOnAfterADeletedWord() {
        tap("ես գնում եմ")
        #expect(session.deleteWord(in: field))
        tap("ենք ")
        #expect(field.text == "ես գնում ենք ")
        // What is left of a half-deleted word is still a word.
        #expect(session.deleteWord(in: field))
        #expect(field.text == "ես գնում ")
        for _ in 0..<4 { delete() } // the space, then ո ւ մ
        #expect(field.text == "ես գն")
        tap("ացի ")
        #expect(field.text == "ես գնացի ")
    }

    // MARK: Swiping

    /// The keys as an iPhone 17 draws them.
    private var keys: [SwipeKey] { layout.letterKeys(width: 390, rowHeight: 44) }

    /// The line a finger draws for a word: from key to key, never quite straight.
    private func line(for word: String, wobble: Double = 0) -> [SwipePoint] {
        let stops = word.map { letter in keys.first { $0.letter == letter }!.middle }
        var points: [SwipePoint] = []
        for (from, to) in zip(stops, stops.dropFirst()) {
            for step in 0..<12 {
                let part = Double(step) / 12, turn = Double(points.count) * 0.9
                points.append(SwipePoint(x: from.x + (to.x - from.x) * part + wobble * sin(turn),
                                         y: from.y + (to.y - from.y) * part + wobble * cos(turn)))
            }
        }
        return points + [stops.last!]
    }

    @Test(arguments: ["այսօր", "բարև", "ինչպես", "հայերեն", "շնորհակալություն", "գնում", "լավ"])
    func aLineOverTheKeysFindsItsWord(word: String) {
        #expect(touchSpeller.words(swiped: line(for: word), over: keys).first == word)
    }

    @Test(arguments: ["այսօր", "ինչպես", "շնորհակալություն"])
    func aShakyLineStillFindsItsWord(word: String) {
        #expect(touchSpeller.words(swiped: line(for: word, wobble: 9), over: keys).first == word)
    }

    @Test func aTapIsNotASwipe() {
        let key = keys[12].middle
        #expect(touchSpeller.words(swiped: [key, SwipePoint(x: key.x + 6, y: key.y + 3)], over: keys) == [])
        #expect(!session.swipe([key, key], over: keys, in: field))
        #expect(field.text == "")
    }

    @Test func aSwipeWritesTheWordAndASpace() {
        #expect(session.swipe(line(for: "այսօր"), over: keys, shift: .once, in: field))
        #expect(field.text == "Այսօր ")
        #expect(session.swipe(line(for: "լավ"), over: keys, in: field))
        #expect(field.text == "Այսօր լավ ")
    }

    @Test func aSwipeAfterTappedLettersStartsANewWord() {
        tap("ես")
        #expect(session.swipe(line(for: "գնում"), over: keys, in: field))
        #expect(field.text == "ես գնում ")
        tap("եմ")
        #expect(field.text == "ես գնում եմ")
    }

    @Test func deleteTakesBackASwipedWord() {
        tap("ես ")
        #expect(session.swipe(line(for: "գնում"), over: keys, in: field))
        delete()
        #expect(field.text == "ես ")
        // Only right after the swipe. Later, Delete takes one letter as always.
        #expect(session.swipe(line(for: "գնում"), over: keys, in: field))
        tap("եմ")
        delete()
        #expect(field.text == "ես գնում ե")
    }

    @Test func theOtherGuessesTakeTheSwipedWordsPlace() throws {
        #expect(session.swipe(line(for: "գնում"), over: keys, in: field))
        let other = try #require(session.suggestions.first?.text)
        #expect(other != "գնում")
        session.choose(0, in: field)
        #expect(field.text == other + " ")
        // The word it replaced is offered in its place.
        #expect(session.suggestions.first?.text == "գնում")
        session.choose(0, in: field)
        #expect(field.text == "գնում ")
    }
}
