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

    private let personalFile: URL, phrasesFile: URL
    private var isLoading = false
    private var hasNewPhrases = false

    init(folder: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]) {
        personalFile = folder.appendingPathComponent("words.txt")
        phrasesFile = folder.appendingPathComponent("phrases.txt")
    }

    func load(from bundle: Bundle = .main) {
        guard speller == nil, !isLoading else { return }
        isLoading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let speller = bundle.resourceURL.flatMap { Speller(resources: $0) }
            DispatchQueue.main.async {
                self.isLoading = false
                guard let speller else { return NSLog("ԱԲԳ: word files are missing or damaged; suggestions are off") }
                speller.use(self.layout)
                // The bar has room for three, so a finished word still shows its
                // common longer ones: այստեղ, այսպես and այսօր after այս.
                speller.longerWordMargin = 110
                speller.setPersonalWords(self.personalWords())
                speller.phrases = PhraseMemory(text: self.read(self.phrasesFile))
                self.speller = speller
                self.onLoad?()
            }
        }
    }

    /// Remembers a word whose correction the user undid.
    func learn(_ word: String) {
        var words = personalWords()
        guard words.insert(word).inserted else { return }
        write(words.sorted().map { $0 + "\n" }.joined(), to: personalFile)
    }

    func phrasesChanged() { hasNewPhrases = true }

    /// Call when the keyboard goes away, so typing never waits for the disk.
    func save() {
        guard hasNewPhrases, let speller else { return }
        hasNewPhrases = false
        write(speller.phrases.text, to: phrasesFile)
    }

    /// Forgets every word and phrase the user taught the keyboard, now and on disk.
    func forget() {
        hasNewPhrases = false
        speller?.setPersonalWords([])
        speller?.phrases = PhraseMemory()
        for file in [personalFile, phrasesFile] where FileManager.default.fileExists(atPath: file.path) {
            do {
                try FileManager.default.removeItem(at: file)
            } catch {
                NSLog("ԱԲԳ: could not remove learned words: \(error)")
            }
        }
    }

    /// One word per line.
    private func personalWords() -> Set<String> {
        Set(read(personalFile).split(whereSeparator: \.isNewline).map(String.init))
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
