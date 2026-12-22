/// Finds listed words that are a few slips away from what was typed.
/// Walks the word list like a tree and drops branches that are too different.
struct TypoSearch {
    struct Match {
        var index: Int
        var cost: Double
    }

    private let typed: [UInt8]
    private let list: WordList
    private let typos: TypoModel
    private let maxCost: Double
    private let width: Int
    /// One row per letter of the current branch. Entry i is the cost of turning
    /// the first i typed letters into that branch.
    private var rows: [Double]
    private var path: [UInt8]
    private var matches: [Match] = []

    static func run(_ typed: [UInt8], in list: WordList, typos: TypoModel, maxCost: Double) -> [Match] {
        var search = TypoSearch(typed, list, typos, maxCost)
        if list.count > 0 { search.visit(0..<list.count, depth: 0) }
        return search.matches
    }

    private init(_ typed: [UInt8], _ list: WordList, _ typos: TypoModel, _ maxCost: Double) {
        self.typed = typed
        self.list = list
        self.typos = typos
        self.maxCost = maxCost
        width = typed.count + 1
        // No branch can be longer than this without costing too much.
        let depth = typed.count + Int(maxCost / TypoModel.cheapestMiss) + 2
        rows = [Double](repeating: 0, count: width * (depth + 1))
        path = [UInt8](repeating: 0, count: depth + 1)
        for i in 1..<width { rows[i] = rows[i - 1] + extraCost(i) }
    }

    /// Cost of typed letter i being there by accident.
    private func extraCost(_ i: Int) -> Double {
        i > 1 && typed[i - 2] == typed[i - 1] ? TypoModel.doubledLetter : TypoModel.extraLetter
    }

    private mutating func visit(_ range: Range<Int>, depth: Int) {
        var start = range.lowerBound
        if list.length(at: start) == depth {
            let cost = rows[depth * width + width - 1]
            if cost <= maxCost { matches.append(Match(index: start, cost: cost)) }
            start += 1
        }
        guard depth + 1 < path.count else { return }
        while start < range.upperBound {
            let letter = list.letter(at: start, depth: depth)
            let end = list.partition(start..<range.upperBound, depth: depth) { $0 <= letter }
            path[depth] = letter
            if fillRow(letter, depth: depth + 1) <= maxCost { visit(start..<end, depth: depth + 1) }
            start = end
        }
    }

    /// Returns the lowest cost in the new row, which no longer word can beat.
    private mutating func fillRow(_ letter: UInt8, depth: Int) -> Double {
        let row = depth * width, above = row - width, twoAbove = above - width
        let last: UInt8 = depth > 1 ? path[depth - 2] : 0
        let missed = typos.missedCost(letter, after: last)
        rows[row] = rows[above] + missed
        var lowest = rows[row]
        for i in 1..<width {
            let key = typed[i - 1], keyBefore: UInt8 = i > 1 ? typed[i - 2] : 0
            var cost = min(
                rows[above + i - 1] + typos.substitution(key, letter),
                rows[above + i] + missed,
                rows[row + i - 1] + extraCost(i)
            )
            if depth > 1, i > 1, key == last, keyBefore == letter, key != letter {
                cost = min(cost, rows[twoAbove + i - 2] + TypoModel.swap)
            }
            if i > 1, letter == TypoModel.ligature, keyBefore == TypoModel.yech,
               key == TypoModel.vev || key == TypoModel.vyun {
                cost = min(cost, rows[above + i - 2] + TypoModel.yev)
            }
            if depth > 1, key == TypoModel.ligature, letter == TypoModel.vev, last == TypoModel.yech {
                cost = min(cost, rows[twoAbove + i - 1] + TypoModel.yev)
            }
            rows[row + i] = cost
            lowest = min(lowest, cost)
        }
        // A swap can still use the row above, so keep going if that one was cheap.
        return min(lowest, depth > 1 ? rows[above..<row].min()! + TypoModel.swap : lowest)
    }
}
