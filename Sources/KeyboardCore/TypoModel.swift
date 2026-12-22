/// How likely one letter is to be typed in place of another. Lower is likelier.
struct TypoModel {
    static let extraLetter = 0.8
    static let missedLetter = 0.7
    static let doubledLetter = 0.4
    /// ւ missing from ու, which is one sound but two keys.
    static let missedVyun = 0.35
    static let swap = 0.45
    static let cheapestMiss = 0.35
    /// Writing եվ or եւ for և, or the reverse.
    static let yev = 0.25

    static let yech = code("ե"), vev = code("վ"), vyun = code("ւ"), vo = code("ո"), ligature = code("և")

    /// Letters that sound alike in Eastern Armenian and are often confused.
    private static let soundGroups = ["տթդ", "կքգ", "պփբ", "ցծձ", "չճջ", "խղ", "րռ", "եէ", "ոօ", "սզ", "շժ"]

    private var costs = [Double](repeating: 1, count: 40 * 40)

    init(layout: KeyLayout) { self.init(neighbours: layout.neighbouringLetters()) }

    /// - Parameter neighbours: pairs of letters whose keys touch, in both directions
    init(neighbours: [(UInt8, UInt8)]) {
        for (a, b) in neighbours { set(a, b, 0.6) }
        for group in Self.soundGroups {
            for a in group { for b in group where a != b { set(Self.code(a), Self.code(b), 0.5) } }
        }
        for letter in 0..<40 { costs[letter * 40 + letter] = 0 }
    }

    func substitution(_ typed: UInt8, _ intended: UInt8) -> Double {
        costs[Int(typed) * 40 + Int(intended)]
    }

    func missedCost(_ letter: UInt8, after previous: UInt8) -> Double {
        if letter == Self.vyun, previous == Self.vo { return Self.missedVyun }
        return letter == previous ? Self.doubledLetter : Self.missedLetter
    }

    private mutating func set(_ a: UInt8, _ b: UInt8, _ cost: Double) {
        costs[Int(a) * 40 + Int(b)] = min(cost, costs[Int(a) * 40 + Int(b)])
    }

    private static func code(_ letter: Character) -> UInt8 { ArmenianText.encode(String(letter))![0] }
}

extension KeyLayout {
    private static let rows: [(offset: Double, keys: [UInt16])] = [
        (0, [18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24]),
        (0.5, [12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30, 42]),
        (0.75, [0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39]),
        (1.25, [6, 7, 8, 9, 11, 45, 46, 43, 47, 44]),
    ]

    /// Pairs of letters whose keys touch, in both directions.
    func neighbouringLetters() -> [(UInt8, UInt8)] {
        var placed: [(code: UInt8, x: Double, y: Double)] = []
        for (y, row) in Self.rows.enumerated() {
            for (x, keyCode) in row.keys.enumerated() {
                if let base = keys[keyCode]?.base, let codes = ArmenianText.encode(base), codes.count == 1 {
                    placed.append((codes[0], Double(x) + row.offset, Double(y)))
                }
            }
        }
        return placed.flatMap { a in
            placed.filter { b in
                let dx = a.x - b.x, dy = a.y - b.y
                return a.code != b.code && dx * dx + dy * dy < 1.7
            }.map { (a.code, $0.code) }
        }
    }
}
