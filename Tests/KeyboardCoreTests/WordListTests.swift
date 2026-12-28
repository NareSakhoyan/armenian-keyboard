import Foundation
import Testing
@testable import KeyboardCore

struct WordListTests {
    /// A word of frequencies.bin: three bytes, then its new letters.
    private func word(shared: Int, new: [UInt8], score: Int, isName: Bool = false) -> [UInt8] {
        let header = shared | new.count << 5 | (isName ? 1 : 0) << 10 | score << 11
        return [UInt8(header & 0xFF), UInt8(header >> 8 & 0xFF), UInt8(header >> 16 & 0xFF)] + new
    }

    private func read(words: UInt32, letters: UInt32, _ body: [UInt8], magic: String = "HYFREQ1\0") throws -> WordList? {
        var data = Data(magic.utf8)
        for count in [words, letters] { withUnsafeBytes(of: count.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: body)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        return WordList(contentsOf: file)
    }

    private func isRefused(words: UInt32, letters: UInt32, _ body: [UInt8], magic: String = "HYFREQ1\0") throws -> Bool {
        try read(words: words, letters: letters, body, magic: magic) == nil
    }

    /// ա, the name Աբա and բա: the second repeats the first's letter.
    private var threeWords: [UInt8] {
        word(shared: 0, new: [1], score: 548) + word(shared: 1, new: [2, 1], score: 229, isName: true)
            + word(shared: 0, new: [2, 1], score: 8191)
    }

    @Test func readsWordsThatShareTheirStart() throws {
        let list = try #require(try read(words: 3, letters: 6, threeWords))
        #expect(list.count == 3)
        #expect(Array(list[0].codes) == [1])
        #expect(Array(list[1].codes) == [1, 2, 1])
        #expect(Array(list[2].codes) == [2, 1])
        let scores = (0..<3).map { list[$0].score }, names = (0..<3).map { list[$0].isName }
        #expect(scores == [548, 229, 8191])
        #expect(names == [false, true, false])
        #expect(list.highestScore == 8191)
        #expect(list.index(of: [1, 2, 1]) == 1)
        #expect(list.indices(withPrefix: [1]) == 0..<2)
    }

    @Test func rejectsDamagedFiles() throws {
        #expect(try isRefused(words: 3, letters: 6, threeWords, magic: "HYDAWG1\0"))
        #expect(try isRefused(words: 3, letters: 6, Array(threeWords.dropLast())))
        #expect(try isRefused(words: 3, letters: 6, threeWords + [1]))
        #expect(try isRefused(words: 4, letters: 6, threeWords))
        #expect(try isRefused(words: 3, letters: 7, threeWords))
        #expect(try isRefused(words: 4_000_000_000, letters: 6, threeWords))
        // Shares more letters than the word before has.
        #expect(try isRefused(words: 2, letters: 4, word(shared: 0, new: [1], score: 200) + word(shared: 2, new: [1], score: 200)))
        // A word of no letters, and bytes that are no letters.
        #expect(try isRefused(words: 1, letters: 0, word(shared: 0, new: [], score: 200)))
        #expect(try isRefused(words: 1, letters: 1, word(shared: 0, new: [0], score: 200)))
        #expect(try isRefused(words: 1, letters: 1, word(shared: 0, new: [40], score: 200)))
    }
}
