import Foundation

public struct WERResult: Equatable, Sendable, Codable {
    public var substitutions: Int
    public var deletions: Int
    public var insertions: Int
    public var referenceWords: Int
    public var errors: Int { substitutions + deletions + insertions }
    /// (S + D + I) / N. Pode passar de 1 quando o motor insere muitas palavras.
    public var wer: Double { referenceWords == 0 ? (insertions == 0 ? 0 : 1) : Double(errors) / Double(referenceWords) }
}

public enum WER {
    /// Distância de edição por palavras, com a contagem de substituições, remoções e inserções.
    public static func compute(reference: [String], hypothesis: [String]) -> WERResult {
        let n = reference.count, m = hypothesis.count
        if n == 0 { return WERResult(substitutions: 0, deletions: 0, insertions: m, referenceWords: 0) }
        if m == 0 { return WERResult(substitutions: 0, deletions: n, insertions: 0, referenceWords: n) }
        var cost = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        for i in 0...n { cost[i][0] = i }
        for j in 0...m { cost[0][j] = j }
        for i in 1...n {
            for j in 1...m {
                let same = reference[i - 1] == hypothesis[j - 1] ? 0 : 1
                cost[i][j] = min(cost[i - 1][j - 1] + same, cost[i - 1][j] + 1, cost[i][j - 1] + 1)
            }
        }
        var i = n, j = m, s = 0, d = 0, ins = 0
        while i > 0 || j > 0 {
            if i > 0, j > 0, cost[i][j] == cost[i - 1][j - 1] + (reference[i - 1] == hypothesis[j - 1] ? 0 : 1) {
                if reference[i - 1] != hypothesis[j - 1] { s += 1 }
                i -= 1; j -= 1
            } else if i > 0, cost[i][j] == cost[i - 1][j] + 1 {
                d += 1; i -= 1
            } else {
                ins += 1; j -= 1
            }
        }
        return WERResult(substitutions: s, deletions: d, insertions: ins, referenceWords: n)
    }

    public static func compute(referenceText: String, hypothesisText: String) -> WERResult {
        compute(reference: TextNormalizer.words(referenceText), hypothesis: TextNormalizer.words(hypothesisText))
    }
}
