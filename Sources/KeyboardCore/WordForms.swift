import Foundation

/// Answers "is this a correctly spelled word?" from forms.dawg.
/// The format is described in tools/build_lexicon.py.
public final class WordForms {
    private let edges: [UInt32]
    private let root: Int

    public init?(contentsOf url: URL) {
        guard let data = try? Data(contentsOf: url), data.count >= 12, data.prefix(8) == Data("HYDAWG1\0".utf8) else {
            return nil
        }
        let values = data.dropFirst(8).withUnsafeBytes { bytes in
            stride(from: 0, to: bytes.count - 3, by: 4).map {
                UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: $0, as: UInt32.self))
            }
        }
        root = Int(values[0])
        edges = Array(values.dropFirst())
        // Every link must stay inside the file, so lookups can't run off the end.
        guard root < edges.count, edges.last.map({ $0 & 0x80 != 0 }) == true,
              edges.allSatisfy({ Int($0 >> 8) < edges.count }) else { return nil }
    }

    func contains(_ codes: [UInt8]) -> Bool {
        var node = root
        for (position, code) in codes.enumerated() {
            guard node != 0 else { return false }
            while edges[node] & 0x3F != code {
                if edges[node] & 0x80 != 0 { return false }
                node += 1
            }
            if position == codes.count - 1 { return edges[node] & 0x40 != 0 }
            node = Int(edges[node] >> 8)
        }
        return false
    }
}
