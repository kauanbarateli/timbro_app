import Foundation

public struct SpeakerSegment: Equatable, Sendable, Codable {
    public var label: String
    public var start: Double
    public var end: Double
    public init(label: String, start: Double, end: Double) { self.label = label; self.start = start; self.end = end }
}

public struct DiarizationScore: Equatable, Sendable, Codable {
    /// Falantes de referência e grupos achados (todos, e só os com pelo menos 1 s de fala).
    public var referenceSpeakers: Int
    public var clustersFound: Int
    public var clustersOverOneSecond: Int
    /// Tempo de fala de referência avaliado (sem os trechos em que mais de uma pessoa fala).
    public var speechSeconds: Double
    public var correctSeconds: Double
    public var correctFraction: Double { speechSeconds == 0 ? 0 : correctSeconds / speechSeconds }
    /// Grupo atribuído a cada falante de referência pela melhor correspondência um a um.
    public var assignment: [String: String]
    /// Segundos por falante de referência e grupo ("" quando nenhum grupo cobre o trecho).
    public var confusion: [String: [String: Double]]
}

/// Pontua a diarização: tempo de fala no grupo certo, com a correspondência um a um entre falantes e grupos que
/// maximiza o tempo certo. Trechos em que mais de um falante de referência fala ao mesmo tempo ficam de fora.
public enum DiarizationScorer {
    public static func score(reference: [SpeakerSegment], hypothesis: [SpeakerSegment], step: Double = 0.01) -> DiarizationScore {
        let end = max(reference.map(\.end).max() ?? 0, hypothesis.map(\.end).max() ?? 0)
        let frames = Int((end / step).rounded(.up))
        var confusion: [String: [String: Double]] = [:]
        var speech = 0.0
        for f in 0..<max(frames, 0) {
            let t = (Double(f) + 0.5) * step
            let speakers = Set(reference.filter { $0.start <= t && t < $0.end }.map(\.label))
            guard speakers.count == 1, let speaker = speakers.first else { continue }
            let group = hypothesis.last { $0.start <= t && t < $0.end }?.label ?? ""
            confusion[speaker, default: [:]][group, default: 0] += step
            speech += step
        }
        let refLabels = Array(Set(reference.map(\.label))).sorted()
        let groupLabels = Array(Set(hypothesis.map(\.label))).sorted()
        var perGroup: [String: Double] = [:]
        for h in hypothesis { perGroup[h.label, default: 0] += max(0, h.end - h.start) }

        var best = 0.0
        var bestAssignment: [String: String] = [:]
        func search(_ i: Int, _ used: Set<String>, _ acc: Double, _ current: [String: String]) {
            if i == refLabels.count {
                if acc > best || bestAssignment.isEmpty { best = acc; bestAssignment = current }
                return
            }
            let speaker = refLabels[i]
            var options = groupLabels.filter { !used.contains($0) }
            options.append("")   // falante sem grupo próprio
            for g in options {
                var next = current
                if !g.isEmpty { next[speaker] = g }
                search(i + 1, g.isEmpty ? used : used.union([g]), acc + (g.isEmpty ? 0 : confusion[speaker]?[g] ?? 0), next)
            }
        }
        search(0, [], 0, [:])
        return DiarizationScore(referenceSpeakers: refLabels.count, clustersFound: groupLabels.count,
                                clustersOverOneSecond: perGroup.values.filter { $0 >= 1 }.count,
                                speechSeconds: speech, correctSeconds: best, assignment: bestAssignment, confusion: confusion)
    }
}
