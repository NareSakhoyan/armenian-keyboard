import Foundation

/// Which Armenian the keyboard helps to write.
public enum Dialect: String, CaseIterable, Sendable {
    /// Eastern Armenian in the reformed spelling used in Armenia.
    case eastern
    /// Western Armenian in the classical spelling used in the diaspora.
    case western

    /// What the names of this dialect's files begin with: its word files, and
    /// the files of what the user taught the keyboard in it.
    public var filePrefix: String { self == .western ? "western-" : "" }

    /// Letters that sound alike and are often written for one another.
    var soundGroups: [String] {
        switch self {
        case .eastern:
            return ["տթդ", "կքգ", "պփբ", "ցծձ", "չճջ", "խղ", "րռ", "եէ", "ոօ", "սզ", "շժ"]
        case .western:
            // բ and փ are one sound in Western Armenian, as are գ and ք, դ and թ,
            // ձ and ց, ջ and չ. ւ sounds like վ after a vowel, and յ like հ at the
            // start of a word.
            return ["բփ", "գք", "դթ", "ձց", "ջչ", "խղ", "րռ", "եէ", "ոօ", "վւ", "հյ"]
        }
    }

    /// What the reformed spelling writes, and the classical spelling in its place.
    /// tools/build_lexicon.py has the same list, for leaving these out of the words.
    private static let reformed = [
        ("և", "եւ"), ("յու", "իւ"), ("յա", "եա"), ("յո", "եօ"), ("ավ", "աւ"), ("եվ", "եւ"), ("իվ", "իւ"), ("ույ", "ոյ"),
    ]

    /// What a lowercase word in the reformed spelling may be in the classical one,
    /// likeliest first: աւելի for ավելի. Empty when it has nothing reformed.
    static func classicalGuesses(for word: String) -> [String] {
        var guesses = [reformed.reduce(word) { $0.replacingOccurrences(of: $1.0, with: $1.1) }]
        // One place at a time too: only the second յու of գոյություն is reformed.
        for (old, new) in reformed {
            var from = word.startIndex
            while let place = word.range(of: old, range: from..<word.endIndex) {
                guesses.append(word.replacingCharacters(in: place, with: new))
                from = word.index(after: place.lowerBound)
            }
        }
        return guesses.filter { $0 != word }
    }
}
