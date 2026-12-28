import AppKit
import InputMethodKit
import KeyboardCore

/// One instance per text field session. macOS creates it by name, from Info.plist.
@objc(ArmenianInputController)
public final class ArmenianInputController: IMKInputController {
    /// Shared so digit lock stays the same when moving between text fields.
    static var digitLock = false
    private static weak var active: ArmenianInputController?

    let session = TypingSession()
    private var optionTaps = DoubleTapDetector()
    private var suggestionUpdate: DispatchWorkItem?
    private var correctionRetries: [DispatchWorkItem] = []
    private var caretWatch: Timer?

    private static let optionKeyCodes: Set<UInt16> = [58, 61]

    // MARK: Session

    public override func activateServer(_ sender: Any!) {
        Self.active = self
        Self.watchMouse
        session.caretMoved()
        WordStore.shared.refreshPersonalWords()
        session.speller = WordStore.shared.speller
        session.onLearn = { WordStore.shared.learn($0) }
        session.onLearnPhrase = { WordStore.shared.phrasesChanged() }
        optionTaps.reset()
        applySettings(for: sender as? IMKTextInput)
        // Gives keys we don't handle, such as ⌘C and ⌘1, their Latin meaning.
        (sender as? IMKTextInput)?.overrideKeyboard(withKeyboardNamed: "com.apple.keylayout.ABC")
    }

    public override func deactivateServer(_ sender: Any!) {
        // A new text field may already have become active.
        if Self.active === self || Self.active == nil {
            hideSuggestions()
            DigitLockBadge.shared.hide()
        }
        session.caretMoved()
    }

    public override func hidePalettes() {
        hideSuggestions()
        super.hidePalettes()
    }

    /// A click can move the caret, and scrolling moves the text under the grey
    /// letters. macOS doesn't tell input methods about either.
    private static let watchMouse: Void = {
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .scrollWheel]) { event in
            guard let active else { return }
            if event.type == .scrollWheel {
                guard InlineSuggestion.shared.isVisible, let client = active.client() else { return }
                active.hideSuggestions()
                active.showSuggestions(for: client, after: 0.25)
            } else {
                active.session.caretMoved()
                active.hideSuggestions()
            }
        }
    }()

    private func applySettings(for client: IMKTextInput?) {
        let app = client?.bundleIdentifier() ?? ""
        session.suggestsWords = Settings.suggestsWords(in: app)
        session.correctsWords = session.suggestsWords && Settings.correctsWords
        session.learnsPhrases = Settings.learnsPhrases
        session.layout = Settings.layout
    }

    // MARK: Keys

    public override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask([.keyDown, .flagsChanged]).rawValue)
    }

    public override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event else { return false }
        switch event.type {
        case .flagsChanged:
            modifierChanged(event, client: sender)
            return false
        case .keyDown:
            optionTaps.reset()
            return keyPressed(event, client: sender)
        default:
            return false
        }
    }

    private func keyPressed(_ event: NSEvent, client sender: Any!) -> Bool {
        guard let client = sender as? IMKTextInput else { return false }
        defer {
            showSuggestions(for: client)
            if session.isCorrectionWaiting { finishCorrection(for: client) }
        }

        let flags = event.modifierFlags
        if !flags.isDisjoint(with: [.command, .control]) {
            session.caretMoved()
            return false
        }

        var modifiers: KeyModifiers = []
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.capsLock) { modifiers.insert(.capsLock) }

        if Settings.isFirstUse() { LayoutWindow.shared.show() }
        if session.speller == nil { session.speller = WordStore.shared.speller }
        return session.press(
            event.keyCode,
            modifiers: modifiers,
            digitLock: Self.digitLock,
            in: ClientTextTarget(client: client)
        )
    }

    // MARK: Showing suggestions

    /// Waits for a short pause, so looking up words never slows typing down.
    private func showSuggestions(for client: IMKTextInput, after delay: Double = 0.04) {
        suggestionUpdate?.cancel()
        caretWatch?.invalidate()
        guard session.isInWord else { return hideSuggestions() }
        InlineSuggestion.shared.follow(session.word)
        let update = DispatchWorkItem { [weak self] in
            guard let self, Self.active === self || Self.active == nil else { return }
            self.presentSuggestions(for: client)
        }
        suggestionUpdate = update
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: update)
    }

    private func presentSuggestions(for client: IMKTextInput) {
        guard !session.suggestions.isEmpty else { return hideSuggestions() }
        if Settings.showsInline, let rest = session.inlineCompletion,
           let placement = client.inlinePlacement(after: session.word, for: rest) {
            SuggestionPanel.shared.hide()
            InlineSuggestion.shared.show(rest, after: session.word, at: placement)
            watchCaret(of: client)
        } else {
            InlineSuggestion.shared.hide()
            SuggestionPanel.shared.show(session.suggestions, selected: session.selectedIndex, near: client.caretRect())
        }
    }

    /// Takes the grey text away if the line moves, for example with its window,
    /// and puts it back once the caret has settled.
    private func watchCaret(of client: IMKTextInput) {
        caretWatch?.invalidate()
        caretWatch = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] timer in
            guard let self, let expected = InlineSuggestion.shared.placement?.caret else { return timer.invalidate() }
            let caret = client.caretRect()
            if abs(caret.minX - expected.minX) > 1 || abs(caret.minY - expected.minY) > 1 {
                InlineSuggestion.shared.hide()
                self.showSuggestions(for: client, after: 0.15)
            }
        }
    }

    private func hideSuggestions() {
        suggestionUpdate?.cancel()
        caretWatch?.invalidate()
        InlineSuggestion.shared.hide()
        SuggestionPanel.shared.hide()
    }

    /// Retries a correction for apps that report their text late.
    private func finishCorrection(for client: IMKTextInput) {
        let delays = [0.05, 0.12, 0.25, 0.5]
        correctionRetries.forEach { $0.cancel() }
        correctionRetries = delays.map { delay in
            let retry = DispatchWorkItem { [weak self] in
                _ = self?.session.finishWaitingCorrection(
                    in: ClientTextTarget(client: client), isLastTry: delay == delays.last
                )
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: retry)
            return retry
        }
    }

    private func modifierChanged(_ event: NSEvent, client: Any!) {
        let others: NSEvent.ModifierFlags = [.command, .control, .shift]
        guard Self.optionKeyCodes.contains(event.keyCode), event.modifierFlags.isDisjoint(with: others) else {
            optionTaps.reset()
            return
        }
        if event.modifierFlags.contains(.option) {
            optionTaps.keyDown(at: event.timestamp)
        } else if optionTaps.keyUp(at: event.timestamp) {
            setDigitLock(!Self.digitLock, client: client as? IMKTextInput)
        }
    }

    private func setDigitLock(_ on: Bool, client: IMKTextInput?) {
        Self.digitLock = on
        DigitLockBadge.shared.show(on ? "123" : "ԱԲԳ", near: client?.caretRect() ?? .zero)
    }

    // MARK: Menu

    public override func menu() -> NSMenu! {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, on: Bool = false) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.state = on ? .on : .off
            menu.addItem(item)
        }

        add("Show Keyboard Layout", #selector(showLayout(_:)))
        add("Digit Lock (double-tap Option)", #selector(toggleDigitLock(_:)), on: Self.digitLock)
        add("ր on the R Key, ռ on 8", #selector(toggleReOnR(_:)), on: Settings.reOnR)
        add("Western Armenian (Classical Spelling)", #selector(toggleWestern(_:)), on: Settings.dialect == .western)
        menu.addItem(.separator())
        if let app = client()?.bundleIdentifier() {
            let name = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app)
                .map { FileManager.default.displayName(atPath: $0.path) } ?? "This App"
            add("Suggestions in \(name)", #selector(toggleSuggestions(_:)), on: Settings.suggestsWords(in: app))
        }
        add("Show Suggestions in the Text", #selector(toggleInline(_:)), on: Settings.showsInline)
        add("Correct Spelling Automatically", #selector(toggleCorrections(_:)), on: Settings.correctsWords)
        menu.addItem(.separator())
        add("Learn Phrases I Use", #selector(toggleLearning(_:)), on: Settings.learnsPhrases)
        add("Forget Learned Phrases…", #selector(forgetPhrases(_:)))
        add("Edit Personal Dictionary…", #selector(editDictionary(_:)))
        return menu
    }

    @objc private func showLayout(_ sender: Any?) { LayoutWindow.shared.show() }

    @objc private func toggleDigitLock(_ sender: Any?) { setDigitLock(!Self.digitLock, client: client()) }

    @objc func toggleReOnR(_ sender: Any?) {
        Settings.reOnR.toggle()
        session.layout = Settings.layout
        WordStore.shared.speller?.use(Settings.layout)
        LayoutWindow.shared.refresh()
    }

    /// Western Armenian has its own words and writes եւ where Eastern has և.
    @objc func toggleWestern(_ sender: Any?) {
        Settings.dialect = Settings.dialect == .western ? .eastern : .western
        session.caretMoved()
        session.layout = Settings.layout
        LayoutWindow.shared.refresh()
        hideSuggestions()
        // The other words take a moment to load. Other apps' sessions get them
        // when they next become active.
        WordStore.shared.load { [weak self] in self?.session.speller = WordStore.shared.speller }
    }

    @objc private func toggleSuggestions(_ sender: Any?) {
        guard let app = client()?.bundleIdentifier() else { return }
        Settings.setSuggestsWords(!Settings.suggestsWords(in: app), in: app)
        applySettings(for: client())
    }

    @objc private func toggleInline(_ sender: Any?) {
        Settings.showsInline.toggle()
        hideSuggestions()
    }

    @objc private func toggleCorrections(_ sender: Any?) {
        Settings.correctsWords.toggle()
        applySettings(for: client())
    }

    @objc private func toggleLearning(_ sender: Any?) {
        Settings.learnsPhrases.toggle()
        applySettings(for: client())
    }

    @objc private func forgetPhrases(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "Forget all learned phrases?"
        alert.informativeText = "Suggestions will no longer use what you typed before. This can't be undone."
        alert.addButton(withTitle: "Forget")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { WordStore.shared.forgetPhrases() }
    }

    @objc private func editDictionary(_ sender: Any?) { WordStore.shared.openPersonalWords() }
}
