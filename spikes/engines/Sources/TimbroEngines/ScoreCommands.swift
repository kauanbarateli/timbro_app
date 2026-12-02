import EnginesCore
import Foundation

private struct Roteiro: Decodable { var termos: [String] }
private struct TruthTurn: Decodable { var pessoa: String; var inicio: Double; var fim: Double }

private func decode<T: Decodable>(_ type: T.Type, from url: URL) throws -> T {
    try JSONDecoder().decode(type, from: Data(contentsOf: url))
}

private func pct(_ v: Double) -> String { String(format: "%.1f%%", v * 100) }

/// `1voz-ruido.caf` usa a referência `1voz.txt`: o ruído muda o áudio, não o que foi dito.
private func referenceURL(forAudio path: String) -> URL {
    let url = URL(fileURLWithPath: path)
    var stem = url.deletingPathExtension().lastPathComponent
    if stem.hasSuffix("-ruido") { stem = String(stem.dropLast("-ruido".count)) }
    return url.deletingLastPathComponent().appendingPathComponent(stem + ".txt")
}

enum ScoreCommand {
    static func run(_ rest: [String]) throws {
        let args = try Arguments(rest, flagNames: ["json"])
        let roteiro = try decode(Roteiro.self, from: expand(try args.required("roteiro")))
        guard !args.positional.isEmpty else { throw CLIError("passe um ou mais resultados .json de motor") }

        var rows: [String] = []
        var details: [String] = []
        for path in args.positional {
            let run = try decode(EngineRun.self, from: expand(path))
            let refURL = args.value("ref").map(expand) ?? referenceURL(forAudio: run.audio)
            let reference = try String(contentsOf: refURL, encoding: .utf8)
            let wer = WER.compute(referenceText: reference, hypothesisText: run.text)
            let terms = TermScorer.score(terms: roteiro.termos, referenceText: reference, hypothesisText: run.text)
            let audio = URL(fileURLWithPath: run.audio).deletingPathExtension().lastPathComponent
            rows.append(
                "| \(run.engine) \(run.model) | \(audio) | \(pct(wer.wer)) | \(wer.substitutions)/\(wer.deletions)/\(wer.insertions) "
                    + "| \(terms.recognizedTotal)/\(terms.total) | \(String(format: "%.3f", run.realTimeFactor)) "
                    + "| \(String(format: "%.0f", run.peakFootprintMB)) | \(run.peakSystemDeltaMB.map { String(format: "%.0f", $0) } ?? "-") "
                    + "| \(String(format: "%.0f", run.modelSizeMB)) |")
            if !terms.missed.isEmpty { details.append("\(run.engine) \(run.model) · \(audio): erros em \(terms.missed.joined(separator: ", "))") }
        }
        print("| Motor e modelo | Faixa | WER | S/D/I | Termos | Fator de tempo real | Pico do processo (MB) | Variação do sistema (MB) | Modelo (MB) |")
        print("|---|---|---|---|---|---|---|---|---|")
        rows.forEach { print($0) }
        if !details.isEmpty {
            print("")
            details.forEach { print($0) }
        }
    }
}

enum ScoreDiarCommand {
    static func run(_ rest: [String]) throws {
        let args = try Arguments(rest)
        let hyp = try decode(DiarizationRun.self, from: expand(try args.required("hyp")))
        let truth = try decode([TruthTurn].self, from: expand(try args.required("truth")))
        let reference = truth.map { SpeakerSegment(label: $0.pessoa, start: $0.inicio, end: $0.fim) }
        let score = DiarizationScorer.score(reference: reference, hypothesis: hyp.segments)
        let audio = URL(fileURLWithPath: hyp.audio).deletingPathExtension().lastPathComponent
        print("""
            diarização \(hyp.engine) · \(audio)
              falantes de referência: \(score.referenceSpeakers) · grupos achados: \(score.clustersFound) (\(score.clustersOverOneSecond) com mais de 1 s)
              fala no grupo certo: \(pct(score.correctFraction)) de \(String(format: "%.1f", score.speechSeconds)) s avaliados
              correspondência: \(score.assignment.sorted { $0.key < $1.key }.map { "\($0.key)→\($0.value)" }.joined(separator: ", "))
              fator de tempo real \(String(format: "%.3f", hyp.realTimeFactor)) · pico \(mb(hyp.peakFootprintMB)) · modelos \(mb(hyp.modelSizeMB))
            """)
        for speaker in score.confusion.keys.sorted() {
            let row = score.confusion[speaker, default: [:]].sorted { $0.key < $1.key }
                .map { "\($0.key.isEmpty ? "(sem grupo)" : $0.key) \(String(format: "%.1f", $0.value)) s" }.joined(separator: " · ")
            print("    \(speaker): \(row)")
        }
    }
}
