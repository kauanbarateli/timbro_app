import Foundation
import Testing

@testable import TimbroKit

/// Teste **opcional**, com o modelo real do FluidAudio. O `make test` não o roda: ele precisa dos
/// pesos no disco e de uma faixa de áudio que não vai para o git. Ligue por variáveis de ambiente:
///
///     TIMBRO_DIARIZATION_MODELS=<pasta que contém speaker-diarization/>
///     TIMBRO_DIARIZATION_AUDIO=<faixa .caf com três vozes>
///     TIMBRO_DIARIZATION_TRUTH=<verdade .json: [{turno, pessoa, inicio, fim}]>   (opcional)
///
/// A faixa e a verdade são as de `spikes/engines` (`3vozes.caf`, `3vozes.verdade.json`, em
/// `~/TimbroProvas/A2/sintetico/`). Nunca rede: sem os pesos, o teste falha em vez de baixá-los.
private enum RealDiarization {
  static let environment = ProcessInfo.processInfo.environment

  static var models: URL? {
    environment["TIMBRO_DIARIZATION_MODELS"].map { URL(filePath: $0, directoryHint: .isDirectory) }
  }
  static var audio: URL? { environment["TIMBRO_DIARIZATION_AUDIO"].map { URL(filePath: $0) } }
  static var truth: URL? { environment["TIMBRO_DIARIZATION_TRUTH"].map { URL(filePath: $0) } }
  static var isConfigured: Bool { models != nil && audio != nil }

  struct TruthTurn: Decodable {
    var turno: Int
    var pessoa: String
    var inicio: Double
    var fim: Double
  }
}

@Suite(
  "Diarização com o modelo real (opcional)",
  .enabled(
    if: RealDiarization.isConfigured,
    "defina TIMBRO_DIARIZATION_MODELS e TIMBRO_DIARIZATION_AUDIO"))
struct RealDiarizationTests {
  private func diarize() async throws -> [VoiceTurn] {
    let models = DiarizationModels(directory: try #require(RealDiarization.models))
    try #require(models.isInstalled, "os pesos não estão em TIMBRO_DIARIZATION_MODELS")
    return try await FluidAudioDiarizer(models: models).diarize(
      track: try #require(RealDiarization.audio))
  }

  @Test("três vozes do say geram três grupos")
  func threeSyntheticVoicesGiveThreeGroups() async throws {
    let turns = try await diarize()

    #expect(Set(turns.map(\.group)).count == 3)
    #expect(turns.allSatisfy { $0.end > $0.start })
    #expect(turns == turns.sorted { $0.start < $1.start })
  }

  @Test("pela montagem, cada pessoa da verdade vira um só Participante, e nenhum é de duas")
  func eachPersonIsOneParticipant() async throws {
    let truthURL = try #require(
      RealDiarization.truth, "defina TIMBRO_DIARIZATION_TRUTH para conferir contra a verdade")
    let truth = try JSONDecoder().decode(
      [RealDiarization.TruthTurn].self, from: Data(contentsOf: truthURL))
    let turns = try await diarize()

    // Um trecho por turno da verdade, como um motor de transcrição o devolveria.
    let segments = truth.map {
      Segment(start: $0.inicio, end: $0.fim, text: "Fala \($0.turno).")
    }
    let document = DocumentBuilder.build(
      sessionID: fixedID, title: "Prova das 3 vozes sintéticas", startedAt: ManualClock().now(),
      duration: truth.last?.fim ?? 0, sourceLabel: "Prova", microphone: [], remote: segments,
      turns: turns, microphoneGaps: [], remoteGaps: [], userName: nil)

    // `TIMBRO_DIARIZATION_DUMP=<arquivo.md>` guarda o Markdown que a montagem escreveu.
    if let dump = RealDiarization.environment["TIMBRO_DIARIZATION_DUMP"] {
      try MarkdownRenderer.render(document, timeZone: sessionTimeZone)
        .write(toFile: dump, atomically: true, encoding: .utf8)
    }

    // Fala por fala: a pessoa da verdade e o participante da montagem. As falas em dúvida (turnos de
    // menos de 1,2 s) ficam de fora da conta, como a especificação aceita, mas têm de estar marcadas.
    var participantsByPerson: [String: Set<String>] = [:]
    var unmarkedDoubts = 0
    for turn in truth {
      let utterance = try #require(
        document.utterances.first { $0.text.contains("Fala \(turn.turno).") })
      if utterance.flags.contains(.uncertainVoice) || utterance.flags.contains(.overlap) {
        continue
      }
      participantsByPerson[turn.pessoa, default: []].insert(utterance.speakerID.rawValue)
      if turn.fim - turn.inicio < 1.2 { unmarkedDoubts += 1 }
    }

    #expect(participantsByPerson.count == 3)
    #expect(participantsByPerson.values.allSatisfy { $0.count == 1 })
    #expect(Set(participantsByPerson.values.flatMap { $0 }).count == 3)
    #expect(unmarkedDoubts == 0)
    #expect(document.speakers.filter { $0.kind != .you }.count == 3)
  }

  @Test("sem os pesos, o diarizador falha sem tocar na rede")
  func missingModelFailsWithoutNetwork() async throws {
    let empty = FileManager.default.temporaryDirectory.appending(
      path: "timbro-sem-modelo-\(UUID().uuidString)", directoryHint: .isDirectory)
    let diarizer = FluidAudioDiarizer(models: DiarizationModels(directory: empty))

    await #expect(throws: DiarizationError.modelMissing) {
      try await diarizer.diarize(track: try #require(RealDiarization.audio))
    }
    #expect(!FileManager.default.fileExists(atPath: empty.path))
  }
}
