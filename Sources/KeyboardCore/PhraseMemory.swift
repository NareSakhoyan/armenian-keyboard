/// Counts which words the user types after which. Kept apart from the shipped
/// data, and never leaves the Mac.
public struct PhraseMemory {
    /// Followers by context. The context is one or two words, or "^" for the
    /// start of a sentence.
    private var counts: [String: [String: Int]] = [:]
    private(set) var size = 0
    private static let limit = 20_000
    /// Seen once is chance. Nothing typed only once is suggested or saved.
    private static let fewest = 2

    public init() {}

    public var isEmpty: Bool { counts.isEmpty }

    /// Returns true if this changed what `text` would save.
    @discardableResult
    mutating func add(_ word: String, after context: WordContext) -> Bool {
        var isWorthSaving = false
        for key in Self.keys(for: context) {
            let count = counts[key]?[word] ?? 0
            if count == 0 { size += 1 }
            counts[key, default: [:]][word] = count + 1
            isWorthSaving = isWorthSaving || count + 1 >= Self.fewest
        }
        if size > Self.limit { forgetRarest() }
        return isWorthSaving
    }

    /// Words that followed this context before, and how likely each one is.
    /// Cautious while there is little to go on: 2 of 2 is not yet a certainty.
    func followers(of context: WordContext) -> [String: Double] {
        for key in Self.keys(for: context) {
            guard let found = counts[key] else { continue }
            let total = Double(found.values.reduce(0, +))
            let known = found.filter { $0.value >= Self.fewest }
            if !known.isEmpty { return known.mapValues { Double($0) / (total + 3) } }
        }
        return [:]
    }

    /// Longest first.
    private static func keys(for context: WordContext) -> [String] {
        guard let last = context.words.last else { return context.startsSentence ? ["^"] : [] }
        return context.words.count > 1 ? [context.words.suffix(2).joined(separator: " "), last] : [last]
    }

    /// Halves every count, so old habits fade and new ones have room.
    private mutating func forgetRarest() {
        counts = counts.mapValues { $0.compactMapValues { $0 / 2 > 0 ? $0 / 2 : nil } }.filter { !$0.value.isEmpty }
        size = counts.values.reduce(0) { $0 + $1.count }
    }

    // MARK: Saving

    /// One "context, word, count" per line, separated by tabs.
    public init(text: String) {
        for line in text.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            let parts = line.split(separator: "\t").map(String.init)
            guard parts.count == 3, let count = Int(parts[2]), count > 0 else { continue }
            if counts[parts[0]]?[parts[1]] == nil { size += 1 }
            counts[parts[0], default: [:]][parts[1]] = count
        }
    }

    public var text: String {
        counts.flatMap { context, words in
            words.filter { $0.value >= Self.fewest }.map { "\(context)\t\($0.key)\t\($0.value)\n" }
        }.sorted().joined()
    }
}

/// What comes before the word being typed.
public struct WordContext: Equatable {
    /// Up to two words from the same sentence, in lowercase without marks.
    private(set) var words: [String] = []
    /// True when `words` goes back to the start of the sentence.
    private(set) var startsSentence = false

    static let unknown = WordContext()
    static let sentenceStart = WordContext(words: [], startsSentence: true)

    init(words: [String], startsSentence: Bool) {
        self.startsSentence = startsSentence && words.count <= 2
        self.words = words.suffix(2).map(Self.plain)
    }

    private init() {}

    mutating func add(_ word: String) {
        self = WordContext(words: words + [word], startsSentence: startsSentence)
    }

    static func plain(_ word: String) -> String {
        word.filter { !ArmenianText.innerMarks.contains($0) }.lowercased()
    }

    /// Reads the last words of some text, up to where its sentence begins.
    /// - Parameter isWholeText: false if the text was cut off at the front
    init(before text: some StringProtocol, isWholeText: Bool, sentenceEndings: String) {
        let sentence: Substring, isComplete: Bool
        let trimmed = Substring(text)
        if let end = trimmed.lastIndex(where: { sentenceEndings.contains($0) }) {
            sentence = trimmed[trimmed.index(after: end)...]
            isComplete = true
        } else {
            sentence = trimmed
            isComplete = isWholeText
        }
        var words = sentence.split { !ArmenianText.isLetter($0) && !ArmenianText.innerMarks.contains($0) }.map(String.init)
        // The first word may be cut in half.
        if !isComplete, !words.isEmpty { words.removeFirst() }
        self.init(words: words, startsSentence: isComplete)
    }
}
