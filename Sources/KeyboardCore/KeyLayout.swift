/// Modifier keys that change which character a key produces.
public struct KeyModifiers: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let shift = KeyModifiers(rawValue: 1 << 0)
    public static let option = KeyModifiers(rawValue: 1 << 1)
    public static let capsLock = KeyModifiers(rawValue: 1 << 2)
}

/// What one physical key types. `nil` layers are left to macOS.
public struct Key: Equatable, Sendable {
    public var base: String
    public var shift: String
    /// Used instead of `base` when Caps Lock is on. Only letters have one.
    public var caps: String?
    public var option: String?
    public var optionShift: String?
    /// True for the 1...0 keys, which digit lock affects.
    public var isDigitKey = false
}

/// Maps macOS virtual key codes (physical positions) to Armenian text.
public struct KeyLayout: Sendable {
    public var keys: [UInt16: Key]

    public func text(
        for keyCode: UInt16,
        modifiers: KeyModifiers = [],
        digitLock: Bool = false
    ) -> String? {
        guard let key = keys[keyCode] else { return nil }
        // Digit lock swaps the layers, so Option still reaches the letter.
        let wantsOptionLayer = modifiers.contains(.option) != (digitLock && key.isDigitKey)
        if wantsOptionLayer {
            return modifiers.contains(.shift) ? key.optionShift : key.option
        }
        if modifiers.contains(.shift) { return key.shift }
        if modifiers.contains(.capsLock), let caps = key.caps { return caps }
        return key.base
    }
}

extension KeyLayout {
    /// Windows "Armenian Phonetic", with these deliberate differences:
    /// - Shift+7 types ֏, and Shift+comma/period type « » (Linux `phonetic`)
    /// - Caps Lock + և types ԵՎ, since և has no single capital letter
    public static let easternPhonetic: KeyLayout = {
        func letter(_ lower: String, _ upper: String, _ option: String? = nil, _ optionShift: String? = nil) -> Key {
            Key(base: lower, shift: upper, caps: upper, option: option, optionShift: optionShift)
        }
        func symbol(_ base: String, _ shift: String, _ option: String, _ optionShift: String) -> Key {
            Key(base: base, shift: shift, option: option, optionShift: optionShift)
        }
        func digit(_ digit: String, _ symbol: String, _ lower: String, _ upper: String) -> Key {
            Key(base: lower, shift: upper, caps: upper, option: digit, optionShift: symbol, isDigitKey: true)
        }

        let separation = symbol("\u{055D}", "\u{055C}", "`", "~")
        return KeyLayout(keys: [
            // Number row
            50: separation,
            10: separation, // top-left key on ISO keyboards
            18: digit("1", "!", "է", "Է"),
            19: digit("2", "@", "թ", "Թ"),
            20: digit("3", "#", "փ", "Փ"),
            21: digit("4", "$", "ձ", "Ձ"),
            23: digit("5", "%", "ջ", "Ջ"),
            22: digit("6", "^", "ւ", "Ւ"),
            26: Key(base: "և", shift: "֏", caps: "ԵՎ", option: "7", optionShift: "&", isDigitKey: true),
            28: digit("8", "*", "ր", "Ր"),
            25: digit("9", "(", "չ", "Չ"),
            29: digit("0", ")", "ճ", "Ճ"),
            27: symbol("-", "—", "-", "_"),
            24: letter("ժ", "Ժ", "=", "+"),
            // Q row
            12: letter("ք", "Ք"),
            13: letter("ո", "Ո"),
            14: letter("ե", "Ե"),
            15: letter("ռ", "Ռ"),
            17: letter("տ", "Տ"),
            16: letter("ը", "Ը"),
            32: letter("ւ", "Ւ"),
            34: letter("ի", "Ի"),
            31: letter("օ", "Օ"),
            35: letter("պ", "Պ"),
            33: letter("խ", "Խ", "[", "{"),
            30: letter("ծ", "Ծ", "]", "}"),
            42: letter("շ", "Շ", "\\", "|"),
            // A row
            0: letter("ա", "Ա"),
            1: letter("ս", "Ս"),
            2: letter("դ", "Դ"),
            3: letter("ֆ", "Ֆ"),
            5: letter("գ", "Գ"),
            4: letter("հ", "Հ"),
            38: letter("յ", "Յ"),
            40: letter("կ", "Կ"),
            37: letter("լ", "Լ"),
            41: symbol(";", "\u{0589}", ";", ":"),
            39: symbol("\u{055B}", "\"", "'", "\""),
            // Z row
            6: letter("զ", "Զ"),
            7: letter("ղ", "Ղ"),
            8: letter("ց", "Ց"),
            9: letter("վ", "Վ"),
            11: letter("բ", "Բ"),
            45: letter("ն", "Ն"),
            46: letter("մ", "Մ"),
            43: symbol(",", "«", ",", "<"),
            47: symbol("\u{2024}", "»", ".", ">"),
            44: symbol("/", "\u{055E}", "/", "?"),
        ])
    }()

    /// The same keys for a dialect. The classical spelling has no և, so in Western
    /// Armenian that key types ե and ւ.
    public func speaking(_ dialect: Dialect) -> KeyLayout {
        guard dialect == .western else { return self }
        var layout = self
        for (code, key) in keys where key.base == "և" {
            layout.keys[code]?.base = "եւ"
            layout.keys[code]?.caps = "ԵՒ"
        }
        return layout
    }

    /// `easternPhonetic` with ր on R and ռ on 8, because ր is far more common
    /// (Linux `phonetic-alt`).
    public static let reOnR: KeyLayout = {
        var layout = easternPhonetic
        guard let r = layout.keys[15], let eight = layout.keys[28] else { return layout }
        // Only the letters move. Option + 8 still types 8.
        for (code, other) in [(UInt16(15), eight), (28, r)] {
            layout.keys[code]?.base = other.base
            layout.keys[code]?.shift = other.shift
            layout.keys[code]?.caps = other.caps
        }
        return layout
    }()
}
