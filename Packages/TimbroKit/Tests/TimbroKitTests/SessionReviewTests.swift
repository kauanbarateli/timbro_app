import Foundation
import Testing

@testable import TimbroKit

@MainActor
@Suite("Sessão: revisão de falantes")
struct SessionReviewTests {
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

  private func participants(_ context: ReviewContext) -> [Speaker] {
    context.document.speakers.filter { $0.kind != .you }
  }

  // MARK: Quando há o que revisar

  @Test("com 3 vozes sem nome, o painel salvo oferece a revisão")
  func savedStateOffersTheReview() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }

    let session = await record(bench)

    guard case .saved(_, let version, let needsReview) = session.state else {
      Issue.record("a sessão deveria estar salva")
      return
    }
    #expect(version == 1)
    #expect(needsReview)
  }

  @Test("só o microfone: nada a revisar")
  func microphoneOnlyHasNothingToReview() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }

    let session = await record(bench, source: nil)

    guard case .saved(_, _, let needsReview) = session.state else {
      Issue.record("a sessão deveria estar salva")
      return
    }
    #expect(!needsReview)
  }

  // MARK: Abrir

  @Test(
    "abrir a revisão leva a sessão a reviewing e entrega o documento, a faixa e os nomes do Meet")
  func beginReviewHandsOverTheContext() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let session = await record(bench)
    let signals = bench.sessionFolder.appending(path: "sinais.jsonl")
    try Data(
      #"{"v":1,"linkId":"a","seq":1,"observedAt":1,"receivedAt":1,"timelineAt":2,"kind":"participants","names":["Ana Teste","Bruno Teste"]}"#
        .utf8 + [0x0A]
    ).write(to: signals)

    let context = try #require(session.beginReview())

    #expect(session.state == .reviewing)
    #expect(
      participants(context).map(\.provisionalLabel) == [
        "Participante 1", "Participante 2", "Participante 3",
      ])
    #expect(context.remoteTrack?.lastPathComponent == "remota.caf")
    #expect(context.participants == ["Ana Teste", "Bruno Teste"])
    #expect(try bench.manifest().state == "reviewing")
  }

  @Test("fora do estado salvo, abrir a revisão é ignorado")
  func beginReviewIgnoredOutsideSaved() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    #expect(session.beginReview() == nil)
    #expect(session.state == .ready)
  }

  // MARK: Salvar

  @Test("salvar a revisão grava a versão 2 no mesmo arquivo, com os nomes e revisado: true")
  func saveReviewWritesTheNextVersion() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let session = await record(bench)
    let context = try #require(session.beginReview())

    var draft = context.document
    draft = Review.rename("participante-1", to: "Bernardo", in: draft)
    draft = Review.rename("participante-2", to: "Carla", in: draft)
    draft = Review.rename("participante-3", to: "Diego", in: draft)
    session.saveReview(draft)

    guard case .saved(let file, let version, let needsReview) = session.state else {
      Issue.record("a revisão deveria voltar ao estado salvo, e está em \(session.state.kind)")
      return
    }
    #expect(version == 2)
    #expect(!needsReview)
    #expect(file.lastPathComponent == "Reunião de 01-12-2026 14h03.md")
    #expect(bench.exportedNames() == ["Reunião de 01-12-2026 14h03.md"])
    let text = try bench.exportedText()
    #expect(text.contains("falantes: [Você, Bernardo, Carla, Diego]"))
    #expect(text.contains("revisado: true"))
    #expect(text.contains("versao: 2"))
    #expect(text.contains("**00:00:16 · Carla** Entendido."))
  }

  @Test("o documento.json da sessão guarda a revisão")
  func saveReviewPersistsTheDocument() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let session = await record(bench)
    let context = try #require(session.beginReview())

    session.saveReview(Review.rename("participante-1", to: "Bernardo", in: context.document))

    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let saved = try decoder.decode(
      SessionDocument.self,
      from: Data(contentsOf: bench.sessionFolder.appending(path: "documento.json")))
    #expect(saved.reviewed)
    #expect(saved.version == 2)
    #expect(saved.speaker(for: "participante-1")?.confirmedName == "Bernardo")
  }

  @Test("salvar uma fala movida muda quem a diz no arquivo")
  func saveReviewWithAMovedUtterance() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let session = await record(bench)
    let context = try #require(session.beginReview())
    let sim = try #require(context.document.utterances.first { $0.text == "Sim." })

    session.saveReview(Review.reassign(sim.id, to: "participante-2", in: context.document))

    #expect(try bench.exportedText().contains("**00:00:24 · Participante 2** Sim."))
  }

  @Test("a pasta indisponível ao gravar a revisão deixa tentar de novo, e o arquivo sai já revisado")
  func saveReviewFailureCanBeRetried() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let session = await record(bench)
    let context = try #require(session.beginReview())
    // A pasta de destino vira um arquivo: a exportação falha e a sessão fica pendente (ticket 08).
    try FileManager.default.removeItem(at: bench.destination)
    try Data().write(to: bench.destination)

    session.saveReview(Review.rename("participante-1", to: "Bernardo", in: context.document))
    guard case .exportPending = session.state else {
      Issue.record("a exportação deveria ficar pendente, e a sessão está em \(session.state.kind)")
      return
    }

    try FileManager.default.removeItem(at: bench.destination)
    try FileManager.default.createDirectory(
      at: bench.destination, withIntermediateDirectories: true)
    await session.retry()

    guard case .saved(_, let version, _) = session.state else {
      Issue.record("o retry deveria salvar, e a sessão está em \(session.state.kind)")
      return
    }
    #expect(version == 2)
    #expect(try bench.exportedText().contains("falantes: [Você, Bernardo,"))
  }

  @Test("fora da revisão, salvar é ignorado")
  func saveReviewIgnoredOutsideReviewing() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let session = await record(bench)
    guard case .saved(let file, _, _) = session.state else { return }
    let before = try bench.exportedText()

    session.saveReview(
      Review.rename(
        "participante-1", to: "Bernardo",
        in: SessionDocument(
          sessionID: UUID(), title: "x", startedAt: Date(), duration: 1, sourceLabel: "x",
          speakers: [], utterances: [])))

    #expect(session.state == .saved(file: file, version: 1, needsReview: true))
    #expect(try bench.exportedText() == before)
  }

  // MARK: Sair sem revisar

  @Test("sair sem revisar mantém o arquivo, volta a ready e apaga a pasta da sessão")
  func leaveReviewKeepsTheFile() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let session = await record(bench)
    let before = try bench.exportedText()
    _ = session.beginReview()

    session.leaveReview()

    #expect(session.state == .ready)
    #expect(try bench.exportedText() == before)
    #expect(try bench.exportedText().contains("versao: 1"))
    #expect(bench.sessionFolders().isEmpty)
  }

  @Test("com Manter áudio, sair da revisão guarda a pasta")
  func leaveReviewKeepsTheFolderWhenAsked() async throws {
    let bench = try bench()
    bench.keepAudio = true
    defer { bench.cleanUp() }
    let session = await record(bench)
    _ = session.beginReview()

    session.leaveReview()

    #expect(session.state == .ready)
    #expect(bench.sessionFolders().count == 1)
  }

  @Test("depois de salvar a revisão, fechar o painel apaga a pasta como sempre")
  func dismissAfterReviewCleansUp() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let session = await record(bench)
    let context = try #require(session.beginReview())
    session.saveReview(Review.rename("participante-1", to: "Bernardo", in: context.document))

    session.dismiss()

    #expect(session.state == .ready)
    #expect(bench.sessionFolders().isEmpty)
  }

  @Test("durante a revisão, o botão de fechar do painel não faz nada")
  func dismissIgnoredWhileReviewing() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let session = await record(bench)
    _ = session.beginReview()

    session.dismiss()

    #expect(session.state == .reviewing)
    #expect(bench.sessionFolders().count == 1)
  }
}
