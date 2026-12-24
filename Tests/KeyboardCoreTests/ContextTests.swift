import Foundation
import Testing
@testable import KeyboardCore

private let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Resources")

@Suite(.serialized) struct ContextTests {
    private let speller = Speller(resources: resources)!

    private func after(_ text: String) -> WordContext {
        WordContext(before: text, isWholeText: true, sentenceEndings: "։:\n")
    }

    // MARK: Reading the context

    @Test func readsTheLastTwoWordsOfTheSentence() {
        #expect(after("").words == [])
        #expect(after("").startsSentence)
        #expect(after("Ես գնում եմ ").words == ["գնում", "եմ"])
        #expect(after("Ես գնում եմ ").startsSentence == false)
        #expect(after("Լավ։ Մեծ, ").words == ["մեծ"])
        #expect(after("Լավ։ Մեծ, ").startsSentence)
        #expect(after("Ինչպե՞ս ես ").words == ["ինչպես", "ես"])
    }

    @Test func ignoresAWordThatMayBeCutOff() {
        let context = WordContext(before: "տուն մեծ ", isWholeText: false, sentenceEndings: "։")
        #expect(context.words == ["մեծ"])
        #expect(context.startsSentence == false)
    }

    // MARK: Word connections

    @Test func suggestsWordsThatFitTheOnesBefore() {
        #expect(speller.completions(for: "նշ", in: after("շատ մեծ ")).first?.hasPrefix("նշանակ") == true)
        #expect(speller.completions(for: "հա", in: after("Հայաստանի ")).first?.lowercased().hasPrefix("հանրապետ") == true)
        #expect(speller.completions(for: "հա", in: after("Հայաստանի ")) != speller.completions(for: "հա"))
    }

    // MARK: Simplest first

    @Test func offersAWordOneLetterAway() {
        #expect(speller.completions(for: "այսօ").first == "այսօր")
        #expect(speller.completions(for: "գնու").first == "գնում")
    }

    @Test func aWordComesBeforeItsLongerForms() {
        #expect(speller.completions(for: "այսօ") == ["այսօր", "այսօրվա", "այսօրվանից"])
        // քաղաքական and քաղաքի are a little commoner than քաղաք, Երևանի than Երևան.
        #expect(speller.completions(for: "քաղ") == ["քաղաք", "քաղաքական", "քաղաքի"])
        #expect(speller.completions(for: "Երև").first == "Երևան")
    }

    @Test func aRareShortFormStaysBehind() {
        // այսօրվան is a hundred times rarer than այսօրվանից.
        #expect(!speller.completions(for: "այսօ").contains("այսօրվան"))
    }

    @Test func aBarWithRoomOffersLongerWordsAfterACommonOne() {
        #expect(speller.completions(for: "այս") == [])
        speller.longerWordMargin = 110
        #expect(speller.completions(for: "այս") == ["այստեղ", "այսպես", "այսօր"])
        // Nothing that starts with էլ comes close to էլ itself.
        #expect(speller.completions(for: "էլ") == [])
    }

    @Test func oneLetterNeedsAClearContext() {
        #expect(speller.completions(for: "հ") == [])
        #expect(speller.completions(for: "հ", in: after("Հայաստանի ")).first?.lowercased() == "հանրապետության")
    }

    @Test func rejectsFilesMadeForOtherWords() {
        let file = resources.appendingPathComponent("connections.bin")
        #expect(WordConnections(contentsOf: file, wordCount: 5) == nil)
        #expect(WordConnections(contentsOf: resources.appendingPathComponent("forms.dawg"), wordCount: 5) == nil)
    }

    // MARK: Learning

    @Test func learnsWhatTheUserTypesTwice() {
        let context = after("բարև ")
        let usual = speller.completions(for: "ախ", in: context).first
        #expect(usual != "ախպեր")
        #expect(speller.learnPhrase("ախպեր", after: context) == false)
        #expect(speller.completions(for: "ախ", in: context).first == usual)
        #expect(speller.learnPhrase("ախպեր", after: context))
        #expect(speller.completions(for: "ախ", in: context).first == "ախպեր")
        #expect(speller.completions(for: "ախ", in: after("մեծ ")).first != "ախպեր")
    }

    @Test func neverLearnsMisspellings() {
        for _ in 0..<5 { _ = speller.learnPhrase("շնորհակալւթյուն", after: after("շատ ")) }
        #expect(speller.phrases.isEmpty)
    }

    @Test func savesOnlyWhatWasRepeated() {
        var memory = PhraseMemory()
        memory.add("ջան", after: after("բարև "))
        #expect(memory.text == "")
        memory.add("ջան", after: after("բարև "))
        #expect(memory.text == "բարև\tջան\t2\n")
        #expect(PhraseMemory(text: "# note\n" + memory.text + "broken line\n").followers(of: after("բարև ")) == ["ջան": 0.4])
    }

    @Test func memoryStaysSmall() {
        var memory = PhraseMemory()
        memory.add("ջան", after: after("բարև ")); memory.add("ջան", after: after("բարև "))
        for i in 0..<25_000 { memory.add("w\(i)", after: after("բարև ")) }
        #expect(memory.size <= 20_000)
        #expect(memory.followers(of: after("բարև ")).isEmpty) // too old and rare by now
    }
}
