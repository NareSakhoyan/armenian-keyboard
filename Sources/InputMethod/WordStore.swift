import AppKit
import KeyboardCore

/// Loads the word files once and keeps the user's own words.
public final class WordStore {
    public static let shared = WordStore()

    /// Nil until loading finishes. Use on the main thread.
    private(set) var speller: Speller?

    private var loadedVersion: Date?
    private let folder: URL
    private var phraseSave: DispatchWorkItem?

    /// Each dialect keeps what it learned in files of its own, so words taught
    /// in one are not offered in the other.
    private var dialect: Dialect { speller?.dialect ?? Settings.dialect }
    private var personalFile: URL { folder.appendingPathComponent(dialect.filePrefix + "words.txt") }
    private var phrasesFile: URL { folder.appendingPathComponent(dialect.filePrefix + "phrases.txt") }

    init(folder: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Armenian Keyboard")) {
        self.folder = folder
    }

    /// Loads the words of the dialect chosen in the settings. `done` runs on the
    /// main thread once they are the ones in use.
    public func load(from bundle: Bundle = .main, then done: (() -> Void)? = nil) {
        let dialect = Settings.dialect
        DispatchQueue.global(qos: .userInitiated).async {
            guard let folder = bundle.resourceURL, let speller = Speller(resources: folder, dialect: dialect) else {
                return NSLog("Armenian Keyboard: word files are missing or damaged; suggestions are off")
            }
            DispatchQueue.main.async {
                self.use(speller)
                done?()
            }
        }
    }

    func use(_ speller: Speller) {
        saveNow() // what the words before these learned, into their own file
        self.speller = speller
        loadedVersion = nil
        speller.use(Settings.layout)
        speller.phrases = PhraseMemory(text: (try? String(contentsOf: phrasesFile, encoding: .utf8)) ?? "")
        refreshPersonalWords()
    }

    // MARK: Phrases

    /// Saves learned phrases a little later, so typing never waits for the disk.
    func phrasesChanged(saveAfter delay: Double = 10) {
        guard phraseSave == nil else { return }
        let save = DispatchWorkItem { [weak self] in
            self?.phraseSave = nil
            self?.savePhrases()
        }
        phraseSave = save
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: save)
    }

    /// Saves anything still waiting. Call before the keyboard quits.
    public func saveNow() {
        guard phraseSave != nil else { return }
        phraseSave?.cancel()
        phraseSave = nil
        savePhrases()
    }

    func forgetPhrases() {
        phraseSave?.cancel()
        phraseSave = nil
        speller?.phrases = PhraseMemory()
        // Both dialects', so that nothing learned is left behind.
        for dialect in Dialect.allCases {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(dialect.filePrefix + "phrases.txt"))
        }
    }

    private func savePhrases() {
        guard let speller else { return }
        let header = "# Words you often type together. Stays on this Mac.\n"
        do {
            try write(header + speller.phrases.text, to: phrasesFile)
        } catch {
            NSLog("Armenian Keyboard: could not save learned phrases: \(error)")
        }
    }

    /// Only the user's own account may read these files.
    private func write(_ text: String, to file: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }

    // MARK: Personal words

    /// Picks up edits the user made to the file.
    func refreshPersonalWords() {
        let version = try? FileManager.default.attributesOfItem(atPath: personalFile.path)[.modificationDate] as? Date
        guard let speller, version != loadedVersion else { return }
        loadedVersion = version
        speller.setPersonalWords(personalWords())
    }

    /// Remembers a word whose correction the user undid. Stays on this Mac.
    func learn(_ word: String) {
        var words = personalWords()
        guard words.insert(word).inserted else { return }
        save(words)
    }

    func openPersonalWords() {
        if !FileManager.default.fileExists(atPath: personalFile.path) { save([]) }
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        NSWorkspace.shared.open([personalFile], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
    }

    /// One word per line. Lines starting with # are ignored.
    private func personalWords() -> Set<String> {
        let text = (try? String(contentsOf: personalFile, encoding: .utf8)) ?? ""
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        return Set(lines.filter { !$0.isEmpty && !$0.hasPrefix("#") })
    }

    private func save(_ words: Set<String>) {
        let header = "# One word per line. These words are never corrected.\n"
        do {
            try write(header + words.sorted().map { $0 + "\n" }.joined(), to: personalFile)
        } catch {
            NSLog("Armenian Keyboard: could not save the personal dictionary: \(error)")
        }
    }
}
