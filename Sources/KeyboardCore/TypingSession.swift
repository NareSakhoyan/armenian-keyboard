/// The text field being typed into.
public protocol TextTarget {
    func insert(_ text: String)
    /// Swaps `old`, which must sit right before the caret, for `new`.
    /// Returns false, changing nothing, if the app can't confirm it is there.
    func replace(_ old: String, with new: String) -> Bool
    /// Some text before the caret, or nil if the app doesn't share it.
    func textBeforeCaret() -> String?
    func isLetterAfterCaret() -> Bool
}

public struct Suggestion: Equatable, Sendable {
    public var text: String
    /// Space will apply this one by itself.
    public var isAutomatic = false
}

/// Turns key presses into text, suggestions and corrections.
/// Letters go straight into the app. The session only remembers the current word.
public final class TypingSession {
    public var suggestsWords = true
    public var correctsWords = true
    /// Set once the dictionary has loaded. Typing works without it.
    public var speller: Speller?
    /// Called when the user undoes a correction, with the word they wanted.
    public var onLearn: ((String) -> Void)?

    /// Remembers which words the user types together.
    public var learnsPhrases = true
    /// Called when there are new phrases worth saving.
    public var onLearnPhrase: (() -> Void)?

    /// Worked out when first read, so typing never waits for the dictionary.
    public var suggestions: [Suggestion] {
        if let swiped { return swiped.others.map { Suggestion(text: $0) } }
        if areSuggestionsStale { findSuggestions() }
        return foundSuggestions
    }
    public private(set) var selectedIndex: Int?
    /// False when there is certainly nothing to suggest, without looking.
    public var isInWord: Bool { !word.isEmpty && !isDismissed }

    /// The letters of the current word, up to the caret.
    public private(set) var word = ""

    /// The rest of the first suggestion, if it only adds letters to the word.
    /// Nil when a correction is coming, because that changes typed letters.
    public var inlineCompletion: String? {
        guard selectedIndex == nil, let first = suggestions.first, !suggestions.contains(where: \.isAutomatic),
              first.text.count > word.count, first.text.lowercased().hasPrefix(word.lowercased()) else { return nil }
        return String(first.text.dropFirst(word.count))
    }

    /// Which letter each key types.
    public var layout: KeyLayout
    /// False when the caret is in the middle of a word.
    private var isAtWordEnd = true
    /// The caret may have moved, so `word` must be read from the app again.
    private var needsContext = true
    private var isDismissed = false
    private var foundSuggestions: [Suggestion] = []
    private var areSuggestionsStale = false
    /// The next (or current) word begins a sentence.
    private var startsSentence = false
    /// The words before the current one.
    private var context = WordContext.unknown
    /// The last finished word. Learned once the user goes on without undoing it.
    private var finished: (word: String, context: WordContext)?

    private typealias Change = (typed: String, corrected: String, ending: String)
    private var lastCorrection: Change?
    /// A correction the app couldn't confirm yet, and what was typed after it.
    private var waiting: (change: Change, typedSince: String)?
    /// The word a swipe just wrote, the other words it may have meant, and what
    /// came before it. Gone with the next key.
    private var swiped: (text: String, others: [String], context: WordContext)?

    private enum KeyCode {
        static let `return`: UInt16 = 36, enter: UInt16 = 76, tab: UInt16 = 48, space: UInt16 = 49
        static let delete: UInt16 = 51, escape: UInt16 = 53, down: UInt16 = 125, up: UInt16 = 126
    }

    /// Characters after which a finished word may be corrected.
    private static let wordEndings: Set<String> = [" ", ",", "։", "․", ".", ":", ";", "՝", "!", "?", ")", "»", "\""]

    public init(layout: KeyLayout = .easternPhonetic) {
        self.layout = layout
    }

    /// Call when the caret may have moved without a key press.
    public func caretMoved() {
        swiped = nil
        learnFinishedWord()
        word = "" // it may be only part of a word
        endWord()
        context = .unknown
        needsContext = true
        lastCorrection = nil
        waiting = nil
    }

    public var isCorrectionWaiting: Bool { waiting != nil }

    /// Some apps report their text a moment late when typing is fast. Call this
    /// shortly after a key press to finish a correction that had to wait.
    /// Returns false when nothing is waiting any more.
    public func finishWaitingCorrection(in target: some TextTarget, isLastTry: Bool = false) -> Bool {
        guard let (change, typedSince) = waiting else { return false }
        let after = change.ending + typedSince
        if target.replace(change.typed + after, with: change.corrected + after) {
            waiting = nil
            if typedSince.isEmpty { lastCorrection = change }
        } else if isLastTry {
            waiting = nil
        }
        return waiting != nil
    }

    /// Returns true if the key was used up, false if the app should get it too.
    public func press(
        _ keyCode: UInt16,
        modifiers: KeyModifiers = [],
        digitLock: Bool = false,
        in target: some TextTarget
    ) -> Bool {
        let undo = lastCorrection
        lastCorrection = nil
        swiped = nil
        if keyCode == KeyCode.delete { if undo == nil { finished = nil } } else { learnFinishedWord() }

        if keyCode == KeyCode.delete { return delete(undo: undo, modifiers: modifiers, in: target) }
        if modifiers.isDisjoint(with: [.option, .shift]), let used = chooseSuggestion(keyCode, in: target) { return used }
        if keyCode == KeyCode.space, !modifiers.contains(.option) {
            if let used = correctWord(ending: " ", in: target) { return used }
            endWord(with: " ")
            return false
        }

        guard let text = layout.text(for: keyCode, modifiers: modifiers, digitLock: digitLock) else {
            if keyCode == KeyCode.return || keyCode == KeyCode.enter {
                endWord() // a message often ends without a space
            }
            caretMoved()
            return false
        }
        return insert(text, in: target)
    }

    // MARK: Keyboards that draw their own keys

    /// Types what an on-screen key shows: letters, a mark, punctuation or a space.
    public func type(_ text: String, in target: some TextTarget) {
        lastCorrection = nil
        swiped = nil
        learnFinishedWord()
        guard text == " " else { _ = insert(text, in: target); return }
        switch correctWord(ending: " ", in: target) {
        case true?: return
        case false?: break
        case nil: endWord(with: " ")
        }
        target.insert(" ")
    }

    /// Returns true if it undid a correction. Otherwise the keyboard deletes one
    /// character itself.
    public func deleteBackward(in target: some TextTarget) -> Bool {
        if let swiped {
            // A swiped word goes as it came: all at once.
            self.swiped = nil
            lastCorrection = nil
            if target.replace(swiped.text + " ", with: "") {
                finished = nil
                caretMoved()
                return true
            }
        }
        let undo = lastCorrection
        lastCorrection = nil
        if undo == nil { finished = nil }
        return delete(undo: undo, modifiers: [], in: target)
    }

    /// Delete slid sideways: what is left of the word before the caret goes, with
    /// the spaces and signs after it. Returns false, deleting nothing, when the
    /// app shares no text to find the word in.
    public func deleteWord(in target: some TextTarget) -> Bool {
        lastCorrection = nil
        swiped = nil
        finished = nil // a word that is being taken out is not one to learn
        guard let before = target.textBeforeCaret() else { return false }
        let length = Self.lastWordLength(in: before)
        guard length > 0, target.replace(String(before.suffix(length)), with: "") else { return false }
        caretMoved()
        return true
    }

    /// How many characters at the end of a text make its last word: the spaces and
    /// signs that follow it, then its letters. A line break goes alone.
    static func lastWordLength(in text: String) -> Int {
        if text.last?.isNewline == true { return 1 }
        func isInWord(_ character: Character) -> Bool {
            character.isLetter || character.isNumber || ArmenianText.innerMarks.contains(character)
        }
        let signs = text.reversed().prefix { !isInWord($0) && !$0.isNewline }.count
        return signs + text.dropLast(signs).reversed().prefix(while: isInWord).count
    }

    /// A tap on a suggestion: the word goes in, followed by a space. After a
    /// swipe, the suggestion takes the swiped word's place.
    public func choose(_ index: Int, in target: some TextTarget) {
        lastCorrection = nil
        if let swiped {
            guard swiped.others.indices.contains(index) else { return }
            let other = swiped.others[index]
            guard target.replace(swiped.text + " ", with: other + " ") else { return }
            var others = swiped.others
            others[index] = swiped.text // so a second tap can bring it back
            self.swiped = (other, others, swiped.context)
            context = swiped.context
            finished = (other, swiped.context)
            addToContext(other, ending: " ")
            return
        }
        guard suggestions.indices.contains(index) else { return }
        accept(index, in: target)
        target.insert(" ")
        endWord(with: " ")
    }

    /// Writes the word a finger drew by sliding over the keys, with a space after
    /// it, and offers the other words the line may have meant as suggestions.
    /// Returns false, typing nothing, when no word fits the line.
    public func swipe(_ line: [SwipePoint], over keys: [SwipeKey], shift: TouchLayout.Shift = .off,
                      in target: some TextTarget) -> Bool {
        lastCorrection = nil
        swiped = nil
        learnFinishedWord()
        guard let speller else { return false }
        if needsContext { readContext(from: target) }
        var before = context
        if !word.isEmpty { before.add(word) }
        let found = speller.words(swiped: line, over: keys, in: before).map { TouchLayout.text(for: $0, shift: shift) }
        guard let first = found.first else { return false }

        _ = finishWaitingCorrection(in: target, isLastTry: true)
        // A swipe starts a new word, whatever stands before it.
        var gap = ""
        if !word.isEmpty {
            endWord(with: " ")
            gap = " "
        } else if let last = target.textBeforeCaret()?.last, !last.isWhitespace, !"«(\"\u{058A}-/".contains(last) {
            gap = " "
        }
        target.insert(gap + first + " ")
        let here = context
        word = first
        endWord(with: " ")
        swiped = (first, Array(found.dropFirst()), here)
        return true
    }

    /// A second space right after a word: the first becomes «։», as two spaces
    /// make a full stop on the system keyboard. Returns false, changing nothing,
    /// when the caret isn't one space after a word.
    public func endSentence(in target: some TextTarget) -> Bool {
        guard let before = target.textBeforeCaret(), before.last == " ", let last = before.dropLast().last,
              !last.isWhitespace, !Self.neverBeforeAStop.contains(last) else { return false }
        _ = finishWaitingCorrection(in: target, isLastTry: true)
        guard target.replace(" ", with: "։ ") else { return false }
        swiped = nil
        lastCorrection = nil // Delete now takes the space back, not the correction
        startsSentence = true
        context = .sentenceStart
        return true
    }

    /// Punctuation and opening signs. A full stop after one of these is a mistake.
    private static let neverBeforeAStop: Set<Character> = [
        "։", ":", ".", "․", ",", ";", "՝", "!", "?", "…", "-", "–", "—", "\u{058A}", "(", "«", "/",
    ]

    /// Call when Return is tapped. The keyboard adds the line break itself.
    public func endLine() {
        lastCorrection = nil
        learnFinishedWord()
        endWord() // a message often ends without a space
        caretMoved()
    }

    // MARK: Typing

    /// Types letters, a mark or punctuation. Always uses the key up.
    private func insert(_ text: String, in target: some TextTarget) -> Bool {
        let isLetter = text.allSatisfy(ArmenianText.isLetter)
        if isLetter || text.count == 1 && ArmenianText.innerMarks.contains(Character(text)) {
            if needsContext { readContext(from: target) }
            target.insert(text)
            waiting?.typedSince += text
            if isLetter || !word.isEmpty { word += text }
            updateSuggestions()
            return true
        }

        if Self.wordEndings.contains(text), let used = correctWord(ending: text, in: target) { return used }
        endWord(with: text)
        target.insert(text)
        return true
    }

    // MARK: Choosing suggestions

    /// Returns nil if the key has nothing to do with the suggestion list.
    private func chooseSuggestion(_ keyCode: UInt16, in target: some TextTarget) -> Bool? {
        let listKeys = [KeyCode.tab, KeyCode.down, KeyCode.up, KeyCode.escape, KeyCode.return, KeyCode.enter, KeyCode.space]
        guard listKeys.contains(keyCode), isInWord else { return nil }
        // These only matter once something is selected.
        if selectedIndex == nil, ![KeyCode.tab, KeyCode.down, KeyCode.escape].contains(keyCode) { return nil }
        guard !suggestions.isEmpty else { return nil }
        switch keyCode {
        case KeyCode.tab:
            accept(selectedIndex ?? 0, in: target)
            return true
        case KeyCode.down:
            selectedIndex = min((selectedIndex ?? -1) + 1, suggestions.count - 1)
            return true
        case KeyCode.up:
            guard let index = selectedIndex else { return nil }
            selectedIndex = index > 0 ? index - 1 : nil
            return true
        case KeyCode.escape:
            isDismissed = true
            clearSuggestions()
            return true
        case KeyCode.return, KeyCode.enter:
            guard let index = selectedIndex else { return nil }
            accept(index, in: target)
            return true
        case KeyCode.space:
            guard let index = selectedIndex else { return nil }
            accept(index, in: target)
            target.insert(" ")
            endWord(with: " ")
            return true
        default:
            return nil
        }
    }

    private func accept(_ index: Int, in target: some TextTarget) {
        let text = suggestions[index].text
        waiting = nil
        if text.hasPrefix(word) {
            target.insert(String(text.dropFirst(word.count)))
            word = text
        } else if target.replace(word, with: text) {
            word = text
        } else if text.lowercased().hasPrefix(word.lowercased()) {
            // Can't capitalise the name here, but can still finish it.
            let rest = String(text.dropFirst(word.count))
            target.insert(rest)
            word += rest
        }
        clearSuggestions()
    }

    // MARK: Words

    private func delete(
        undo: Change?,
        modifiers: KeyModifiers,
        in target: some TextTarget
    ) -> Bool {
        waiting = nil
        if let undo, modifiers.isDisjoint(with: [.option, .shift]),
           target.replace(undo.corrected + undo.ending, with: undo.typed + undo.ending) {
            speller?.learn(undo.typed)
            onLearn?(undo.typed)
            if let finished {
                self.finished = (undo.typed, finished.context)
                context = finished.context
                addToContext(undo.typed, ending: undo.ending)
            }
            return true
        }
        if word.isEmpty || modifiers.contains(.option) {
            caretMoved()
        } else {
            word.unicodeScalars.removeLast()
            updateSuggestions()
            if word.isEmpty { needsContext = true }
        }
        return false
    }

    /// Returns nil if there is nothing to correct. Otherwise the word is done and
    /// the result says whether the key was used up.
    private func correctWord(ending: String, in target: some TextTarget) -> Bool? {
        guard canCorrect, !needsContext, let correction = speller?.corrections(for: word, in: context).first,
              correction.isConfident else { return nil }
        _ = finishWaitingCorrection(in: target)
        let change: Change = (word, correction.text, ending)
        guard target.replace(word, with: correction.text + ending) else {
            word = correction.text
            endWord(with: ending)
            waiting = (change, "")
            if ending == " " { return false } // the app types it
            target.insert(ending)
            return true
        }
        waiting = nil
        word = correction.text
        endWord(with: ending)
        lastCorrection = change
        return true
    }

    /// A capital in mid-sentence is probably a name we don't know.
    private var canCorrect: Bool {
        correctsWords && !isDismissed && isAtWordEnd && (startsSentence || word.first?.isUppercase == false)
    }

    private func readContext(from target: some TextTarget) {
        needsContext = false
        let shared = target.textBeforeCaret(), before = shared ?? ""
        word = String(before.reversed().prefix { ArmenianText.isLetter($0) || ArmenianText.innerMarks.contains($0) }.reversed())
        while let first = word.first, !ArmenianText.isLetter(first) { word.removeFirst() }
        isAtWordEnd = !target.isLetterAfterCaret()
        let previous = before.dropLast(word.count).last { !" \u{00A0}«\"(".contains($0) }
        startsSentence = previous.map { Self.sentenceEndings.contains($0) } ?? true
        context = shared == nil ? .unknown : WordContext(
            before: before.dropLast(word.count), isWholeText: before.utf16.count < Self.longestContext,
            sentenceEndings: Self.sentenceEndings + "«("
        )
    }

    /// A text this long may have been cut off at the front.
    private static let longestContext = 60

    private static let sentenceEndings = "։:.․!?…\n"

    private func endWord(with ending: String = "") {
        waiting?.typedSince += ending
        if !word.isEmpty {
            startsSentence = false
            if isAtWordEnd { finished = (word, context) }
        }
        addToContext(word, ending: ending)
        if let last = ending.last, !" «\"(".contains(last) { startsSentence = Self.sentenceEndings.contains(last) }
        word = ""
        isAtWordEnd = true
        isDismissed = false
        clearSuggestions()
    }

    private func addToContext(_ text: String, ending: String) {
        for word in text.split(separator: " ") { context.add(String(word)) }
        if ending.contains(where: { (Self.sentenceEndings + "«(").contains($0) }) { context = .sentenceStart }
    }

    private func learnFinishedWord() {
        defer { finished = nil }
        guard learnsPhrases, suggestsWords, let finished, let speller else { return }
        var context = finished.context, isNew = false
        for word in finished.word.split(separator: " ").map(String.init) {
            if speller.learnPhrase(word, after: context) { isNew = true }
            context.add(word)
        }
        if isNew { onLearnPhrase?() }
    }

    private func clearSuggestions() {
        foundSuggestions = []
        areSuggestionsStale = false
        selectedIndex = nil
    }

    private func updateSuggestions() {
        clearSuggestions()
        areSuggestionsStale = suggestsWords && isAtWordEnd && !isDismissed && !word.isEmpty
    }

    private func findSuggestions() {
        areSuggestionsStale = false
        guard let speller else { return }
        let corrections = speller.corrections(for: word, in: context)
            .map { Suggestion(text: $0.text, isAutomatic: $0.isConfident && canCorrect) }
        let completions = speller.completions(for: word, in: context).map { Suggestion(text: $0) }
        if completions.isEmpty {
            foundSuggestions = corrections
        } else if let first = corrections.first, first.isAutomatic || first.text.lowercased() == word {
            // Always show what Space is about to do, and the capital of a name.
            let others = completions.filter { $0.text != first.text }.prefix(2)
            foundSuggestions = first.isAutomatic ? others + [first] : [first] + others
        } else {
            foundSuggestions = completions
        }
    }
}
