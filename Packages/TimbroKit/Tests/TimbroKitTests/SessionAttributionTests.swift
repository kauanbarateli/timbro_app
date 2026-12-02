import Foundation
import Testing

@testable import TimbroKit

private let linkID = "6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d"

/// As falas do grupo que o diarizador chamou de "S1" (**Participante 2** no arquivo), com o atraso
/// de 0,3 s do indicador do Meet.
private let speakingOfS1: [(at: TimeInterval, payload: AcceptedSignal.Payload)] = [
  (16.3, .speaking(name: "Ana Souza", state: .start)),
  (19.3, .speaking(name: "Ana Souza", state: .end)),
  (30.5, .speaking(name: "Ana Souza", state: .start)),
  (33.3, .speaking(name: "Ana Souza", state: .end)),
  (35.3, .speaking(name: "Ana Souza", state: .start)),
  (38.3, .speaking(name: "Ana Souza", state: .end)),
]

@MainActor
@Suite("Sessão: sugestão de nomes a partir dos sinais")
struct SessionAttributionTests {
  private func bench() throws -> Bench {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: meetingSpeech))
    bench.diarizer = ScriptedDiarizer(meetingTurns)
    return bench
  }

  /// Grava a reunião e, durante ela, deixa os sinais no `sinais.jsonl` como o Vínculo faria.
  private func record(
    _ bench: Bench, signals: [(at: TimeInterval, payload: AcceptedSignal.Payload)]
  ) async throws -> Session {
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    let log = SignalLog(url: bench.sessionFolder.appending(path: SignalLog.fileName))
    for (index, signal) in signals.enumerated() {
      let milliseconds = Int64(1_796_144_600_000 + signal.at * 1_000)
      try log.append(
        AcceptedSignal(
          seq: Int64(index + 1), observedAt: milliseconds, receivedAt: milliseconds,
          timelineAt: signal.at, payload: signal.payload), linkID: linkID)
    }
    bench.clock.advance(65)
    await session.stop()
    return session
  }

  private func savedDocument(_ bench: Bench) throws -> SessionDocument {
    let url = bench.sessionFolder.appending(path: "documento.json")
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try decoder.decode(SessionDocument.self, from: Data(contentsOf: url))
  }

  // MARK: Costura Sessão → Markdown

  @Test("o nome sugerido pelos sinais já sai no primeiro arquivo")
  func suggestedNameIsInTheFirstMarkdown() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }

    let session = try await record(bench, signals: speakingOfS1)

    #expect(session.state.kind == "saved")
    #expect(try bench.exportedText() == (try golden("reuniao-com-nomes-sugeridos")))
  }

  @Test("o documento guarda a sugestão e a revisão continua pedida")
  func documentKeepsTheSuggestion() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }

    let session = try await record(bench, signals: speakingOfS1)

    let document = try savedDocument(bench)
    let suggestion = try #require(document.speakers.compactMap(\.suggestion).first)
    #expect(suggestion.name == "Ana Souza")
    #expect(suggestion.isApplied)
    #expect(suggestion.origins == [.speaking])
    // Uma sugestão aplicada ainda não foi confirmada: o painel oferece **Revisar falantes**.
    guard case .saved(_, _, let needsReview) = session.state else {
      Issue.record("sessão não salvou")
      return
    }
    #expect(needsReview)
  }

  @Test("sem sinais, o arquivo é o de sempre, com Participante N")
  func withoutSignalsNothingChanges() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }

    _ = try await record(bench, signals: [])

    #expect(try bench.exportedText() == (try golden("reuniao-tres-participantes")))
    #expect(try savedDocument(bench).speakers.allSatisfy { $0.suggestion == nil })
  }

  @Test("o nome de exibição de quem grava não vale para a faixa remota")
  func ownNameIsIgnored() async throws {
    let bench = try bench()
    bench.userName = "Ana Souza"
    defer { bench.cleanUp() }

    _ = try await record(bench, signals: speakingOfS1)

    #expect(try bench.exportedText().contains("Participante 2"))
    #expect(try savedDocument(bench).speakers.allSatisfy { $0.suggestion == nil })
  }

  @Test("as regras da configuração valem: sem aplicar, o nome só aparece na revisão")
  func configuredRulesApply() async throws {
    let bench = try bench()
    bench.attributionRules.appliesToDocument = false
    defer { bench.cleanUp() }

    _ = try await record(bench, signals: speakingOfS1)

    #expect(try bench.exportedText() == (try golden("reuniao-tres-participantes")))
    let suggestion = try #require(try savedDocument(bench).speakers.compactMap(\.suggestion).first)
    #expect(suggestion.name == "Ana Souza")
    #expect(!suggestion.isApplied)
  }
}
