import Foundation
import Synchronization
import Testing

@testable import TimbroKit

private func limits(deadline: Duration = .seconds(60), pollFailures: Int = 5) -> CloudLimits {
  var limits = CloudLimits()
  limits.pollInterval = .milliseconds(5)
  limits.minimumDeadline = deadline
  limits.baseDeadline = deadline
  limits.maximumDeadline = deadline
  limits.pollFailures = pollFailures
  return limits
}

/// Os testes correm juntos no ator principal: a espera é folgada.
private let patience = Duration.seconds(30)

/// **Transcrever na nuvem** como o teste o deixa.
private final class CloudSwitch: Sendable {
  private let value: Mutex<CloudSettings?>
  init(_ settings: CloudSettings? = CloudSettings()) { value = Mutex(settings) }
  var settings: CloudSettings? {
    get { value.withLock { $0 } }
    set { value.withLock { $0 = newValue } }
  }
}

@MainActor
@Suite("Sessão: transcrição na nuvem")
struct SessionCloudTests {
  /// As duas faixas com som, para as duas irem ao serviço; o motor local devolve a reunião de três
  /// vozes de sempre.
  private func bench(
    _ server: FakeAssemblyAI, choice: CloudSwitch = CloudSwitch(),
    limits cloudLimits: CloudLimits = limits(),
    makeTranscriber: (@Sendable (CloudSettings) throws -> any CloudTranscriber)? = nil
  ) throws -> Bench {
    let bench = try Bench(
      transcriber: ScriptedTranscriber(microphone: briefing, remote: meetingSpeech))
    bench.diarizer = ScriptedDiarizer(meetingTurns)
    // Um som curto basta para a faixa subir, e o resto em silêncio custa pouco ao ator principal.
    bench.source = ScriptedSource(pieces: [
      .tone(from: 0, to: 4), .silence(from: 4, to: .infinity),
    ])
    bench.remote = ScriptedSource(pieces: [
      .tone(from: 0, to: 4, frequency: 220), .silence(from: 4, to: .infinity),
    ])
    bench.cloud = CloudConfiguration(
      settings: { choice.settings },
      makeTranscriber: makeTranscriber ?? { settings in server.client(settings: settings) },
      limits: cloudLimits)
    return bench
  }

  private func record(_ bench: Bench) async -> Session {
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()
    return session
  }

  private func cloudFiles(_ bench: Bench) -> [String] {
    let folder =
      (try? FileManager.default.contentsOfDirectory(atPath: bench.sessionFolder.path)) ?? []
    let root =
      (try? FileManager.default.contentsOfDirectory(atPath: bench.sessionsFolder.path)) ?? []
    return (folder + root).filter { $0.hasPrefix("envio-") || $0.contains("nuvem") }.sorted()
  }

  // MARK: Com a nuvem

  @Test("a reunião sai das falas e das vozes da nuvem, sem usar o motor local")
  func fromTheCloud() async throws {
    let server = FakeAssemblyAI()
    let bench = try bench(server)
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.state.kind == "saved")
    #expect(session.cloudNote == nil)
    #expect(session.savedNote == nil)
    #expect(bench.transcriber.receivedTracks.isEmpty)
    #expect(bench.diarizer?.receivedTracks.isEmpty == true)
    let text = try bench.exportedText()
    #expect(text.contains("falantes: [Você, Participante 1, Participante 2]"))
    for line in [
      "**00:00:02 · Você** Nuvem: bom dia, vamos começar.",
      "**00:00:06 · Participante 1** Nuvem: bom dia, estamos ouvindo.",
      "**00:00:16 · Participante 2** Nuvem: vou revisar o orçamento até sexta.",
      "**00:00:30 · Participante 1** Nuvem: fechado, então.",
      "**00:00:41 · Você** Nuvem: obrigado a todos!",
    ] {
      #expect(text.contains(line), "faltou: \(line)")
    }
  }

  @Test("o microfone vai sem separação de vozes e a faixa remota com ela, com o idioma e os termos")
  func jobs() async throws {
    let server = FakeAssemblyAI()
    let bench = try bench(server)
    defer { bench.cleanUp() }

    _ = await record(bench)

    #expect(server.uploads.count == 2)
    let jobs = server.submits.map(\.json)
    #expect(
      jobs.compactMap { $0["speaker_labels"] as? Bool }.sorted { !$0 && $1 } == [false, true])
    #expect(jobs.allSatisfy { $0["language_code"] as? String == "pt" })
    // O que sobe é o AAC, não o CAF: 65 s cabem em bem menos que os 2 MB do original.
    #expect(server.uploads.allSatisfy { $0.count < 400_000 && $0.count > 10_000 })
    #expect(
      server.uploads.allSatisfy { String(decoding: $0.prefix(12), as: UTF8.self).contains("ftyp") })
  }

  @Test("o painel mostra a nuvem e depois grava o arquivo")
  func processingSteps() async throws {
    let server = FakeAssemblyAI()
    let bench = try bench(server)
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
    #expect(steps == [.transcribingInCloud, .writingMarkdown])
  }

  @Test("depois de baixar, as transcrições são apagadas no serviço e nada fica na pasta")
  func deletion() async throws {
    let server = FakeAssemblyAI()
    let bench = try bench(server)
    bench.keepAudio = true
    defer { bench.cleanUp() }

    _ = await record(bench)

    await waitUntil(timeout: patience) { server.deleted.count == 2 && cloudFiles(bench).isEmpty }
    #expect(server.deleted.count == 2)
    #expect(server.requests.filter { $0.method == "DELETE" }.count == 2)
    #expect(server.kept.isEmpty)
    #expect(cloudFiles(bench).isEmpty)
  }

  @Test("uma exclusão que falhou é tentada de novo ao reabrir o app")
  func deletionRetried() async throws {
    let server = FakeAssemblyAI()
    server.failDeletes(1_000)
    let bench = try bench(server)
    defer { bench.cleanUp() }

    let first = await record(bench)

    await waitUntil(timeout: patience) {
      server.requests.filter { $0.method == "DELETE" }.count >= 2
    }
    #expect(server.deleted.isEmpty)
    #expect(cloudFiles(bench).contains(CloudDeletions.fileName))
    first.dismiss()

    server.failDeletes(0)
    bench.makeSession().resumePendingSessions()

    await waitUntil(timeout: patience) { server.deleted.count == 2 && cloudFiles(bench).isEmpty }
    #expect(server.deleted.count == 2)
    #expect(cloudFiles(bench).isEmpty)
  }

  @Test("com o preparo ligado, o que sobe é feito das cópias, que depois somem")
  func preparedCopies() async throws {
    let server = FakeAssemblyAI()
    let bench = try bench(server)
    let log = PreparationLog()
    bench.preparation = AudioPreparation(filter: true)
    bench.preparation.onPrepared = { track, prepared in log.record(prepared.url ?? track) }
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.state.kind == "saved")
    #expect(log.tracks.sorted() == ["microfone-preparada.caf", "remota-preparada.caf"])
    #expect(server.uploads.count == 2)
    let files =
      (try? FileManager.default.contentsOfDirectory(atPath: bench.sessionFolder.path)) ?? []
    #expect(files.filter { $0.contains("preparada") || $0.contains("filtrada") } == [])
  }

  @Test("uma faixa sem fala, pelo detector, não sobe à nuvem")
  func speechlessTrack() async throws {
    let server = FakeAssemblyAI()
    let bench = try bench(server)
    bench.preparation = AudioPreparation(speechDetector: SpeechOnlyIn(tracks: ["remota"]))
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.state.kind == "saved")
    #expect(server.uploads.count == 1)
    #expect(server.submits.map { $0.json["speaker_labels"] as? Bool } == [true])
    #expect(!(try bench.exportedText()).contains("· Você**"))
  }

  /// A primeira frase do microfone falso atravessa a emenda da cópia: o começo volta aos 12,58 s,
  /// e o resto, depois da pausa cortada, aos 49,8 s, numa fala à parte.
  private static func expectCutAtThePause(_ document: SessionDocument) throws {
    let first = try #require(document.utterances.first { $0.text == "Nuvem: bom dia," })
    #expect(abs(first.start - 12.58) < 0.001)
    let rest = try #require(document.utterances.first { $0.text.hasPrefix("vamos começar.") })
    #expect(abs(rest.start - 49.8) < 0.001)
  }

  @Test("o que a nuvem leu na cópia cortada volta aos instantes da faixa")
  func cutUpload() async throws {
    let server = FakeAssemblyAI()
    let bench = try bench(server)
    // Fala de 10 a 14 s e de 50 a 60 s, em 65 s: o primeiro pedaço da cópia começa em 9,68 s.
    bench.preparation = AudioPreparation(
      speechDetector: FixedSpeech(spans: [160_000..<224_000, 800_000..<960_000]))
    bench.keepAudio = true
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.state.kind == "saved")
    let document = try savedDocument(in: bench)
    try Self.expectCutAtThePause(document)
  }

  @Test("o microfone vai à nuvem sem o eco, com a faixa da reunião de referência")
  func echoUpload() async throws {
    let server = FakeAssemblyAI()
    let bench = try bench(server)
    let canceller = CopyingCanceller()
    bench.preparation = AudioPreparation(echoCanceller: canceller)
    bench.keepAudio = true
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(session.state.kind == "saved")
    #expect(
      canceller.requests == [
        .init(microphone: "microfone.caf", reference: "remota.caf", referenceStart: 0)
      ])
    #expect(server.uploads.count == 2)
  }

  @Test("uma faixa muda não vai ao serviço")
  func silentTrack() async throws {
    let server = FakeAssemblyAI()
    let bench = try bench(server)
    bench.source = ScriptedSource()
    defer { bench.cleanUp() }

    _ = await record(bench)

    #expect(server.uploads.count == 1)
    #expect(server.submits.map { $0.json["speaker_labels"] as? Bool } == [true])
    #expect(!(try bench.exportedText()).contains("· Você**"))
  }

  @Test("os sinais do Meet sugerem nomes sobre as vozes da nuvem")
  func namesFromSignals() async throws {
    let server = FakeAssemblyAI()
    let bench = try bench(server)
    // O limiar do ticket 14 pede três falas, e a voz falsa tem duas.
    bench.attributionRules.minimumUtterances = 2
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    let log = SignalLog(url: bench.sessionFolder.appending(path: SignalLog.fileName))
    let speaking: [(TimeInterval, SpeakingState)] = [
      (6.4, .start), (8.7, .end), (30.5, .start), (33.3, .end),
    ]
    for (index, signal) in speaking.enumerated() {
      let milliseconds = Int64(1_796_144_600_000 + signal.0 * 1_000)
      try log.append(
        AcceptedSignal(
          seq: Int64(index + 1), observedAt: milliseconds, receivedAt: milliseconds,
          timelineAt: signal.0, payload: .speaking(name: "Ana Souza", state: signal.1)),
        linkID: "6f1d2c3a-8b4e-4f5a-9c7d-0e1f2a3b4c5d")
    }
    bench.clock.advance(65)
    await session.stop()

    let text = try bench.exportedText()
    #expect(text.contains("**00:00:06 · Ana Souza** Nuvem: bom dia, estamos ouvindo."))
    #expect(text.contains("**00:00:16 · Participante 2**"))
  }

  // MARK: Congelada na sessão

  @Test("ligada ao iniciar, vale a gravação inteira, mesmo desligada no meio")
  func frozenOn() async throws {
    let server = FakeAssemblyAI()
    let choice = CloudSwitch()
    let bench = try bench(server, choice: choice)
    bench.keepAudio = true
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    choice.settings = nil

    bench.clock.advance(65)
    await session.stop()

    #expect(server.uploads.count == 2)
    #expect(try bench.manifest().cloud == CloudSettings())
  }

  @Test("desligada ao iniciar, nada vai ao serviço, mesmo ligada no meio")
  func frozenOff() async throws {
    let server = FakeAssemblyAI()
    let choice = CloudSwitch(nil)
    let bench = try bench(server, choice: choice)
    bench.keepAudio = true
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    choice.settings = CloudSettings()

    bench.clock.advance(65)
    await session.stop()

    #expect(server.requests.isEmpty)
    #expect(session.cloudNote == nil)
    #expect(try bench.exportedText() == (try golden("reuniao-tres-participantes")))
    #expect(try bench.manifest().cloud == nil)
    #expect(cloudFiles(bench).isEmpty)
  }

  // MARK: Quando a nuvem falha

  @Test(
    "a reunião sai do motor local, com o aviso e o motivo, sem perder fala",
    arguments: [
      (FakeAssemblyAI.Mode.unauthorized, "A AssemblyAI recusou a chave."),
      (.limit, "A AssemblyAI limitou os pedidos."),
      (.timeout, "O tempo esgotou."),
      (.bad, "A resposta veio ruim."),
      (.offline, "Sem conexão com a AssemblyAI."),
      (.failedToTranscribe, "A AssemblyAI não conseguiu transcrever o áudio."),
    ])
  func fallback(mode: FakeAssemblyAI.Mode, reason: String) async throws {
    let server = FakeAssemblyAI(mode)
    let bench = try bench(
      server, limits: limits(deadline: mode == .timeout ? .seconds(1) : .seconds(60)))
    bench.keepAudio = true
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    let log = StateLog(session)

    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()

    #expect(session.state.kind == "saved")
    let note = "A nuvem não respondeu; a transcrição saiu do motor local. \(reason)"
    #expect(session.cloudNote == note)
    #expect(session.savedNote == note)
    #expect(try bench.exportedText() == (try golden("reuniao-tres-participantes")))
    // O que o serviço chegou a aceitar é apagado depois que a reunião sai do motor local.
    await waitUntil(timeout: patience) { server.kept.isEmpty && cloudFiles(bench).isEmpty }
    #expect(server.kept.isEmpty)
    #expect(cloudFiles(bench).isEmpty)
    #expect(log.states.contains(.processing(step: .transcribing, progress: 0)))
  }

  @Test("sem chave guardada, sai do motor local e diz que falta a chave")
  func missingKey() async throws {
    let server = FakeAssemblyAI()
    let bench = try bench(
      server,
      makeTranscriber: { settings in
        try AssemblyAI.resolve(
          settings, vault: MemoryAPIKeyVault(), configuration: FakeAssemblyAI.configuration)
      })
    defer { bench.cleanUp() }

    let session = await record(bench)

    #expect(
      session.cloudNote
        == "A nuvem não respondeu; a transcrição saiu do motor local. Falta a chave da AssemblyAI.")
    #expect(try bench.exportedText() == (try golden("reuniao-tres-participantes")))
    #expect(server.requests.isEmpty)
  }

  @Test("o aviso some quando a próxima sessão sai da nuvem")
  func noteResets() async throws {
    let server = FakeAssemblyAI(.unauthorized)
    let bench = try bench(server)
    defer { bench.cleanUp() }
    let session = await record(bench)
    #expect(session.cloudNote != nil)

    server.mode = .ok
    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    await session.stop()

    #expect(session.cloudNote == nil)
  }

  @Test("uma queda de rede passageira enquanto espera não derruba o pedido")
  func transientPollFailures() async throws {
    let server = FakeAssemblyAI(.hold)
    let bench = try bench(server, limits: limits(pollFailures: 1_000_000))
    defer { bench.cleanUp() }
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    let stopping = Task { await session.stop() }
    await waitUntil(timeout: patience) { server.submits.count == 2 }

    server.mode = .offline
    try await Task.sleep(for: .milliseconds(40))
    server.mode = .ok
    await stopping.value

    #expect(session.cloudNote == nil)
    #expect(server.uploads.count == 2)
  }

  // MARK: Queda com o pedido em andamento

  /// Para a gravação com o serviço segurando o resultado, até os dois pedidos estarem anotados na
  /// pasta: o app vai "cair" aqui.
  private func crashWhileWaiting(_ bench: Bench, _ server: FakeAssemblyAI) async -> Task<
    Void, Never
  > {
    let session = bench.makeSession()
    await session.start(sourceApp: firefox)
    bench.clock.advance(65)
    let stopping = Task { await session.stop() }
    await waitUntil(timeout: patience) {
      CloudRecord.read(in: bench.sessionFolder)?.tracks.values.compactMap(\.request).count == 2
    }
    return stopping
  }

  private func reopened(
    _ bench: Bench, _ server: FakeAssemblyAI, choice: CloudSwitch = CloudSwitch(nil)
  ) throws -> Bench {
    let fresh = try Bench.reopening(bench)
    fresh.diarizer = bench.diarizer
    fresh.cloud = CloudConfiguration(
      settings: { choice.settings },
      makeTranscriber: { settings in server.client(settings: settings) }, limits: limits())
    return fresh
  }

  @Test("depois de uma queda, o resultado de um envio cortado volta pelo mapa guardado")
  func recoveryKeepsTheCut() async throws {
    let server = FakeAssemblyAI(.hold)
    let bench = try bench(server)
    bench.keepAudio = true
    bench.preparation = AudioPreparation(
      speechDetector: FixedSpeech(spans: [160_000..<224_000, 800_000..<960_000]))
    defer { bench.cleanUp() }
    let stopping = await crashWhileWaiting(bench, server)
    let after = server.forked()
    let fresh = try reopened(bench, after)
    fresh.keepAudio = true
    // Sem o corte agora: o mapa que vale é o do áudio que subiu.
    fresh.preparation = AudioPreparation()
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()

    session.resumePendingSessions()
    await session.recover(fixedID)

    #expect(session.state.kind == "saved")
    #expect(after.uploads.isEmpty)
    let document = try savedDocument(in: fresh)
    try Self.expectCutAtThePause(document)
    server.mode = .offline
    await stopping.value
  }

  @Test("depois de uma queda, a recuperação consulta o mesmo pedido, sem subir o áudio de novo")
  func recoveryPollsTheSameRequest() async throws {
    let server = FakeAssemblyAI(.hold)
    let bench = try bench(server)
    defer { bench.cleanUp() }
    let stopping = await crashWhileWaiting(bench, server)
    let after = server.forked()
    // A nuvem desligada agora não muda a gravação que a tinha ligada.
    let fresh = try reopened(bench, after)
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()

    session.resumePendingSessions()
    #expect(session.state == .interrupted(sessionID: fixedID))
    await session.recover(fixedID)

    #expect(session.state.kind == "saved")
    #expect(session.cloudNote == nil)
    #expect(after.uploads.isEmpty)
    #expect(after.submits.isEmpty)
    #expect(try fresh.exportedText().contains("Nuvem: vou revisar o orçamento até sexta."))
    await waitUntil(timeout: patience) { after.deleted.count == 2 }
    #expect(after.deleted.count == 2)
    server.mode = .offline
    await stopping.value
  }

  @Test("descartar a gravação interrompida apaga no serviço o que ela pediu")
  func discardDeletes() async throws {
    let server = FakeAssemblyAI(.hold)
    let bench = try bench(server)
    defer { bench.cleanUp() }
    let stopping = await crashWhileWaiting(bench, server)
    let after = server.forked(.hold)
    let fresh = try reopened(bench, after)
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()
    session.resumePendingSessions()
    // Ao abrir, com a gravação ainda à espera, o pedido fica.
    try await Task.sleep(for: .milliseconds(50))
    #expect(after.deleted.isEmpty)

    session.discard()

    await waitUntil(timeout: patience) { after.deleted.count == 2 }
    #expect(after.deleted.count == 2)
    server.mode = .offline
    await stopping.value
  }

  @Test("um pedido que sumiu do serviço faz a faixa subir de novo")
  func lostRequest() async throws {
    let server = FakeAssemblyAI(.hold)
    let bench = try bench(server)
    defer { bench.cleanUp() }
    let stopping = await crashWhileWaiting(bench, server)
    // O serviço novo não conhece os pedidos antigos.
    let after = FakeAssemblyAI()
    let fresh = try reopened(bench, after)
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()
    session.resumePendingSessions()

    await session.recover(fixedID)

    #expect(session.cloudNote == nil)
    // Apagar o pedido apaga o áudio dele no serviço: as faixas sobem de novo.
    #expect(after.uploads.count == 2)
    #expect(after.submits.count == 2)
    #expect(try fresh.exportedText().contains("Nuvem:"))
    server.mode = .offline
    await stopping.value
  }

  @Test("o resultado já baixado é aproveitado sem a chave e sem o serviço")
  func downloadedResult() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "timbro-registro-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let heard = CloudTranscript(segments: [Segment(start: 1, end: 2, text: "Pronto.")])
    var record = CloudRecord(settings: CloudSettings())
    record.tracks["microphone"] = CloudRecord.Track(request: "pedido-1", transcript: heard)
    try record.write(in: folder)
    let run = CloudRun(
      session: fixedID, folder: folder, settings: CloudSettings(), language: "pt-BR", terms: [],
      tracks: [
        CloudRun.Track(
          role: .microphone, url: folder.appending(path: "microfone.caf"), duration: 10,
          hasSound: true)
      ],
      configuration: CloudConfiguration(
        settings: { nil }, makeTranscriber: { _ in throw CloudError.missingKey }),
      deletions: CloudDeletions(root: folder))

    let outcome = await run.run()

    #expect(try outcome.get() == [.microphone: heard])
  }
}

@Suite("Nuvem · o que falta apagar")
struct CloudDeletionsTests {
  private func folder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "timbro-exclusoes-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  @Test("um pedido já apagado não é pedido de novo quando o registro da pasta o traz")
  func notDeletedTwice() async throws {
    let root = try folder()
    defer { try? FileManager.default.removeItem(at: root) }
    let server = FakeAssemblyAI()
    let request = try await server.client().submit(
      "https://cdn.assemblyai.test/upload/1",
      job: CloudJob(language: "pt-BR", separatesVoices: false, terms: []))
    let deletions = CloudDeletions(root: root)
    let session = UUID()
    await deletions.add(request, settings: CloudSettings(), session: session)
    await deletions.markDone(request, settings: CloudSettings(), session: session)
    await deletions.sweep { _ in server.client() }

    await deletions.finish(session: session, recorded: [(request, CloudSettings())])
    await deletions.sweep { _ in server.client() }

    #expect(server.requests.filter { $0.method == "DELETE" }.count == 1)
    #expect(await deletions.entries().isEmpty)
  }

  @Test("sem nada pendente, a chave nem é lida")
  func nothingPending() async throws {
    let root = try folder()
    defer { try? FileManager.default.removeItem(at: root) }
    let asked = Mutex(0)

    await CloudDeletions(root: root).sweep { _ in
      asked.withLock { $0 += 1 }
      throw CloudError.missingKey
    }

    #expect(asked.withLock { $0 } == 0)
  }

  @Test("sem chave, o pedido fica para depois")
  func keptWithoutKey() async throws {
    let root = try folder()
    defer { try? FileManager.default.removeItem(at: root) }
    let deletions = CloudDeletions(root: root)
    await deletions.markDone("pedido-1", settings: CloudSettings(), session: UUID())

    await deletions.sweep { _ in throw CloudError.missingKey }

    #expect(await deletions.entries().map(\.request) == ["pedido-1"])
  }

  @Test("depois de 35 dias, o serviço já apagou, e a nota sai")
  func expires() async throws {
    let root = try folder()
    defer { try? FileManager.default.removeItem(at: root) }
    let start = Date(timeIntervalSince1970: 1_796_144_602)
    await CloudDeletions(root: root) { start }
      .markDone("pedido-1", settings: CloudSettings(), session: UUID())
    let later = CloudDeletions(root: root) { start.addingTimeInterval(36 * 24 * 60 * 60) }

    await later.sweep { _ in throw CloudError.missingKey }

    #expect(await later.entries().isEmpty)
    #expect(
      !FileManager.default.fileExists(atPath: root.appending(path: CloudDeletions.fileName).path))
  }

  @Test("cada pedido é apagado no serviço da sua região")
  func perSettings() async throws {
    let root = try folder()
    defer { try? FileManager.default.removeItem(at: root) }
    let europe = FakeAssemblyAI()
    let america = FakeAssemblyAI()
    let deletions = CloudDeletions(root: root)
    await deletions.markDone("na-europa", settings: CloudSettings(region: .eu), session: UUID())
    await deletions.markDone("na-america", settings: CloudSettings(region: .us), session: UUID())

    await deletions.sweep { settings in
      (settings.region == .eu ? europe : america).client(settings: settings)
    }

    #expect(europe.requests.map(\.path) == ["/v2/transcript/na-europa"])
    #expect(america.requests.map(\.path) == ["/v2/transcript/na-america"])
    #expect(await deletions.entries().isEmpty)
  }
}
