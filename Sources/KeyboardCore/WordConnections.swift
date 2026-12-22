import Foundation

/// Which words usually follow which, from connections.bin. Words are numbered
/// as in `WordList`, and scores are on the same scale.
public final class WordConnections {
    /// What is known about the word that comes next.
    struct Expectation {
        fileprivate let entries: [UInt32]
        fileprivate var pairs = 0..<0, pairLoss = 0
        fileprivate var triples = 0..<0, tripleLoss = 0

        /// How likely `word` is here, given its score without any context.
        func score(of word: Int, plain: Int) -> Int {
            if let score = find(word, in: triples) { return score }
            return (find(word, in: pairs) ?? plain - pairLoss) - tripleLoss
        }

        /// How much the context adds compared to a word it says nothing about.
        func gain(of word: Int, plain: Int) -> Int {
            score(of: word, plain: plain) - (plain - pairLoss - tripleLoss)
        }

        private func find(_ word: Int, in range: Range<Int>) -> Int? {
            let index = WordConnections.search(entries, range) { Int($0 & 0x1FFFF) < word }
            guard index < range.upperBound, Int(entries[index] & 0x1FFFF) == word else { return nil }
            return Int(entries[index] >> 17)
        }
    }

    private let pairStarts: ArraySlice<UInt32>, pairLoss: ArraySlice<UInt32>
    private let tripleKeys: ArraySlice<UInt32>, tripleStarts: ArraySlice<UInt32>, tripleLoss: ArraySlice<UInt32>
    /// The whole file. Pair and triple entries hold a word in the low 17 bits
    /// and its score above them, sorted by word.
    private let values: [UInt32]
    private let firstPair: Int, firstTriple: Int

    /// Fails unless the file was made for exactly this many words.
    public init?(contentsOf url: URL, wordCount: Int) {
        guard let data = try? Data(contentsOf: url), data.prefix(8) == Data("HYNEXT1\0".utf8), data.count >= 24 else { return nil }
        let values = data.dropFirst(8).withUnsafeBytes { bytes in
            stride(from: 0, to: bytes.count - 3, by: 4).map {
                UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: $0, as: UInt32.self))
            }
        }
        let pairCount = Int(values[1]), keyCount = Int(values[2]), tripleCount = Int(values[3])
        var position = 4
        func take(_ count: Int) -> ArraySlice<UInt32> {
            defer { position += count }
            return position + count <= values.count ? values[position..<position + count] : []
        }
        self.values = values
        pairStarts = take(wordCount + 1)
        pairLoss = take(wordCount)
        firstPair = position; position += pairCount
        tripleKeys = take(keyCount)
        tripleStarts = take(keyCount + 1)
        tripleLoss = take(keyCount)
        firstTriple = position; position += tripleCount
        // Every range must stay inside its part of the file.
        func isSorted(_ starts: ArraySlice<UInt32>, upTo end: Int) -> Bool {
            zip(starts, starts.dropFirst()).allSatisfy { $0 <= $1 } && starts.last.map { Int($0) == end } == true
        }
        guard Int(values[0]) == wordCount, position == values.count,
              isSorted(pairStarts, upTo: pairCount), isSorted(tripleStarts, upTo: tripleCount) else { return nil }
    }

    /// - Parameters:
    ///   - last: the word just before
    ///   - previous: the word before that, if known
    func expectation(after last: Int, previous: Int?) -> Expectation {
        var result = Expectation(entries: values)
        result.pairs = pairs(after: last)
        result.pairLoss = Int(pairLoss[pairLoss.startIndex + last])
        guard let previous else { return result }

        // Triples are filed under the entry of their first two words.
        let entry = Self.search(values, pairs(after: previous)) { Int($0 & 0x1FFFF) < last }
        guard entry < pairs(after: previous).upperBound, Int(values[entry] & 0x1FFFF) == last else { return result }
        let key = UInt32(entry - firstPair)
        let found = Self.search(values, tripleKeys.indices) { $0 < key }
        guard found < tripleKeys.endIndex, tripleKeys[found] == key else { return result }
        let place = found - tripleKeys.startIndex, start = tripleStarts.startIndex + place
        result.triples = firstTriple + Int(tripleStarts[start])..<firstTriple + Int(tripleStarts[start + 1])
        result.tripleLoss = Int(tripleLoss[tripleLoss.startIndex + place])
        return result
    }

    private func pairs(after word: Int) -> Range<Int> {
        let start = pairStarts.startIndex + word
        return firstPair + Int(pairStarts[start])..<firstPair + Int(pairStarts[start + 1])
    }

    private static func search(_ values: [UInt32], _ range: Range<Int>, where isBefore: (UInt32) -> Bool) -> Int {
        var low = range.lowerBound, high = range.upperBound
        while low < high {
            let middle = (low + high) / 2
            if isBefore(values[middle]) { low = middle + 1 } else { high = middle }
        }
        return low
    }
}
