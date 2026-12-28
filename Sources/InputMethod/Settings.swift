import Foundation
import KeyboardCore

enum Settings {
    private static let defaults = UserDefaults.standard
    private static let correctKey = "CorrectsWords", appsKey = "SuggestionsByApp"

    /// Tab, arrows and Esc have their own jobs in these apps.
    private static let offByDefault: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty",
        "dev.warp.Warp-Stable", "net.kovidgoyal.kitty", "org.alacritty",
    ]

    /// True only the first time it is read.
    static func isFirstUse() -> Bool {
        if defaults.bool(forKey: "HasShownLayout") { return false }
        defaults.set(true, forKey: "HasShownLayout")
        return true
    }

    /// The setup window has already shown the layout and the main keys.
    static func skipFirstUse() { defaults.set(true, forKey: "HasShownLayout") }

    static var correctsWords: Bool {
        get { defaults.object(forKey: correctKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: correctKey) }
    }

    /// Remember which words the user types together.
    static var learnsPhrases: Bool {
        get { defaults.object(forKey: "LearnsPhrases") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "LearnsPhrases") }
    }

    /// Grey text after the caret, or always the list.
    static var showsInline: Bool {
        get { defaults.object(forKey: "ShowsInline") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "ShowsInline") }
    }

    /// ր on the R key and ռ on 8. Off at first, so the keys are where Windows has them.
    static var reOnR: Bool {
        get { defaults.bool(forKey: "ReOnR") }
        set { defaults.set(newValue, forKey: "ReOnR") }
    }

    /// Eastern Armenian, or Western Armenian in the classical spelling.
    static var dialect: Dialect {
        get { defaults.string(forKey: "Dialect").flatMap(Dialect.init) ?? .eastern }
        set { defaults.set(newValue.rawValue, forKey: "Dialect") }
    }

    static var layout: KeyLayout { (reOnR ? KeyLayout.reOnR : .easternPhonetic).speaking(dialect) }

    /// For fixing grey text that is misplaced in some app. Off unless set with:
    /// defaults write io.github.armkeyboard.inputmethod.ArmenianKeyboard LogsPlacement -bool YES
    /// Read it with: log show --last 5m --predicate 'subsystem == "io.github.armkeyboard"'
    static var logsPlacement: Bool { defaults.bool(forKey: "LogsPlacement") }

    static func suggestsWords(in app: String) -> Bool {
        (defaults.dictionary(forKey: appsKey)?[app] as? Bool) ?? !offByDefault.contains(app)
    }

    static func setSuggestsWords(_ on: Bool, in app: String) {
        var apps = defaults.dictionary(forKey: appsKey) ?? [:]
        apps[app] = on
        defaults.set(apps, forKey: appsKey)
    }
}
