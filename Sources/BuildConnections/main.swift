// Packs word sequences into Resources/connections.bin:
//   swift run -c release BuildConnections sentences.bin connections.bin
// tools/collect_sentences.py makes the input. WordConnections reads the output.
//
// Western Armenian has a sixteenth of the text, so it keeps rarer sequences:
//   swift run -c release BuildConnections sentences.bin western-connections.bin 3 4 western-frequencies.bin
import Foundation
@testable import KeyboardCore

let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Resources")
let listName = CommandLine.arguments.count > 5 ? CommandLine.arguments[5] : "frequencies.bin"
let list = WordList(contentsOf: resources.appendingPathComponent(listName))!
let start = UInt64(list.count), unknown = UInt64(list.count + 1)
func option(_ index: Int, _ fallback: Int) -> Int { CommandLine.arguments.count > index ? Int(CommandLine.arguments[index])! : fallback }
let fewestPairs = option(3, 10), fewestTriples = option(4, 12)
/// Taken off every count and shared among words not seen, as rare counts are luck.
let discount = 0.75

let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
var pairs: [UInt64] = [], triples: [UInt64] = []
pairs.reserveCapacity(data.count / 4); triples.reserveCapacity(data.count / 4)
data.withUnsafeBytes { bytes in
    var before = unknown, last = unknown
    for number in bytes.bindMemory(to: UInt32.self) {
        // How encyclopedia sentences begin says little about how people begin
        // theirs, so the start of a sentence counts as nothing known.
        let word = UInt64(number) == start ? unknown : UInt64(number)
        if UInt64(number) != start, last != unknown {
            pairs.append(last << 17 | word)
            if before != unknown { triples.append(before << 34 | last << 17 | word) }
        }
        before = UInt64(number) == start ? unknown : last
        last = word
    }
}
pairs.sort(); triples.sort()
print("\(pairs.count) pairs, \(triples.count) triples")

/// Calls `body` with each context and how often each word followed it.
func forEachContext(_ sorted: [UInt64], _ body: (UInt64, [(word: Int, count: Int)], Int) -> Void) {
    var i = 0
    while i < sorted.count {
        let context = sorted[i] >> 17
        var followers: [(word: Int, count: Int)] = [], total = 0
        while i < sorted.count, sorted[i] >> 17 == context {
            let key = sorted[i], first = i
            while i < sorted.count, sorted[i] == key { i += 1 }
            total += i - first
            if key & 0x1FFFF != unknown { followers.append((Int(key & 0x1FFFF), i - first)) }
        }
        body(context, followers, total)
    }
}

func points(_ probability: Double) -> Int { max(0, min(1023, Int((800 + 100 * log10(probability)).rounded()))) }
func loss(_ share: Double) -> UInt32 { UInt32(min(1000, max(0, -100 * log10(max(share, 1e-9))).rounded())) }
func plain(_ word: Int) -> Double { pow(10, Double(list[word].score) / 100 - 8) }
func pack(_ word: Int, _ probability: Double) -> UInt32 { UInt32(points(probability)) << 17 | UInt32(word) }

var pairStarts: [UInt32] = [], pairLoss: [UInt32] = [], pairEntries: [UInt32] = []
var pairChance: [UInt64: Double] = [:], pairIndex: [UInt64: Int] = [:], pairShare = [Double](repeating: 1, count: list.count)
forEachContext(pairs) { context, followers, total in
    while pairStarts.count <= Int(context) { pairStarts.append(UInt32(pairEntries.count)); pairLoss.append(0) }
    let kept = followers.filter { $0.count >= fewestPairs }
    let share = 1 - kept.reduce(0) { $0 + Double($1.count) - discount } / Double(total)
    pairLoss[Int(context)] = loss(share)
    pairShare[Int(context)] = share
    for (word, count) in kept {
        let chance = (Double(count) - discount) / Double(total) + share * plain(word)
        pairIndex[context << 17 | UInt64(word)] = pairEntries.count
        pairChance[context << 17 | UInt64(word)] = chance
        pairEntries.append(pack(word, chance))
    }
}
while pairStarts.count < list.count { pairStarts.append(UInt32(pairEntries.count)); pairLoss.append(0) }
pairStarts.append(UInt32(pairEntries.count))

var tripleKeys: [UInt32] = [], tripleStarts: [UInt32] = [], tripleLoss: [UInt32] = [], tripleEntries: [UInt32] = []
forEachContext(triples) { context, followers, total in
    guard let key = pairIndex[context] else { return }
    let last = Int(context & 0x1FFFF)
    func fromPair(_ word: Int) -> Double { pairChance[UInt64(last) << 17 | UInt64(word)] ?? pairShare[last] * plain(word) }
    // Skip words the pair alone already predicts about as well.
    let kept = followers.filter { $0.count >= fewestTriples && (Double($0.count) - discount) / Double(total) > 1.3 * fromPair($0.word) }
    guard !kept.isEmpty else { return }
    let share = 1 - kept.reduce(0) { $0 + Double($1.count) - discount } / Double(total)
    tripleKeys.append(UInt32(key))
    tripleStarts.append(UInt32(tripleEntries.count))
    tripleLoss.append(loss(share))
    for (word, count) in kept {
        tripleEntries.append(pack(word, (Double(count) - discount) / Double(total) + share * fromPair(word)))
    }
}
tripleStarts.append(UInt32(tripleEntries.count))

var out = Data("HYNEXT1\0".utf8)
let header = [list.count, pairEntries.count, tripleKeys.count, tripleEntries.count].map(UInt32.init)
for part in [header, pairStarts, pairLoss, pairEntries, tripleKeys, tripleStarts, tripleLoss, tripleEntries] {
    part.map(\.littleEndian).withUnsafeBytes { out.append(contentsOf: $0) }
}
try out.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
print("\(pairEntries.count) pairs and \(tripleEntries.count) triples kept, \(out.count / 1024) KB")
