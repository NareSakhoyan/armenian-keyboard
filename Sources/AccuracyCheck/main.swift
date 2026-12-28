// Measures suggestions and autocorrect on text that was not used to build the
// word files:
//   swift run -c release AccuracyCheck heldout.txt
// Add --western for text in Western Armenian, measured with its own word files.
import Foundation
@testable import KeyboardCore

let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Resources")
let dialect: Dialect = CommandLine.arguments.contains("--western") ? .western : .eastern
let speller = Speller(resources: resources, dialect: dialect)!
// To try other numbers: SHORT_FORM_LEAD=0 turns "a word before its longer forms" off,
// LONGER_WORD_MARGIN=110 is what the iPhone's suggestion bar uses.
let settings = ProcessInfo.processInfo.environment
if let lead = settings["SHORT_FORM_LEAD"].flatMap(Int.init) { speller.tuning.shortFormLead = lead }
if let margin = settings["LONGER_WORD_MARGIN"].flatMap(Int.init) { speller.longerWordMargin = margin }

struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state ^ (state >> 29)
    }
}
var random = SeededRandom(state: 42)

/// A word and what came before it in its sentence.
typealias Place = (word: String, context: WordContext)
let text = try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
var places: [Place] = []
for sentence in text.split(whereSeparator: { "։:.!?\n«(".contains($0) }) {
    var context = WordContext.sentenceStart
    let words = sentence.split { !ArmenianText.isLetter($0) }.map(String.init)
    for word in words where words.count > 1 {
        places.append((word, context))
        context.add(word)
    }
}
let words = places.filter { $0.word == $0.word.lowercased() && $0.word.count >= 3 }
func sample(_ count: Int, where accept: (String) -> Bool = { _ in true }) -> [Place] {
    var result: [Place] = []
    while result.count < count { if let place = words.randomElement(using: &random), accept(place.word) { result.append(place) } }
    return result
}
func percent(_ n: Int, of total: Int) -> String { String(format: "%6.1f%%", 100 * Double(n) / Double(max(1, total))) }

// Swipes: how often does a line drawn over the keys give its word?
//   swift run -c release -Xswiftc -enable-testing AccuracyCheck heldout.txt --swipes
if CommandLine.arguments.contains("--swipes") {
    for (name, layout) in [("phonetic", TouchLayout.easternPhonetic), ("typewriter", TouchLayout.typewriter)] {
        let keys = layout.letterKeys(width: 390, rowHeight: 44)
        let middles = Dictionary(keys.map { ($0.letter, $0.middle) }, uniquingKeysWith: { first, _ in first })
        /// From key to key, wandering up to `wobble` points off the straight line.
        func line(for word: String, wobble: Double) -> [SwipePoint] {
            let stops = word.compactMap { middles[$0] }
            let phase = Double.random(in: 0..<6, using: &random), pace = Double.random(in: 0.4..<1.1, using: &random)
            var points: [SwipePoint] = []
            for (from, to) in zip(stops, stops.dropFirst()) {
                for step in 0..<12 {
                    let part = Double(step) / 12, turn = phase + Double(points.count) * pace
                    points.append(SwipePoint(x: from.x + (to.x - from.x) * part + wobble * sin(turn),
                                             y: from.y + (to.y - from.y) * part + wobble * cos(turn * 1.3)))
                }
            }
            return points + stops.suffix(1)
        }
        let swiped = (0..<4000).map { _ in places.randomElement(using: &random)! }
            .filter { $0.word.count >= 2 && $0.word == $0.word.lowercased() && speller.isKnown($0.word) }
        print("\(name) layout, \(swiped.count) words")
        print("wobble  context  first right  in the list   average  slowest")
        for wobble in [0.0, 6, 12] {
            for usesContext in [false, true] {
                var first = 0, listed = 0, time = 0.0, slowest = 0.0
                for (word, context) in swiped {
                    let drawn = line(for: word, wobble: wobble)
                    let begin = DispatchTime.now().uptimeNanoseconds
                    let found = speller.words(swiped: drawn, over: keys, in: usesContext ? context : .unknown)
                    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - begin) / 1e6
                    time += elapsed; slowest = max(slowest, elapsed)
                    if found.first?.lowercased() == word { first += 1 }
                    if found.contains(where: { $0.lowercased() == word }) { listed += 1 }
                }
                print(String(format: "%6.0f", wobble), usesContext ? "    yes" : "     no", "    ", percent(first, of: swiped.count),
                      "    ", percent(listed, of: swiped.count), String(format: "%6.2f ms %5.1f ms", time / Double(swiped.count), slowest))
            }
        }
        print()
    }
    exit(0)
}

// Suggestions: how often is the right word offered?
print("letters  context   shown  first right  in the list   average  slowest")
let tested = (0..<12_000).map { _ in places.randomElement(using: &random)! }
for letters in 1...4 {
    for usesContext in [false, true] {
        var shown = 0, first = 0, listed = 0, total = 0, time = 0.0, slowest = 0.0
        for (word, context) in tested where word.count > letters {
            total += 1
            let begin = DispatchTime.now().uptimeNanoseconds
            let found = speller.completions(for: String(word.prefix(letters)), in: usesContext ? context : .unknown)
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - begin) / 1e6
            time += elapsed; slowest = max(slowest, elapsed)
            if !found.isEmpty { shown += 1 }
            if found.first?.lowercased() == word.lowercased() { first += 1 }
            if found.contains(where: { $0.lowercased() == word.lowercased() }) { listed += 1 }
        }
        print(String(format: "%7d", letters), usesContext ? "    yes" : "     no", percent(shown, of: total), "    ", percent(first, of: total),
              "    ", percent(listed, of: total), String(format: "%6.2f ms %5.1f ms", time / Double(total), slowest))
    }
}
print()
if CommandLine.arguments.contains("--suggestions-only") { exit(0) }

// 1. Correct text: how often do we wrongly change a word?
func countChanges(_ places: [Place], _ title: String) {
    var examples: [String] = []
    for (word, context) in places {
        if let fix = speller.corrections(for: word, in: context).first, fix.isConfident { examples.append("\(word)→\(fix.text)") }
    }
    print(String(format: "%@: %.2f%% changed", title, 100 * Double(examples.count) / Double(places.count)))
    print("    e.g. " + examples.shuffled(using: &random).prefix(10).joined(separator: ", "))
}
countChanges(sample(20_000), "Text as written")
countChanges(sample(1500) { !speller.isKnown($0) }, "Words missing from the dictionary")

// 2. Misspelled text: how often do we fix it?
let near = Dictionary(grouping: KeyLayout.easternPhonetic.neighbouringLetters(), by: \.0)
let sounds = dialect == .western ? dialect.soundGroups : ["տթ", "կք", "պփ", "ցծ", "չճ", "խղ", "րռ", "եէ", "ոօ"]

/// The slips people make when typing fast: swapped, missed and neighbouring keys.
func addSlip(_ letters: inout [String]) {
    guard letters.count > 1 else { return }
    let i = Int.random(in: 0..<letters.count, using: &random)
    switch Int.random(in: 0..<20, using: &random) {
    case 0..<7: if i + 1 < letters.count { letters.swapAt(i, i + 1) }
    case 7..<13: letters.remove(at: i)
    case 13..<17:
        if let options = near[ArmenianText.encode(letters[i])![0]] {
            letters[i] = ArmenianText.decode([options.randomElement(using: &random)!.1])
        }
    case 17: letters.insert(letters[i], at: i)
    default:
        if let group = sounds.first(where: { $0.contains(letters[i]) }) {
            letters[i] = String(group.first { String($0) != letters[i] }!)
        }
    }
}

print("\nslips  length   fixed  offered   wrong  missed   average  slowest")
for (slips, lengths) in [(1, 3...5), (1, 6...20), (2, 5...7), (2, 8...20), (3, 8...11), (3, 12...20), (4, 12...20)] {
    var fixed = 0, offered = 0, wrong = 0, total = 0, time = 0.0, slowest = 0.0
    for (word, context) in sample(1200, where: { lengths.contains($0.count) && speller.isKnown($0) }) {
        var letters = word.map(String.init)
        for _ in 0..<slips { addSlip(&letters) }
        let typo = letters.joined()
        if speller.isKnown(typo) { continue }
        total += 1
        let begin = DispatchTime.now().uptimeNanoseconds
        let fixes = speller.corrections(for: typo, in: context)
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - begin) / 1e6
        time += elapsed; slowest = max(slowest, elapsed)
        if let first = fixes.first, first.isConfident {
            if first.text.lowercased() == word { fixed += 1 } else { wrong += 1 }
        } else if fixes.contains(where: { $0.text.lowercased() == word }) { offered += 1 }
    }
    print(String(format: "%5d  %2d-%2d ", slips, lengths.lowerBound, lengths.upperBound), percent(fixed, of: total), percent(offered, of: total), " ",
          percent(wrong, of: total), percent(total - fixed - offered - wrong, of: total), String(format: "%6.1f ms %5.1f ms", time / Double(total), slowest))
}
