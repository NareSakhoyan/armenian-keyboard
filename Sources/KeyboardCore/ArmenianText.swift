/// Helpers for Armenian letters. Words are handled as one byte per letter:
/// ա is 1, ֆ is 38 and և is 39.
public enum ArmenianText {
    /// ՛ ՜ ՞ are written inside words, after the stressed vowel.
    static let innerMarks: Set<Character> = ["\u{055B}", "\u{055C}", "\u{055E}"]

    public static func isLetter(_ character: Character) -> Bool {
        character.unicodeScalars.allSatisfy { (0x0531...0x0556).contains($0.value) || (0x0561...0x0587).contains($0.value) }
    }

    /// Lowercase letter codes, or nil if the word has anything but letters.
    static func encode(_ word: String) -> [UInt8]? {
        var codes: [UInt8] = []
        codes.reserveCapacity(word.utf16.count)
        for unit in word.utf16 {
            switch unit {
            case 0x0531...0x0556: codes.append(UInt8(unit - 0x0530))
            case 0x0561...0x0587: codes.append(UInt8(unit - 0x0560))
            default: return nil
            }
        }
        return codes
    }

    static func decode(_ codes: some Sequence<UInt8>) -> String {
        String(decoding: codes.map { UInt16($0) + 0x0560 }, as: UTF16.self)
    }

    /// և at the start of a capitalised word becomes Եվ.
    static func capitalized(_ word: String) -> String {
        guard let first = word.first else { return word }
        return (first == "և" ? "Եվ" : String(first).uppercased()) + word.dropFirst()
    }
}
