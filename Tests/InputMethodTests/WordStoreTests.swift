import Foundation
import KeyboardCore
import Testing
@testable import InputMethod

@MainActor @Suite struct WordStoreTests {
    @Test func savesAndForgetsPhrases() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Resources")
        let file = folder.appendingPathComponent("phrases.txt")

        let store = WordStore(folder: folder)
        store.use(Speller(resources: resources)!)
        store.speller!.phrases = PhraseMemory(text: "բարև\tջան\t3\n")
        store.phrasesChanged(saveAfter: 0)
        try await Task.sleep(nanoseconds: 300_000_000)
        #expect(try String(contentsOf: file, encoding: .utf8).hasSuffix("\nբարև\tջան\t3\n"))
        #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o600)

        let next = WordStore(folder: folder)
        next.use(Speller(resources: resources)!)
        #expect(next.speller!.phrases.isEmpty == false)
        next.forgetPhrases()
        #expect(next.speller!.phrases.isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.path) == false)
    }
}
