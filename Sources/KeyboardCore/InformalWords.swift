import Foundation

/// Slang and loanwords that dictionaries leave out, from informal.txt.
/// They are never corrected, with or without a case ending.
public final class InformalWords {
    /// Where these words rank among suggestions (100 × log10 of frequency).
    static let score = 330

    let words: Set<String>

    private static let endings = [
        "", "ը", "ն", "ս", "դ", "ի", "ին", "ից", "ով", "ում",
        "եր", "երը", "երի", "երին", "երից", "երով", "երում", "երս", "երդ",
        "ներ", "ները", "ների", "ներին", "ներից", "ներով", "ներում", "ներս", "ներդ",
        "իս", "իդ", "ինս", "ինդ", "իցս", "իցդ", "ովս", "ովդ", "ումս", "ումդ",
    ]

    /// No words at all, for a dialect that has no such list yet.
    init() { words = [] }

    public init?(contentsOf url: URL) {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let lines = text.split(whereSeparator: \.isNewline).filter { !$0.hasPrefix("#") }
        words = Set(lines.flatMap { $0.split(separator: " ") }.map(String.init))
    }

    func contains(_ word: String) -> Bool {
        Self.endings.contains { word.hasSuffix($0) && words.contains(String(word.dropLast($0.count))) }
    }
}
