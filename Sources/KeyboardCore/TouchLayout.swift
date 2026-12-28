/// The keys of an on-screen keyboard: rows of what each key types.
public struct TouchLayout: Sendable {
    public enum Shift: Sendable { case off, once, locked }

    /// Lowercase. The last row shares its line with Shift and Delete.
    public var letters: [[String]]
    public var numbers: [[String]]
    public var symbols: [[String]]
    /// What a key offers when it is held, besides what it types.
    public var more: [String: [String]] = [:]

    /// The digit a key of the top letter row stands for. That row is where other
    /// keyboards have their numbers.
    public func digit(for key: String) -> String? {
        guard let place = letters.first?.firstIndex(of: key), place < 10 else { return nil }
        return String((place + 1) % 10)
    }

    /// What a held key offers, the first being the one above the key. On the
    /// letter page the top row offers its digit before anything else.
    public func held(_ key: String, onLetters: Bool) -> [String] {
        (onLetters ? digit(for: key).map { [$0] } ?? [] : []) + (more[key] ?? [])
    }

    /// The same keys for a dialect. The classical spelling has no և, so in Western
    /// Armenian that key types ե and ւ.
    public func speaking(_ dialect: Dialect) -> TouchLayout {
        guard dialect == .western else { return self }
        var layout = self
        layout.letters = letters.map { row in row.map { $0 == "և" ? "եւ" : $0 } }
        return layout
    }

    /// What a letter key types with Shift.
    public static func text(for key: String, shift: Shift) -> String {
        switch shift {
        case .off: return key
        // և has no capital of its own, and it is not written ԵՒ as Unicode has it.
        case .once: return key == "և" ? "Եվ" : key.prefix(1).uppercased() + key.dropFirst()
        case .locked: return key == "և" ? "ԵՎ" : key.uppercased()
        }
    }

    /// The Mac layout refitted to a phone: the number row's letters on top, and
    /// խ ծ շ moved in from the bracket keys.
    public static let easternPhonetic = TouchLayout(
        letters: [
            ["է", "թ", "փ", "ձ", "ջ", "և", "ր", "չ", "ճ", "ժ"],
            ["ք", "ո", "ե", "ռ", "տ", "ը", "ւ", "ի", "օ", "պ"],
            ["ա", "ս", "դ", "ֆ", "գ", "հ", "յ", "կ", "լ", "խ", "ծ"],
            ["զ", "ղ", "ց", "վ", "բ", "ն", "մ", "շ"],
        ],
        numbers: numberPage, symbols: symbolPage, more: heldKeys
    )

    /// The typewriter layout of Windows and of keyboards sold in Armenia. Its
    /// number row keeps its letters and marks, with և where the signs that have
    /// keys of their own were.
    public static let typewriter = TouchLayout(
        letters: [
            ["\u{055D}", "ֆ", "ձ", "\u{055E}", "\u{2024}", "\u{055B}", "օ", "է", "ղ", "և"],
            ["ճ", "փ", "բ", "ս", "մ", "ո", "ւ", "կ", "ը", "թ", "ծ", "ց"],
            ["ջ", "վ", "գ", "ե", "ա", "ն", "ի", "տ", "հ", "պ", "ր"],
            ["ժ", "դ", "չ", "յ", "զ", "լ", "ք", "խ", "շ", "ռ"],
        ],
        numbers: numberPage, symbols: symbolPage, more: heldKeys
    )

    private static let numberPage = [
        ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
        ["-", "/", ":", ";", "(", ")", "֏", "«", "»", "\""],
        ["։", ",", "\u{2024}", "\u{055D}", "\u{055E}", "\u{055C}", "\u{055B}"],
    ]

    private static let symbolPage = [
        ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="],
        ["_", "\\", "|", "~", "<", ">", "$", "€", "&", "@"],
        [".", "?", "!", "'", "…", "\u{058A}", "•"],
    ]

    private static let heldKeys = marked("աեէըիոօւ").merging([
        ",": ["\u{055D}", "\u{2024}", ";"],
        // The full stop gathers the signs a sentence may need. The keyboard shows
        // them in two rows: the Armenian ones nearest the finger, the rest above.
        "։": ["\u{055D}", "\u{2024}", "\u{055E}", "\u{055C}", "\u{055B}", ".", "?", "!", "…", ":"],
        "-": ["–", "—", "\u{058A}"],
        "«": ["“", "„"],
        "»": ["”"],
        "\"": ["“", "”", "„"],
        "֏": ["$", "€", "£", "₽"],
        "0": ["°"],
        "?": ["\u{055E}", "¿"],
        "!": ["\u{055C}", "¡"],
        "'": ["\u{055A}", "’"],
        "%": ["‰"],
    ]) { $1 }

    /// ՞ ՜ ՛ are written after a word's stressed vowel, so each vowel offers them.
    private static func marked(_ vowels: String) -> [String: [String]] {
        var more: [String: [String]] = [:]
        for vowel in vowels {
            more[String(vowel)] = ["\u{055E}", "\u{055C}", "\u{055B}"].map { "\(vowel)\($0)" }
        }
        return more
    }

    /// Pairs of letters whose keys touch, in both directions.
    /// The middle of every key of the letter page on a keyboard this wide, for
    /// testing and measuring swipes. The keyboard itself knows where it drew them.
    func letterKeys(width: Double, rowHeight: Double) -> [SwipeKey] {
        let widest = Double(letters.map(\.count).max() ?? 0)
        var keys: [SwipeKey] = []
        for (y, row) in letters.enumerated() {
            // Rows fill the width, except the last, which sits between Shift and Delete.
            let side = y == letters.count - 1 ? (widest - Double(row.count)) / 2 : 0
            let unit = width / (Double(row.count) + 2 * side)
            for (x, key) in row.enumerated() {
                let middle = SwipePoint(x: (side + Double(x) + 0.5) * unit, y: (Double(y) + 0.5) * rowHeight)
                if let key = SwipeKey(writing: key, middle: middle) { keys.append(key) }
            }
        }
        return keys
    }

    func neighbouringLetters() -> [(UInt8, UInt8)] {
        let widest = Double(letters.map(\.count).max() ?? 0)
        var placed: [(code: UInt8, x: Double, y: Double)] = []
        for (y, row) in letters.enumerated() {
            // Rows fill the width, except the last, which sits between Shift and Delete.
            let isLast = y == letters.count - 1
            let width = isLast ? 1 : widest / Double(row.count)
            let start = isLast ? (widest - Double(row.count)) / 2 : 0
            for (x, key) in row.enumerated() {
                guard let codes = ArmenianText.encode(key), codes.count == 1 else { continue }
                placed.append((codes[0], start + (Double(x) + 0.5) * width, Double(y)))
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
