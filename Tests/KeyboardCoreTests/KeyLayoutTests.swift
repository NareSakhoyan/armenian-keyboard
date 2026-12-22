import Testing
@testable import KeyboardCore

private let layout = KeyLayout.easternPhonetic
private let digitKeys: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25, 29]

@Suite struct KeyLayoutTests {
    @Test func everyArmenianLetterHasItsOwnKey() {
        let alphabet = "աբգդեզէըթժիլխծկհձղճմյնշոչպջռսվտրցւփքօֆև".map(String.init)
        #expect(alphabet.count == 39)
        let typed = Set(layout.keys.values.map(\.base))
        for letter in alphabet { #expect(typed.contains(letter), "missing \(letter)") }
    }

    @Test func everyCapitalIsOnShift() {
        for key in layout.keys.values where key.caps != nil && key.base != "և" {
            #expect(key.shift == key.base.uppercased())
            #expect(key.caps == key.shift)
        }
    }

    @Test func rraIsOnTheRKeyAsOnWindows() {
        #expect(layout.text(for: 15) == "ռ")
        #expect(layout.text(for: 28) == "ր")
    }

    @Test func reOnRMovesOnlyTheTwoLetters() {
        let moved = KeyLayout.reOnR
        #expect(moved.text(for: 15) == "ր")
        #expect(moved.text(for: 15, modifiers: .shift) == "Ր")
        #expect(moved.text(for: 28) == "ռ")
        #expect(moved.text(for: 28, modifiers: .capsLock) == "Ռ")
        #expect(moved.text(for: 28, modifiers: .option) == "8")
        #expect(moved.text(for: 28, modifiers: [.option, .shift]) == "*")
        #expect(moved.text(for: 28, digitLock: true) == "8")
        for (code, key) in layout.keys where code != 15 && code != 28 { #expect(moved.keys[code] == key) }
    }

    @Test func slipsOfTheFingerFollowTheLayout() {
        func touch(_ layout: KeyLayout, _ a: String, _ b: String) -> Bool {
            let pair = (ArmenianText.encode(a)![0], ArmenianText.encode(b)![0])
            return layout.neighbouringLetters().contains { $0 == pair }
        }
        #expect(touch(layout, "ռ", "ե"))
        #expect(!touch(layout, "ր", "ե"))
        #expect(touch(.reOnR, "ր", "ե"))
        #expect(!touch(.reOnR, "ռ", "ե"))
    }

    @Test func optionTypesDigitsAndSymbols() {
        #expect(digitKeys.map { layout.text(for: $0, modifiers: .option)! }.joined() == "1234567890")
        #expect(digitKeys.map { layout.text(for: $0, modifiers: [.option, .shift])! }.joined() == "!@#$%^&*()")
    }

    @Test func digitLockSwapsOnlyTheDigitKeys() {
        #expect(digitKeys.map { layout.text(for: $0, digitLock: true)! }.joined() == "1234567890")
        #expect(layout.text(for: 19, modifiers: .option, digitLock: true) == "թ")
        #expect(layout.text(for: 24, digitLock: true) == "ժ")
        #expect(layout.text(for: 0, digitLock: true) == "ա")
    }

    @Test func capsLockAffectsLettersOnly() {
        #expect(layout.text(for: 0, modifiers: .capsLock) == "Ա")
        #expect(layout.text(for: 26, modifiers: .capsLock) == "ԵՎ")
        #expect(layout.text(for: 43, modifiers: .capsLock) == ",")
        #expect(layout.text(for: 19, modifiers: [.option, .capsLock]) == "2")
    }

    @Test func armenianPunctuation() {
        #expect(layout.text(for: 41, modifiers: .shift) == "։")
        #expect(layout.text(for: 44, modifiers: .shift) == "՞")
        #expect(layout.text(for: 26, modifiers: .shift) == "֏")
        #expect(layout.text(for: 43, modifiers: .shift) == "«")
        #expect(layout.text(for: 47, modifiers: .shift) == "»")
    }
}
