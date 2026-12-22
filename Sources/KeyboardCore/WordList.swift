import Foundation

/// Common words with how often they occur, from frequencies.txt.
/// Kept sorted, so all words with the same prefix sit next to each other.
public final class WordList {
    struct Entry {
        var codes: ArraySlice<UInt8>
        /// 100 × log10 of the word's frequency.
        var score: Int
        var isName: Bool
    }

    private var letters: [UInt8] = []
    private var starts: [Int] = [0]
    private var scores: [Int] = []
    private var names: [Bool] = []

    var count: Int { scores.count }
    private(set) var highestScore = 0

    public init?(contentsOf url: URL) {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        var unit = text.utf8.makeIterator()
        var score = 0, inScore = false, isName = false
        while let byte = unit.next() {
            switch byte {
            case 0xD4...0xD6: // first byte of an Armenian letter
                guard let second = unit.next() else { return nil }
                let scalar = (Int(byte) & 0x1F) << 6 | (Int(second) & 0x3F)
                if scalar < 0x0561 { isName = true }
                letters.append(UInt8(truncatingIfNeeded: scalar < 0x0561 ? scalar - 0x0530 : scalar - 0x0560))
            case UInt8(ascii: "\t"):
                inScore = true
            case UInt8(ascii: "0")...UInt8(ascii: "9") where inScore:
                score = score * 10 + Int(byte - UInt8(ascii: "0"))
            case UInt8(ascii: "\n"):
                starts.append(letters.count)
                scores.append(score)
                highestScore = max(highestScore, score)
                names.append(isName)
                score = 0; inScore = false; isName = false
            default:
                return nil
            }
        }
    }

    subscript(index: Int) -> Entry {
        Entry(codes: codes(at: index), score: scores[index], isName: names[index])
    }

    func codes(at index: Int) -> ArraySlice<UInt8> { letters[starts[index]..<starts[index + 1]] }

    func length(at index: Int) -> Int { starts[index + 1] - starts[index] }

    func letter(at index: Int, depth: Int) -> UInt8 { letters[starts[index] + depth] }

    func index(of word: [UInt8]) -> Int? {
        let range = indices(withPrefix: word)
        // A word sorts before every longer word that starts with it.
        guard let first = range.first, length(at: first) == word.count else { return nil }
        return first
    }

    func indices(withPrefix prefix: [UInt8]) -> Range<Int> {
        var range = 0..<count
        for (depth, letter) in prefix.enumerated() {
            range = narrow(range, depth: depth, to: letter)
            if range.isEmpty { break }
        }
        return range
    }

    /// Words in `range` share `depth` letters. Keeps those whose next one is `letter`.
    func narrow(_ range: Range<Int>, depth: Int, to letter: UInt8) -> Range<Int> {
        let lower = partition(range, depth: depth) { $0 < letter }
        let upper = partition(lower..<range.upperBound, depth: depth) { $0 <= letter }
        return lower..<upper
    }

    /// First index whose letter at `depth` fails the test. Ended words count as 0.
    func partition(_ range: Range<Int>, depth: Int, where isBefore: (UInt8) -> Bool) -> Int {
        var low = range.lowerBound, high = range.upperBound
        while low < high {
            let middle = (low + high) / 2
            let value = length(at: middle) > depth ? letter(at: middle, depth: depth) : 0
            if isBefore(value) { low = middle + 1 } else { high = middle }
        }
        return low
    }
}
