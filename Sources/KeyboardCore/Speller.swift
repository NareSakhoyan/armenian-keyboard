import Foundation

/// Finds completions and corrections. Takes and returns ordinary text.
public final class Speller {
    struct Correction: Equatable {
        var text: String
        /// True when it is safe to apply without asking.
        var isConfident: Bool
    }

    /// Numbers chosen with the AccuracyCheck tool.
    struct Tuning {
        /// Points a candidate loses per unit of typo cost (scores are 100 × log10).
        var typoPenalty = 330.0
        /// How far ahead of the runner-up a correction must be to apply itself.
        var lead = 110.0
        /// Extra lead needed per unit of cost above one slip.
        var leadPerCost = 20.0
        var minScore = 200
        /// Largest cost per typed letter, and overall, for an automatic fix.
        var costPerLetter = 0.24
        var maxCost = 3.6
        /// Stricter limits for rare words that do occur in real text.
        var seenCost = 0.5
        var seenLead = 250.0
        /// How much of the context's opinion counts when choosing a correction.
        var contextWeight = 0.8
        /// A single letter is completed only if the word is at least this likely.
        var singleLetterScore = 670
        /// How many completions are compared before the best few are kept.
        var completionPool = 8
        /// A word goes before its own longer forms unless it is this much rarer.
        var shortFormLead = 100
        /// How near a key a sliding finger must pass to count, in key widths.
        var swipeReach = 0.9
        /// Points a word loses per key width its own line runs from the finger's.
        var swipePenalty = 400.0
        /// How many points of the two lines are compared.
        var swipeShapePoints = 32
    }

    var tuning = Tuning()

    /// How much rarer than a finished word a longer word may be and still be offered.
    /// Zero suits grey text in the line; a bar with room for three can afford more.
    public var longerWordMargin = 0

    private let forms: WordForms
    private let seen: WordForms
    private let list: WordList
    private let informal: InformalWords
    private var typos: TypoModel
    private let connections: WordConnections?
    private var personal: Set<String> = []
    /// Whose words these are. The spelling rules differ.
    public let dialect: Dialect

    public init(forms: WordForms, seen: WordForms, list: WordList, informal: InformalWords,
                connections: WordConnections? = nil, layout: KeyLayout = .easternPhonetic, dialect: Dialect = .eastern) {
        self.forms = forms
        self.seen = seen
        self.list = list
        self.informal = informal
        self.connections = connections
        self.dialect = dialect
        typos = TypoModel(layout: layout, dialect: dialect)
    }

    /// Tells the speller which keys touch, so it can guess slips of the finger.
    public func use(_ layout: KeyLayout) { typos = TypoModel(layout: layout, dialect: dialect) }
    public func use(_ layout: TouchLayout) { typos = TypoModel(neighbours: layout.neighbouringLetters(), dialect: dialect) }

    /// Loads a dialect's word files from a folder.
    public convenience init?(resources: URL, dialect: Dialect = .eastern) {
        func file(_ name: String) -> URL { resources.appendingPathComponent(dialect.filePrefix + name) }
        guard
            let forms = WordForms(contentsOf: file("forms.dawg")),
            let seen = WordForms(contentsOf: file("seen.dawg")),
            let list = WordList(contentsOf: file("frequencies.txt")),
            // Only Eastern Armenian has a list of slang so far.
            let informal = dialect == .eastern ? InformalWords(contentsOf: file("informal.txt")) : InformalWords()
        else { return nil }
        // Suggestions still work without the connections, only less cleverly.
        let connections = WordConnections(contentsOf: file("connections.bin"), wordCount: list.count)
        self.init(forms: forms, seen: seen, list: list, informal: informal, connections: connections, dialect: dialect)
    }

    public func setPersonalWords(_ words: Set<String>) { personal = Set(words.map { $0.lowercased() }) }

    public func learn(_ word: String) { personal.insert(word.lowercased()) }

    func isKnown(_ word: String) -> Bool {
        let lowercased = word.lowercased()
        if personal.contains(lowercased) { return true }
        switch dialect {
        case .eastern:
            if word == "Եվ" || word == "ԵՎ" { return true }
            if lowercased == "եվ" || lowercased == "եւ" { return false }
        case .western:
            // The classical spelling has no և: it writes ե and ւ.
            if lowercased.contains("և") { return false }
        }
        guard let codes = ArmenianText.encode(word) else { return false }
        return forms.contains(codes) || list.index(of: codes) != nil || informal.contains(lowercased)
    }

    // MARK: Context

    /// What the user typed after the same words before. Empty to ignore habits.
    public var phrases = PhraseMemory()

    /// Remembers a finished word. Returns true if there is something new to save.
    /// Misspellings and unknown words are skipped, so they can't be suggested.
    func learnPhrase(_ word: String, after context: WordContext) -> Bool {
        let word = WordContext.plain(word)
        guard isKnown(word), context.words.allSatisfy(isKnown) else { return false }
        return phrases.add(word, after: context)
    }

    private func expectation(in context: WordContext) -> WordConnections.Expectation? {
        guard let connections else { return nil }
        func number(_ word: String) -> Int? { ArmenianText.encode(word).flatMap(list.index(of:)) }
        guard let last = context.words.last.flatMap(number) else { return nil }
        let previous = context.words.count > 1 ? number(context.words[0]) : nil
        return connections.expectation(after: last, previous: previous)
    }

    /// Mixes a score with how often the user chose this word here.
    private static func mix(_ score: Int, habit: Double) -> Int {
        Int((800 + 100 * log10(min(1, pow(10, Double(score) / 100 - 8) + habit))).rounded())
    }

    // MARK: Completions

    func completions(for prefix: String, in context: WordContext = .unknown, limit: Int = 3) -> [String] {
        guard let typed = ArmenianText.encode(prefix), !typed.isEmpty, let isCapitalised = Self.simpleCase(prefix) else {
            return []
        }
        let expected = expectation(in: context)
        var habits = phrases.followers(of: context)
        if typed.count == 1, expected == nil, habits.isEmpty { return [] }
        func score(_ index: Int) -> Int {
            let plain = list[index].score
            return expected?.score(of: index, plain: plain) ?? plain
        }
        let lowercased = prefix.lowercased()
        let range = list.indices(withPrefix: typed)
        // After a common short word like էլ, offer only words that are commoner still.
        var floor = 0
        if informal.contains(lowercased) || personal.contains(lowercased) {
            floor = InformalWords.score - longerWordMargin
        } else if let index = range.first, list.length(at: index) == typed.count {
            floor = score(index) - longerWordMargin
        }
        if let habit = habits[lowercased] { floor = Self.mix(floor, habit: habit) }
        if typed.count == 1 { floor = max(floor, tuning.singleLetterScore) }

        // More than `limit` are kept at first, so a word can be found beside its longer forms.
        let room = max(limit, tuning.completionPool)
        var best: [(text: String, score: Int)] = []
        func offer(_ score: Int, _ text: @autoclosure () -> String) {
            guard score > floor, best.count < room || score > best[best.count - 1].score else { return }
            best.insert((text(), score), at: best.firstIndex { $0.score < score } ?? best.count)
            if best.count > room { best.removeLast() }
        }
        // Words the user likes here, looked up once so the loop below stays quick.
        habits = habits.filter { $0.key.hasPrefix(lowercased) && $0.key.count > prefix.count }
        for (word, habit) in habits {
            let index = ArmenianText.encode(word).flatMap(list.index(of:))
            let isName = index.map { list[$0].isName } ?? false
            offer(Self.mix(index.map(score) ?? 0, habit: habit), isCapitalised || isName ? ArmenianText.capitalized(word) : word)
        }
        // A word one letter away counts too: leaving այսօր out while its longer forms
        // are offered reads as a wrong guess.
        for index in range where list.length(at: index) > typed.count {
            let entry = list[index], points = score(index) - (entry.isName && !isCapitalised ? 100 : 0)
            guard points > floor, best.count < room || points > best[best.count - 1].score else { continue }
            if !habits.isEmpty, habits[ArmenianText.decode(entry.codes)] != nil { continue }
            offer(points, text(entry, capitalised: isCapitalised))
        }
        for word in personal.union(informal.words) where word.hasPrefix(lowercased) && word.count > prefix.count {
            guard habits[word] == nil, let codes = ArmenianText.encode(word), list.index(of: codes) == nil else { continue }
            offer(InformalWords.score, isCapitalised ? ArmenianText.capitalized(word) : word)
        }
        return simplestFirst(best).prefix(limit).map(\.text)
    }

    /// Puts a word before its own longer forms, այսօր before այսօրվա, even when a
    /// longer form is somewhat commoner. Takes and returns the best first.
    private func simplestFirst(_ found: [(text: String, score: Int)]) -> [(text: String, score: Int)] {
        let words = found.map { $0.text.lowercased() }
        let lifted = found.indices.map { short in
            found.indices.filter { words[$0].hasPrefix(words[short]) && found[$0].score - found[short].score <= tuning.shortFormLead }
                .reduce(found[short].score) { max($0, found[$1].score) }
        }
        return found.indices.sorted { a, b in
            if lifted[a] != lifted[b] { return lifted[a] > lifted[b] }
            if words[a].count != words[b].count { return words[a].count < words[b].count }
            return a < b
        }.map { found[$0] }
    }

    // MARK: Swiping

    /// The words a finger may have meant by sliding over the keys without lifting,
    /// best first. Empty when the line is too short to be a word.
    func words(swiped line: [SwipePoint], over keys: [SwipeKey], in context: WordContext = .unknown, limit: Int = 4) -> [String] {
        // Where each letter's key is, by the letter's code.
        var middles = [SwipePoint?](repeating: nil, count: 40)
        for key in keys {
            guard let codes = ArmenianText.encode(String(key.letter)), codes.count == 1 else { continue }
            middles[Int(codes[0])] = key.middle
        }
        guard let width = SwipeTrace.keyWidth(of: middles.compactMap { $0 }), width > 0,
              let start = line.first, let end = line.last else { return [] }
        let length = SwipeTrace.length(of: line)
        guard length >= width else { return [] }

        // A point every quarter key is enough to notice each key the finger crossed.
        let steps = SwipeTrace.spread(line, count: min(400, Int(length / width * 4) + 2))
        let reach = tuning.swipeReach * width
        // For each letter, the moments the finger was near its key.
        let near: [[Int]] = middles.map { middle in
            guard let middle else { return [] }
            return steps.indices.filter { steps[$0].distance(to: middle) <= reach }
        }
        func letters(near point: SwipePoint) -> [UInt8] {
            let onKeys = middles.indices.filter { middles[$0] != nil }
            let close = onKeys.filter { middles[$0]!.distance(to: point) <= reach }
            if !close.isEmpty { return close.map { UInt8($0) } }
            // The finger was beside the letters: take the nearest.
            return onKeys.min { middles[$0]!.distance(to: point) < middles[$1]!.distance(to: point) }.map { [UInt8($0)] } ?? []
        }
        let starts = letters(near: start), ends = Set(letters(near: end))
        let shape = SwipeTrace.spread(line, count: tuning.swipeShapePoints)
        let expected = expectation(in: context)

        // Western Armenian's «եւ» key stands here as և. A word with those two
        // letters may be drawn over that key, or over ե and ւ in turn.
        let pair = ArmenianText.encode("եւ")!, joined = ArmenianText.encode("և")![0]
        let hasJoinedKey = dialect == .western && middles[Int(joined)] != nil
        let firsts: [[UInt8]] = starts.compactMap { first in
            guard hasJoinedKey, first == joined else { return [first] }
            return starts.contains(pair[0]) ? nil : pair // ե finds those words too
        }

        /// Whether the finger started on the first of these keys, ended on the
        /// last, and came near each of the others in turn on the way.
        func passes(_ codes: some BidirectionalCollection<UInt8>) -> Bool {
            guard codes.count >= 2, let first = codes.first, let last = codes.last,
                  starts.contains(first), ends.contains(last) else { return false }
            var moment = 0
            for code in codes.dropFirst().dropLast() {
                guard let next = near[Int(code)].first(where: { $0 >= moment }) else { return false }
                moment = next
            }
            return true
        }
        /// How far the finger ran from the line these keys would draw, in key widths.
        func gap(to codes: some Collection<UInt8>) -> Double {
            var stops: [SwipePoint] = []
            for code in codes {
                if let middle = middles[Int(code)], middle != stops.last { stops.append(middle) }
            }
            return SwipeTrace.gap(shape, SwipeTrace.spread(stops, count: shape.count)) / width
        }

        var best: [(index: Int, total: Double)] = []
        for prefix in firsts {
            for index in list.indices(withPrefix: prefix) {
                let codes = list.codes(at: index)
                let short = hasJoinedKey ? Self.joining(pair, as: joined, in: codes) : nil
                let passesLetters = passes(codes), passesKey = short.map(passes) ?? false
                guard passesLetters || passesKey else { continue }
                let plain = list[index].score
                let score = Double(expected?.score(of: index, plain: plain) ?? plain)
                // Even a perfect line could not lift this word into the list.
                if best.count >= limit, score <= best[best.count - 1].total { continue }
                let gap = min(passesLetters ? gap(to: codes) : .infinity, passesKey ? gap(to: short!) : .infinity)
                let total = score - tuning.swipePenalty * gap
                guard best.count < limit || total > best[best.count - 1].total else { continue }
                best.insert((index, total), at: best.firstIndex { $0.total < total } ?? best.count)
                if best.count > limit { best.removeLast() }
            }
        }
        return best.map { text(list[$0.index], capitalised: false) }
    }

    /// `codes` with each `pair` written as the one letter `joined`, or nil if
    /// the word has no such pair.
    private static func joining(_ pair: [UInt8], as joined: UInt8, in codes: ArraySlice<UInt8>) -> [UInt8]? {
        guard zip(codes, codes.dropFirst()).contains(where: { $0 == pair[0] && $1 == pair[1] }) else { return nil }
        var short: [UInt8] = [], at = codes.startIndex
        while at < codes.endIndex {
            if codes[at] == pair[0], at + 1 < codes.endIndex, codes[at + 1] == pair[1] {
                short.append(joined)
                at += 2
            } else {
                short.append(codes[at])
                at += 1
            }
        }
        return short
    }

    // MARK: Corrections

    func corrections(for word: String, in context: WordContext = .unknown, limit: Int = 3) -> [Correction] {
        if dialect == .eastern {
            if word == "եվ" || word == "եւ" { return [Correction(text: "և", isConfident: true)] }
            if word == "Եւ" { return [Correction(text: "Եվ", isConfident: true)] }
        }
        guard let typed = ArmenianText.encode(word), let isCapitalised = Self.simpleCase(word),
              typed.count >= 2 || word.lowercased() == "և" else {
            return []
        }
        if isKnown(word) { return nameCorrection(typed, isCapitalised: isCapitalised) }
        let ruled = dialect == .eastern
            ? ligatureCorrection(word) ?? missingSpaceCorrection(word)
            : classicalCorrection(word, isCapitalised: isCapitalised)
        if let fixed = ruled { return [Correction(text: fixed, isConfident: true)] }

        var candidates = candidates(for: typed)
        if let expected = expectation(in: context) {
            for i in candidates.indices {
                let gain = expected.gain(of: candidates[i].index, plain: list[candidates[i].index].score)
                candidates[i].total += tuning.contextWeight * Double(gain)
            }
            candidates.sort { $0.total > $1.total }
        }
        guard let top = candidates.first else { return [] }
        let lead = candidates.count > 1 ? top.total - candidates[1].total : .infinity
        let isSeen = seen.contains(typed)
        let allowedCost = isSeen ? tuning.seenCost : typed.count <= 4 ? 0.6 : max(1, min(tuning.maxCost, Double(typed.count) * tuning.costPerLetter))
        let isConfident = typed.count >= 3
            && top.cost <= allowedCost
            && list[top.index].score >= tuning.minScore
            && lead >= (isSeen ? tuning.seenLead : tuning.lead) + max(0, top.cost - 1) * tuning.leadPerCost
        return candidates.prefix(limit).enumerated().map { position, candidate in
            Correction(
                text: text(list[candidate.index], capitalised: isCapitalised),
                isConfident: position == 0 && isConfident
            )
        }
    }

    /// Best first. Looks further away only while nothing close is good enough.
    private func candidates(for typed: [UInt8]) -> [(index: Int, cost: Double, total: Double)] {
        let furthest = typed.count <= 3 ? 0.8 : min(tuning.maxCost, Double(typed.count) * 0.3)
        var reach = min(1.3, furthest)
        while true {
            let found = TypoSearch.run(typed, in: list, typos: typos, maxCost: reach)
                .map { (index: $0.index, cost: $0.cost, total: Double(list[$0.index].score) - $0.cost * tuning.typoPenalty) }
                .sorted { $0.total > $1.total }
            if reach >= furthest { return found }
            // Anything not found yet costs more than `reach`, even a very common word.
            let bestUnseen = Double(list.highestScore) - reach * tuning.typoPenalty
            if found.count > 1, found[1].total >= bestUnseen { return found }
            reach = min(reach + 0.9, furthest)
        }
    }

    /// Offers Երևան for երևան, but never by itself: many people skip capitals.
    private func nameCorrection(_ typed: [UInt8], isCapitalised: Bool) -> [Correction] {
        guard !isCapitalised, let index = list.index(of: typed), list[index].isName else { return [] }
        return [Correction(text: text(list[index], capitalised: true), isConfident: false)]
    }

    /// Fixes words whose only mistake is եվ or եւ in place of և.
    private func ligatureCorrection(_ word: String) -> String? {
        for spelling in ["եվ", "եւ"] where word.dropFirst().contains(spelling) || word.hasPrefix(spelling) {
            let fixed = word.replacingOccurrences(of: spelling, with: "և")
            if isKnown(fixed) { return fixed }
        }
        return nil
    }

    /// Fixes a word written in the reformed spelling where the classical one is
    /// expected: ավելի becomes աւելի, and և becomes եւ.
    private func classicalCorrection(_ word: String, isCapitalised: Bool) -> String? {
        guard let fixed = Dialect.classicalGuesses(for: word.lowercased()).first(where: isKnown) else { return nil }
        return isCapitalised ? ArmenianText.capitalized(fixed) : fixed
    }

    /// Splits գնումեմ into գնում եմ.
    private func missingSpaceCorrection(_ word: String) -> String? {
        for verb in ["էինք", "էիք", "ենք", "էին", "էիր", "եմ", "ես", "եք", "են", "էի", "էր", "է"] where word.hasSuffix(verb) {
            let first = String(word.dropLast(verb.count))
            let isVerbForm = first.hasSuffix("ում") || first.hasSuffix("ալիս") || first.hasSuffix("ելու")
            let isQuestion = ["ինչպես", "որտեղ", "ինչու", "ոնց", "ինչ"].contains(first.lowercased())
            guard isVerbForm || isQuestion, let codes = ArmenianText.encode(first),
                  let index = list.index(of: codes), list[index].score >= 200 else { continue }
            return first + " " + verb
        }
        return nil
    }

    private func text(_ entry: WordList.Entry, capitalised: Bool) -> String {
        let word = ArmenianText.decode(entry.codes)
        return capitalised || entry.isName ? ArmenianText.capitalized(word) : word
    }

    /// True for Word, false for word, nil for anything else (WORD, wORD).
    private static func simpleCase(_ word: String) -> Bool? {
        guard let first = word.first else { return nil }
        let rest = word.dropFirst()
        guard rest == rest.lowercased() else { return nil }
        return String(first) != String(first).lowercased()
    }
}
