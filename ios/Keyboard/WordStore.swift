import Foundation
import KeyboardCore

/// Loads the word files once and keeps the words and phrases the user teaches it.
/// Everything stays in the keyboard's own folder on this phone.
final class WordStore {
    static let shared = WordStore()

    /// Nil until loading finishes. Use on the main thread.
    private(set) var speller: Speller?
    /// Called on the main thread once the words are ready.
    var onLoad: (() -> Void)?
    /// The keys in use. Which letters are easily mistyped depends on them.
    var layout = TouchLayout.easternPhonetic { didSet { speller?.use(layout) } }
    /// Whose words to have. Call `load` after changing it.
    var dialect = Dialect.eastern

    private let folder: URL
    private var isLoading = false
    private var hasNewPhrases = false

    init(folder: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]) {
        self.folder = folder
    }

    /// Each dialect keeps what it learned in files of its own, so words taught
    /// in one are not offered in the other.
    private func personalFile(_ dialect: Dialect) -> URL { folder.appendingPathComponent(dialect.filePrefix + "words.txt") }
    private func phrasesFile(_ dialect: Dialect) -> URL { folder.appendingPathComponent(dialect.filePrefix + "phrases.txt") }

    /// Loads the dialect's words, unless they are the ones loaded. A keyboard has
    /// little memory, so the other dialect's words go first: nothing else may
    /// hold on to the old speller.
    func load(from bundle: Bundle = .main) {
        guard speller?.dialect != dialect, !isLoading else { return }
        save()
        speller = nil
        isLoading = true
        let dialect = dialect
        DispatchQueue.global(qos: .userInitiated).async {
            let speller = bundle.resourceURL.flatMap { Speller(resources: $0, dialect: dialect) }
            DispatchQueue.main.async {
                self.isLoading = false
                // The user chose the other dialect meanwhile.
                guard dialect == self.dialect else { return self.load(from: bundle) }
                guard let speller else { return NSLog("ԱԲԳ: word files are missing or damaged; suggestions are off") }
                speller.use(self.layout)
                // The bar has room for three, so a finished word still shows its
                // common longer ones: այստեղ, այսպես and այսօր after այս.
                speller.longerWordMargin = 110
                speller.setPersonalWords(self.personalWords(dialect))
                speller.phrases = PhraseMemory(text: self.read(self.phrasesFile(dialect)))
                self.speller = speller
                self.onLoad?()
            }
        }
    }

    /// Remembers a word whose correction the user undid.
    func learn(_ word: String) {
        guard let dialect = speller?.dialect else { return }
        var words = personalWords(dialect)
        guard words.insert(word).inserted else { return }
        write(words.sorted().map { $0 + "\n" }.joined(), to: personalFile(dialect))
    }

    func phrasesChanged() { hasNewPhrases = true }

    /// Call when the keyboard goes away, so typing never waits for the disk.
    func save() {
        guard hasNewPhrases, let speller else { return }
        hasNewPhrases = false
        write(speller.phrases.text, to: phrasesFile(speller.dialect))
    }

    /// Forgets every word and phrase the user taught the keyboard, in either
    /// dialect, now and on disk.
    func forget() {
        hasNewPhrases = false
        speller?.setPersonalWords([])
        speller?.phrases = PhraseMemory()
        let files = Dialect.allCases.flatMap { [personalFile($0), phrasesFile($0)] }
        for file in files where FileManager.default.fileExists(atPath: file.path) {
            do {
                try FileManager.default.removeItem(at: file)
            } catch {
                NSLog("ԱԲԳ: could not remove learned words: \(error)")
            }
        }
    }

    /// One word per line.
    private func personalWords(_ dialect: Dialect) -> Set<String> {
        Set(read(personalFile(dialect)).split(whereSeparator: \.isNewline).map(String.init))
    }

    private func read(_ file: URL) -> String {
        (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    }

    private func write(_ text: String, to file: URL) {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: file, atomically: true, encoding: .utf8)
        } catch {
            NSLog("ԱԲԳ: could not save learned words: \(error)")
        }
    }
}
