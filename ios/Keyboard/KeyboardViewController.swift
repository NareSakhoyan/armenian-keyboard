import KeyboardCore
import UIKit

/// The keyboard iOS shows. Letters go into the text field as they are tapped;
/// the typing engine shared with the Mac keyboard suggests and corrects.
final class KeyboardViewController: UIInputViewController {
    private let session = TypingSession()
    private let store = WordStore.shared
    private lazy var target = DocumentTarget(keyboard: self)

    private let bar = SuggestionBar()
    private let keys = KeysView()
    private let panel = SettingsView()
    private var settings = Settings() {
        didSet {
            guard settings != oldValue else { return }
            settings.save()
            apply()
        }
    }
    private var barHeight: NSLayoutConstraint?
    private var height: NSLayoutConstraint?

    private var lastShiftTap: TimeInterval = 0
    /// When Space typed a space, if it was the last key. Tells two quick taps from two spaces.
    private var lastSpace: TimeInterval = 0
    /// The last key was a tapped suggestion, which put a space after its word.
    private var addedSpace = false
    private var check: DispatchWorkItem?

    override func loadView() {
        view = ClickingView(frame: .zero, inputViewStyle: .keyboard)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // The keys come last, so a letter's preview can cover the suggestions.
        for part in [bar, keys] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        let barHeight = bar.heightAnchor.constraint(equalToConstant: 40)
        self.barHeight = barHeight
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: view.topAnchor),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            barHeight,
            keys.topAnchor.constraint(equalTo: bar.bottomAnchor),
            keys.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 1),
            keys.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -1),
            keys.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -2),
        ])

        panel.isHidden = true
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.topAnchor.constraint(equalTo: view.topAnchor),
            panel.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            panel.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        panel.onChange = { [weak self] in self?.settings = $0 }
        panel.onDone = { [weak self] in self?.showSettings(false) }
        panel.onForget = { [weak self] in self?.forgetWords() }
        bar.onSettings = { [weak self] in self?.showSettings(true) }
        apply()

        keys.onKey = { [weak self] in self?.press($0) }
        keys.onCaret = { [weak self] in self?.moveCaret(by: $0) }
        keys.onDeleteWord = { [weak self] in self?.deleteWord() }
        keys.onSwipe = { [weak self] in self?.swipe($0, over: $1) ?? false }
        keys.globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        bar.onChoose = { [weak self] in self?.choose($0) }

        session.onLearn = { [store] in store.learn($0) }
        session.onLearnPhrase = { [store] in store.phrasesChanged() }
        session.speller = store.speller
        store.onLoad = { [weak self] in
            self?.session.speller = self?.store.speller
            self?.refresh()
        }
        store.load()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        fitScreen()
        resync()
        // A field that asks for numbers gets them first.
        let numeric: [UIKeyboardType] = [.numberPad, .decimalPad, .numbersAndPunctuation, .phonePad]
        keys.page = numeric.contains(textDocumentProxy.keyboardType ?? .default) ? .numbers : .letters
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        followApp()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        fitScreen()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        store.save()
    }

    private func apply() {
        session.correctsWords = settings.correctsWords
        store.layout = settings.keys
        keys.layout = settings.keys
        if store.dialect != settings.dialect {
            // The words of the other dialect take a moment to load. Until then
            // the keys type without suggestions, and the old words are let go.
            session.caretMoved()
            session.speller = nil
            store.dialect = settings.dialect
            store.load()
        }
        keys.clicks = settings.clicks
        keys.swipes = settings.swipes
        refresh()
    }

    /// The settings take the place of the keys until they are closed.
    private func showSettings(_ shows: Bool) {
        panel.settings = settings
        if shows { panel.willShow() }
        panel.isHidden = !shows
        bar.isHidden = shows
        keys.isHidden = shows
        fitScreen()
    }

    /// Everything the keyboard learned from the user goes: the words whose
    /// corrections they undid, and which words they write after which.
    private func forgetWords() {
        session.caretMoved() // so a word just finished is not learned after all
        store.forget()
        refresh()
    }

    /// Five rows of keys need to be lower than the system's four.
    private func fitScreen() {
        let isWide = traitCollection.verticalSizeClass == .compact // a phone on its side
        // An iPad's floating keyboard is as narrow as a phone's, and is drawn like one.
        let width = view.bounds.width
        let isPad = traitCollection.userInterfaceIdiom == .pad && (width == 0 || width > 500)
        let screen = (view.window?.screen ?? UIScreen.main).bounds.size
        let bar: CGFloat, row: CGFloat
        if isPad {
            (bar, row) = screen.width > screen.height ? (50, 66) : (46, 56)
        } else {
            (bar, row) = isWide ? (30, 32) : (40, 44)
        }
        keys.isLarge = isPad
        // The settings are taller than the keys of an upright phone or iPad, and a
        // row nobody sees is a row nobody finds, so the keyboard grows while they
        // show. A phone on its side has no room to grow, and scrolls them.
        let keysHeight = bar + 5 * row + 2
        let total = panel.isHidden || isWide ? keysHeight : max(keysHeight, 350)
        if barHeight?.constant != bar { barHeight?.constant = bar }
        if let height {
            if height.constant != total { height.constant = total }
        } else {
            let height = view.heightAnchor.constraint(equalToConstant: total)
            height.priority = UILayoutPriority(999)
            height.isActive = true
            self.height = height
        }
    }

    // MARK: Changes this keyboard didn't make

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        followApp()
        if !target.matchesApp { resync() }
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        if !target.matchesApp { resync() }
    }

    /// Some apps ask for a dark keyboard while the phone is in light mode, and
    /// phones with a Home button need a key that switches keyboards.
    private func followApp() {
        overrideUserInterfaceStyle = textDocumentProxy.keyboardAppearance == .dark ? .dark : .unspecified
        // iOS only knows the answer once the keyboard is on screen.
        if view.window != nil { keys.showsGlobe = needsInputModeSwitchKey }
    }

    /// The caret is somewhere new, so the word and what came before it are read again.
    private func resync() {
        session.caretMoved()
        target.sync()
        refresh()
    }

    /// iOS reports the field's text a moment late. Once typing pauses, this makes
    /// sure the field holds what the keyboard thinks it typed.
    private func checkSoon() {
        check?.cancel()
        let check = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.session.isCorrectionWaiting {
                _ = self.session.finishWaitingCorrection(in: self.target, isLastTry: true)
            }
            if !self.target.matchesApp { self.resync() }
        }
        self.check = check
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: check)
    }

    // MARK: Keys

    private func press(_ key: Key) {
        let followsSuggestion = addedSpace, spaceBefore = lastSpace
        addedSpace = false
        lastSpace = 0
        switch key {
        case .text(let text):
            // "word," rather than "word ," after a tapped suggestion.
            if followsSuggestion, ",։.․՝;:!?)»".contains(text), target.before.hasSuffix(" ") {
                target.deleteBackward()
                session.caretMoved()
            }
            session.type(text, in: target)
        case .space:
            let now = Date.timeIntervalSinceReferenceDate
            // Two quick taps after a word end the sentence, as on the system keyboard.
            if !settings.endsSentences || now - spaceBefore > 0.5 || !session.endSentence(in: target) {
                session.type(" ", in: target)
                lastSpace = now
            }
            keys.page = .letters
        case .enter:
            session.endLine()
            target.insert("\n")
        case .delete:
            if !session.deleteBackward(in: target) { target.deleteBackward() }
        case .shift:
            return tapShift()
        case .show(let page):
            return keys.page = page
        case .globe:
            return advanceToNextInputMode()
        case .hide:
            return dismissKeyboard()
        }
        refresh()
        checkSoon()
    }

    private func choose(_ index: Int) {
        session.choose(index, in: target)
        addedSpace = true
        refresh()
        checkSoon()
    }

    /// A finger drew a word over the letters. It goes in with a space after it,
    /// like a tapped suggestion, and the bar offers what else the line could mean.
    private func swipe(_ line: [SwipePoint], over letters: [SwipeKey]) -> Bool {
        addedSpace = false
        lastSpace = 0
        guard session.swipe(line, over: letters, shift: keys.shift, in: target) else { return false }
        addedSpace = true
        refresh()
        checkSoon()
        return true
    }

    /// Delete slid leftwards. Where the app shares no text there is no word to
    /// find, so one character goes instead.
    private func deleteWord() {
        addedSpace = false
        lastSpace = 0
        if !session.deleteWord(in: target) {
            target.deleteBackward()
            session.caretMoved()
        }
        refresh()
        checkSoon()
    }

    private func moveCaret(by steps: Int) {
        addedSpace = false
        target.moveCaret(by: steps)
        session.caretMoved()
        refresh()
        checkSoon()
    }

    /// One tap for one capital, two quick taps for capitals until tapped again.
    private func tapShift() {
        let now = Date.timeIntervalSinceReferenceDate
        if keys.shift == .locked {
            keys.shift = .off
        } else if now - lastShiftTap < 0.4 {
            keys.shift = .locked
        } else {
            keys.shift = keys.shift == .off ? .once : .off
        }
        lastShiftTap = now
    }

    private func refresh() {
        bar.show(Array(session.suggestions.prefix(3)))
        if keys.shift != .locked { keys.shift = startsWithCapital ? .once : .off }
    }

    /// The field is empty or a sentence just ended, and the app wants capitals there.
    private var startsWithCapital: Bool {
        let before = target.before
        switch textDocumentProxy.autocapitalizationType ?? .sentences {
        case .none:
            return false
        case .allCharacters:
            return true
        case .words:
            return before.last.map { $0.isWhitespace } ?? true
        default:
            guard let last = before.last else { return true }
            if last.isNewline { return true }
            guard last == " " else { return false }
            return before.last { $0 != " " }.map { "։.!?…\n".contains($0) } ?? true
        }
    }
}

/// Lets the keys click like the system keyboard's.
private final class ClickingView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}
