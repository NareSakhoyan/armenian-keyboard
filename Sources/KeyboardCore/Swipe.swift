/// A place on the keyboard, in the keyboard's own points.
public struct SwipePoint: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    func distance(to other: SwipePoint) -> Double {
        let dx = x - other.x, dy = y - other.y
        return (dx * dx + dy * dy).squareRoot()
    }
}

/// A letter key and where its middle is.
public struct SwipeKey: Sendable {
    public var letter: Character
    public var middle: SwipePoint

    public init(letter: Character, middle: SwipePoint) {
        self.letter = letter
        self.middle = middle
    }

    /// The key that writes `text`, if a word can be drawn over it: a letter, or
    /// Western Armenian's «եւ», which stands here as և, the two written as one.
    public init?(writing text: String, middle: SwipePoint) {
        guard let letter = text.lowercased() == "եւ" ? "և" : text.count == 1 ? text.first : nil,
              ArmenianText.isLetter(letter) else { return nil }
        self.init(letter: letter, middle: middle)
    }
}

/// The line a finger drew over the keys, or the line a word would draw.
enum SwipeTrace {
    static func length(of line: [SwipePoint]) -> Double {
        zip(line, line.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
    }

    /// `count` points spread evenly along the line, ends included, so a slow
    /// stretch of the finger counts no more than a quick one.
    static func spread(_ line: [SwipePoint], count: Int) -> [SwipePoint] {
        guard let first = line.first, let last = line.last, count > 1 else { return line }
        let total = length(of: line)
        guard total > 0 else { return Array(repeating: first, count: count) }
        let step = total / Double(count - 1)
        var result = [first], walked = 0.0, next = step
        for (from, to) in zip(line, line.dropFirst()) {
            let piece = from.distance(to: to)
            while piece > 0, walked + piece >= next, result.count < count - 1 {
                let part = (next - walked) / piece
                result.append(SwipePoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part))
                next += step
            }
            walked += piece
        }
        while result.count < count - 1 { result.append(last) }
        result.append(last)
        return result
    }

    /// How far apart two lines of the same number of points run, on average.
    static func gap(_ one: [SwipePoint], _ other: [SwipePoint]) -> Double {
        zip(one, other).reduce(0) { $0 + $1.0.distance(to: $1.1) } / Double(max(1, min(one.count, other.count)))
    }

    /// The usual distance from one key to the next.
    static func keyWidth(of middles: [SwipePoint]) -> Double? {
        let nearest = middles.indices.compactMap { key in
            middles.indices.filter { $0 != key }.map { middles[key].distance(to: middles[$0]) }.min()
        }.sorted()
        return nearest.isEmpty ? nil : nearest[nearest.count / 2]
    }
}
