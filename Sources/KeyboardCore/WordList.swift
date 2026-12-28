import Foundation

/// Common words with how often they occur, from frequencies.bin.
/// Kept sorted, so all words with the same prefix sit next to each other.
///
/// Sorted words mostly repeat the start of the word before, so the file stores
/// only what is new in each. The format is described in tools/build_lexicon.py.
public final class WordList {
    struct Entry {
        var codes: ArraySlice<UInt8>
        /// 100 × log10 of the word's frequency.
        var score: Int
        var isName: Bool
    }

    private var letters: [UInt8] = []
    private var starts: [UInt32] = [0]
    /// The score, with the top bit set for a name.
    private var scores: [UInt16] = []
    private static let nameBit: UInt16 = 0x8000

    var count: Int { scores.count }
    private(set) var highestScore = 0

    public init?(contentsOf url: URL) {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), data.count >= 16,
              data.prefix(8) == Data("HYFREQ1\0".utf8) else { return nil }
        let isWhole = data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> Bool in
            let wordCount = Int(UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: 8, as: UInt32.self)))
            let letterCount = Int(UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: 12, as: UInt32.self)))
            // A word takes three bytes or more and has 62 letters at most, so a
            // damaged count can't ask for more memory than the file could fill.
            guard wordCount <= (bytes.count - 16) / 3, letterCount <= 62 * wordCount else { return false }
            letters.reserveCapacity(letterCount)
            starts.reserveCapacity(wordCount + 1)
            scores.reserveCapacity(wordCount)
            var position = 16, length = 0
            for _ in 0..<wordCount {
                guard position + 3 <= bytes.count else { return false }
                let header = Int(bytes[position]) | Int(bytes[position + 1]) << 8 | Int(bytes[position + 2]) << 16
                let shared = header & 0x1F, new = header >> 5 & 0x1F, score = header >> 11
                position += 3
                guard shared <= length, shared + new > 0, position + new <= bytes.count else { return false }
                let before = letters.count - length
                for offset in 0..<shared { letters.append(letters[before + offset]) }
                for code in bytes[position..<position + new] {
                    guard (1...39).contains(code) else { return false }
                    letters.append(code)
                }
                position += new
                length = shared + new
                starts.append(UInt32(letters.count))
                scores.append(UInt16(score) | (header >> 10 & 1 == 1 ? Self.nameBit : 0))
                highestScore = max(highestScore, score)
            }
            return position == bytes.count && letters.count == letterCount
        }
        guard isWhole else { return nil }
    }

    subscript(index: Int) -> Entry {
        let score = scores[index]
        return Entry(codes: codes(at: index), score: Int(score & ~Self.nameBit), isName: score & Self.nameBit != 0)
    }

    func codes(at index: Int) -> ArraySlice<UInt8> { letters[Int(starts[index])..<Int(starts[index + 1])] }

    func length(at index: Int) -> Int { Int(starts[index + 1] - starts[index]) }

    func letter(at index: Int, depth: Int) -> UInt8 { letters[Int(starts[index]) + depth] }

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
