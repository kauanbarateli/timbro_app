import Foundation
import Testing

@testable import TimbroKit

/// A voz das outras pessoas, como o motor de transcrição a devolve para a faixa remota.
private let meetingSpeech: [Segment] = [
  Segment(start: 6.1, end: 8.4, text: "Bom dia! Pode falar, estamos ouvindo."),
  Segment(start: 16, end: 19, text: "Entendido. Vou revisar o orçamento até sexta."),
  Segment(start: 21, end: 24, text: "Eu mando o prazo amanhã."),
  // Fala de 0,6 s: o diarizador a descarta (turnos de menos de 1,2 s).
  Segment(start: 24.4, end: 25, text: "Sim."),
  Segment(start: 30.2, end: 33, text: "Fechado, então."),
  Segment(start: 35, end: 38, text: "Mais uma coisa, rapidinho."),
]

/// O que o diarizador achou: três vozes, que ele numera à sua maneira (a primeira a falar é "S2"),
/// e duas vozes juntas entre 36 e 37,5 s.
private let meetingTurns: [VoiceTurn] = [
  VoiceTurn(group: "S2", start: 5.8, end: 8.9),
  VoiceTurn(group: "S1", start: 15.5, end: 19.5),
  VoiceTurn(group: "S3", start: 20.8, end: 24.2),
  VoiceTurn(group: "S1", start: 30, end: 33.5),
  VoiceTurn(group: "S1", start: 34.5, end: 37.5),
  VoiceTurn(group: "S3", start: 36, end: 39),
]

@MainActor
@Suite("Sessão: separação das vozes da faixa remota")
struct SessionVoicesTests {
  private func bench(
    remote: [Segment] = meetingSpeech, diarizer: ScriptedDiarizer? = ScriptedDiarizer(meetingTurns)
  ) throws -> Bench {
    let bench = try Bench(transcriber: ScriptedTranscriber(microphone: briefing, remote: remote))
    bench.diarizer = diarizer
    return bench
  }

  private func record(_ bench: Bench, source: SourceApp? = firefox) async -> Session {
    let session = bench.makeSession()
    await session.start(sourceApp: source)
    bench.clock.advance(65)
    await session.stop()
    return session
  }

  // MARK: Costura Sessão → Markdown

  @Test("três vozes remotas saem como Participante 1, 2 e 3, na ordem da primeira fala")
  func threeParticipantsGoldenMarkdown() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.state.kind == "saved")
    #expect(session.voiceSeparationNote == nil)
    #expect(try bench.exportedText() == (try golden("reuniao-tres-participantes")))
  }

  @Test("o diarizador recebe só a faixa remota")
  func onlyTheRemoteTrackIsDiarized() async throws {
    let diarizer = ScriptedDiarizer(meetingTurns)
    let bench = try bench(diarizer: diarizer)
    defer { bench.cleanUp() }

    _ = await record(bench)

    #expect(diarizer.receivedTracks.map(\.lastPathComponent) == ["remota.caf"])
  }

  @Test("o painel mostra as etapas reais: transcrever, separar as vozes, gerar o Markdown")
  func processingStepsAreTheRealOnes() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    let log = StateLog(session)

    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()

    let steps = log.states.compactMap { state -> ProcessingStep? in
      if case .processing(let step, _) = state { step } else { nil }
    }.reduce(into: [ProcessingStep]()) { steps, step in
      if steps.last != step { steps.append(step) }
    }
    #expect(steps == [.transcribing, .separatingVoices, .writingMarkdown])
  }

  @Test("os turnos ficam na pasta da sessão, para reprocessar sem diarizar de novo")
  func turnsAreKeptWithTheSession() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }

    _ = await record(bench)

    let url = bench.sessionFolder.appending(path: "turnos-de-voz.json")
    let turns = try JSONDecoder().decode([VoiceTurn].self, from: Data(contentsOf: url))
    #expect(turns == meetingTurns)
  }

  @Test("o documento guarda as marcas de revisão: voz incerta e falas sobrepostas")
  func reviewMarksStayInTheDocument() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }

    _ = await record(bench)

    let url = bench.sessionFolder.appending(path: "documento.json")
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let document = try decoder.decode(SessionDocument.self, from: Data(contentsOf: url))
    let flagged = document.utterances.filter { !$0.flags.isEmpty }
    #expect(flagged.map(\.text) == ["Sim.", "Mais uma coisa, rapidinho."])
    #expect(flagged.map(\.flags) == [[.uncertainVoice], [.overlap]])
  }

  // MARK: Sem separar

  @Test("sem diarizador, não há etapa de separar vozes e a faixa remota é Participante 1")
  func withoutDiarizer() async throws {
    let bench = try bench(diarizer: nil)
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    let log = StateLog(session)

    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()

    #expect(
      !log.states.contains {
        if case .processing(.separatingVoices, _) = $0 { true } else { false }
      })
    #expect(session.voiceSeparationNote == nil)
    let text = try bench.exportedText()
    #expect(text.contains("falantes: [Você, Participante 1]"))
    #expect(!text.contains("Participante 2"))
  }

  @Test("só o microfone: nada para separar")
  func microphoneOnlyIsNotDiarized() async throws {
    let diarizer = ScriptedDiarizer(meetingTurns)
    let bench = try bench(diarizer: diarizer)
    defer { bench.cleanUp() }

    let session = await record(bench, source: nil)

    #expect(session.state.kind == "saved")
    #expect(diarizer.receivedTracks.isEmpty)
  }

  @Test("faixa remota sem nenhuma fala transcrita: o diarizador nem é chamado")
  func silentRemoteIsNotDiarized() async throws {
    let diarizer = ScriptedDiarizer(meetingTurns)
    let bench = try bench(remote: [], diarizer: diarizer)
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.state.kind == "saved")
    #expect(diarizer.receivedTracks.isEmpty)
  }

  @Test("modelo não baixado: a sessão não falha, sai com Participante 1 e diz por quê")
  func missingModelDoesNotFailTheSession() async throws {
    let bench = try bench(diarizer: ScriptedDiarizer(failing: .modelMissing))
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.state.kind == "saved")
    #expect(
      session.voiceSeparationNote
        == "As vozes não foram separadas: o modelo ainda não foi baixado.")
    let text = try bench.exportedText()
    #expect(text.contains("falantes: [Você, Participante 1]"))
    #expect(text.contains("**00:00:35 · Participante 1** Mais uma coisa, rapidinho."))
    #expect(!text.contains("[falas sobrepostas]"))
  }

  @Test("falha do diarizador também não perde a transcrição")
  func diarizerFailureDoesNotFailTheSession() async throws {
    let bench = try bench(diarizer: ScriptedDiarizer(failing: .failed("modelo corrompido")))
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.state.kind == "saved")
    #expect(session.voiceSeparationNote?.contains("modelo corrompido") == true)
    #expect(try bench.exportedText().contains("Participante 1"))
  }

  @Test("a nota some quando o painel de resultado é fechado")
  func noteClearsOnDismiss() async throws {
    let bench = try bench(diarizer: ScriptedDiarizer(failing: .modelMissing))
    defer { bench.cleanUp() }

    let session = await record(bench)
    #expect(session.voiceSeparationNote != nil)
    session.dismiss()

    #expect(session.voiceSeparationNote == nil)
  }

  @Test("diarizador que não acha ninguém falando: tudo é Participante 1, sem nota")
  func noTurnsFound() async throws {
    let bench = try bench(diarizer: ScriptedDiarizer([]))
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.voiceSeparationNote == nil)
    #expect(try bench.exportedText().contains("falantes: [Você, Participante 1]"))
  }

  // MARK: Chamada individual

  @Test("chamada individual: o nome informado vale para todas as falas remotas")
  func individualCallNameAppliesToTheRemoteVoice() async throws {
    let bench = try bench(
      remote: [meetingSpeech[0], meetingSpeech[1]],
      diarizer: ScriptedDiarizer([
        VoiceTurn(group: "S1", start: 5.8, end: 8.9),
        VoiceTurn(group: "S1", start: 15.5, end: 19.5),
      ]))
    bench.otherPersonName = "Bernardo"
    defer { bench.cleanUp() }

    _ = await record(bench, source: whatsApp)

    let text = try bench.exportedText()
    #expect(text.contains("falantes: [Você, Bernardo]"))
    #expect(text.contains("**00:00:06 · Bernardo** Bom dia! Pode falar, estamos ouvindo."))
    #expect(text.contains("**00:00:16 · Bernardo** Entendido."))
  }

  @Test("com três vozes, o nome informado não é aplicado a ninguém")
  func individualCallNameIsIgnoredWithSeveralVoices() async throws {
    let bench = try bench()
    bench.otherPersonName = "Bernardo"
    defer { bench.cleanUp() }

    _ = await record(bench)

    #expect(try bench.exportedText() == (try golden("reuniao-tres-participantes")))
  }
}
