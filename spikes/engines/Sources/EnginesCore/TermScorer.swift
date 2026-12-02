import Foundation

public struct TermScore: Equatable, Sendable, Codable {
    public struct Entry: Equatable, Sendable, Codable {
        public var term: String
        public var inReference: Int
        public var recognized: Int
    }
    public var entries: [Entry]
    public var total: Int { entries.reduce(0) { $0 + $1.inReference } }
    public var recognizedTotal: Int { entries.reduce(0) { $0 + $1.recognized } }
    public var fraction: Double { total == 0 ? 1 : Double(recognizedTotal) / Double(total) }
    public var missed: [String] { entries.filter { $0.recognized < $0.inReference }.map(\.term) }
}

/// Acerto de nomes e termos do roteiro. Sem acentos e sem diferença de maiúsculas: o que conta é a palavra
/// ter sido reconhecida, como "Markdown" e não "mark down".
public enum TermScorer {
    public static func score(terms: [String], referenceText: String, hypothesisText: String) -> TermScore {
        let ref = TextNormalizer.foldedWords(referenceText)
        let hyp = TextNormalizer.foldedWords(hypothesisText)
        let entries = terms.map { term -> TermScore.Entry in
            let words = TextNormalizer.foldedWords(term)
            let inRef = occurrences(of: words, in: ref)
            let inHyp = occurrences(of: words, in: hyp)
            return TermScore.Entry(term: term, inReference: inRef, recognized: min(inRef, inHyp))
        }
        return TermScore(entries: entries.filter { $0.inReference > 0 })
    }

    static func occurrences(of needle: [String], in haystack: [String]) -> Int {
        guard !needle.isEmpty, haystack.count >= needle.count else { return 0 }
        var count = 0
        for start in 0...(haystack.count - needle.count) where Array(haystack[start..<start + needle.count]) == needle { count += 1 }
        return count
    }
}
