import Foundation
import KeyboardCore

/// What the user chose in the keyboard's settings. The choices are kept in the
/// keyboard's own folder, which it can use without Full Access.
struct Settings: Equatable {
    enum Layout: String, CaseIterable {
        case phonetic, typewriter

        var keys: TouchLayout {
            switch self {
            case .phonetic: return .easternPhonetic
            case .typewriter: return .typewriter
            }
        }
    }

    /// Eastern Armenian, or Western Armenian in the classical spelling.
    var dialect: Dialect
    var layout: Layout
    /// The chosen keys as the dialect writes them.
    var keys: TouchLayout { layout.keys.speaking(dialect) }
    /// Space fixes a misspelled word.
    var correctsWords: Bool
    /// Two quick spaces after a word type «։».
    var endsSentences: Bool
    /// Sliding a finger over the letters writes a whole word.
    var swipes: Bool
    /// The keys click, if the phone's keyboard clicks are on.
    var clicks: Bool

    init(from defaults: UserDefaults = .standard) {
        swipes = defaults.object(forKey: "swipes") as? Bool ?? true
        dialect = defaults.string(forKey: "dialect").flatMap(Dialect.init) ?? .eastern
        layout = defaults.string(forKey: "layout").flatMap(Layout.init) ?? .phonetic
        correctsWords = defaults.object(forKey: "correctsWords") as? Bool ?? true
        endsSentences = defaults.object(forKey: "endsSentences") as? Bool ?? true
        clicks = defaults.object(forKey: "clicks") as? Bool ?? true
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(dialect.rawValue, forKey: "dialect")
        defaults.set(layout.rawValue, forKey: "layout")
        defaults.set(correctsWords, forKey: "correctsWords")
        defaults.set(endsSentences, forKey: "endsSentences")
        defaults.set(clicks, forKey: "clicks")
        defaults.set(swipes, forKey: "swipes")
    }
}
