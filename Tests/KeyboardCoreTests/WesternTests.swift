import Foundation
import Testing
@testable import KeyboardCore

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
private let keys = TouchLayout.easternPhonetic.speaking(.western)
private let western: Speller = {
    let speller = Speller(resources: resources, dialect: .western)!
    speller.use(keys)
    return speller
}()

/// Western Armenian, written in the classical spelling.
@Suite(.serialized) struct WesternTests {
    private let field = Field()
    private let session = TypingSession()

    init() {
        western.setPersonalWords([])
        western.phrases = PhraseMemory()
        session.speller = western
    }

    private func tap(_ text: String) {
        for key in text.map(String.init) { session.type(key, in: field) }
    }

    // MARK: Spelling

    @Test(arguments: ["մէջ", "աւելի", "գոյութիւն", "հայերէն", "վրայ", "բարեւ", "եւ", "Եւ", "կայուն", "կը", "մը"])
    func theClassicalSpellingIsKnown(word: String) {
        #expect(western.isKnown(word))
    }

    @Test(arguments: ["մեջ", "ավելի", "գոյություն", "հայերեն", "և", "արև", "եվ"])
    func theReformedSpellingIsNot(word: String) {
        #expect(!western.isKnown(word))
    }

    @Test(arguments: [
        ("ավելի", "աւելի"), ("Ավելի", "Աւելի"), ("գոյություն", "գոյութիւն"), ("մշակույթ", "մշակոյթ"),
        ("սենյակ", "սենեակ"), ("արև", "արեւ"), ("և", "եւ"), ("եվ", "եւ"), ("մեջ", "մէջ"), ("հայերեն", "հայերէն"),
    ])
    func theReformedSpellingIsFixed(typed: String, wanted: String) {
        let fix = western.corrections(for: typed).first
        #expect(fix?.text == wanted)
        #expect(fix?.isConfident == true)
    }

    @Test func onlyTheReformedPartOfAWordChanges() {
        // The first յու of գոյություն belongs to the classical spelling too.
        #expect(Dialect.classicalGuesses(for: "գոյություն").contains("գոյութիւն"))
        #expect(Dialect.classicalGuesses(for: "մէջ") == [])
    }

    @Test func lettersThatSoundAlikeInWesternArmenianAreForgiven() {
        // բ and փ are one sound, as are դ and թ.
        #expect(western.corrections(for: "փարեւ").first?.text == "բարեւ")
        #expect(western.corrections(for: "դուականին").first?.text == "թուականին")
    }

    @Test func wordsAreCompletedInTheClassicalSpelling() {
        #expect(western.completions(for: "գոյութ").first == "գոյութիւն")
        #expect(western.completions(for: "հայերէ").contains("հայերէն"))
        #expect(!western.completions(for: "ավ").contains { $0.hasPrefix("ավ") })
    }

    @Test func aWordFollowsFromTheOneBefore() {
        var context = WordContext.unknown
        context.add("միացեալ")
        // Միացեալ Նահանգներ: the United States.
        #expect(western.completions(for: "ն", in: context).first?.lowercased().hasPrefix("նահանգ") == true)
        #expect(western.completions(for: "ն").isEmpty)
    }

    @Test func easternArmenianKeepsItsOwnSpelling() {
        let eastern = Speller(resources: resources)!
        #expect(eastern.dialect == .eastern)
        #expect(eastern.isKnown("ավելի"))
        #expect(!eastern.isKnown("աւելի"))
        #expect(eastern.corrections(for: "եւ").first?.text == "և")
    }

    // MARK: Keys

    @Test func theYevKeyTypesTwoLetters() {
        for layout in [TouchLayout.easternPhonetic, .typewriter] {
            let letters = layout.speaking(.western).letters.flatMap { $0 }
            #expect(!letters.contains("և"))
            #expect(letters.filter { $0 == "եւ" }.count == 1)
            #expect(layout.speaking(.eastern).letters == layout.letters)
        }
        #expect(keys.digit(for: "եւ") == "6")
        #expect(TouchLayout.text(for: "եւ", shift: .once) == "Եւ")
        #expect(TouchLayout.text(for: "եւ", shift: .locked) == "ԵՒ")
    }

    @Test func theMacYevKeyTypesTwoLetters() {
        let layout = KeyLayout.easternPhonetic.speaking(.western)
        #expect(layout.text(for: 26) == "եւ")
        #expect(layout.text(for: 26, modifiers: .capsLock) == "ԵՒ")
        #expect(layout.text(for: 26, modifiers: .shift) == "֏")
        #expect(layout.text(for: 26, modifiers: .option) == "7")
        #expect(layout.text(for: 0) == "ա")
        #expect(KeyLayout.easternPhonetic.speaking(.eastern).text(for: 26) == "և")
    }

    // MARK: Typing

    @Test func theYevKeyStaysInsideItsWord() {
        for key in ["ա", "ր", "եւ", " "] { session.type(key, in: field) }
        #expect(field.text == "արեւ ")
    }

    @Test func spaceFixesTheReformedSpelling() {
        tap("ավելի ")
        #expect(field.text == "աւելի ")
        tap("գոյություն ")
        #expect(field.text == "աւելի գոյութիւն ")
    }

    @Test func correctWordsAreLeftAlone() {
        tap("Բարեւ, ինչպէս ես։ Հայերէն կը խօսիմ ")
        #expect(field.text == "Բարեւ, ինչպէս ես։ Հայերէն կը խօսիմ ")
    }

    @Test func aSwipeWritesAWesternWord() {
        let places = keys.letterKeys(width: 390, rowHeight: 44)
        let middles = Dictionary(places.map { ($0.letter, $0.middle) }, uniquingKeysWith: { first, _ in first })
        func line(for word: String) -> [SwipePoint] {
            let stops = word.compactMap { middles[$0] }
            var points: [SwipePoint] = []
            for (from, to) in zip(stops, stops.dropFirst()) {
                for step in 0..<12 {
                    let part = Double(step) / 12
                    points.append(SwipePoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part))
                }
            }
            return points + stops.suffix(1)
        }
        #expect(session.swipe(line(for: "հայերէն"), over: places, in: field))
        #expect(field.text == "հայերէն ")
        #expect(session.swipe(line(for: "բարեւ"), over: places, in: field))
        #expect(field.text == "հայերէն բարեւ ")
        // The «եւ» key, which stands as և among the swipe keys, does for both letters.
        #expect(session.swipe(line(for: "բարև"), over: places, in: field))
        #expect(field.text == "հայերէն բարեւ բարեւ ")
        #expect(session.swipe(line(for: "ևրոպա"), over: places, in: field))
        #expect(field.text == "հայերէն բարեւ բարեւ Եւրոպա ")
    }
}
