import Foundation

/// Os prazos de uma reunião na nuvem. Os testes e o modo falso os encurtam.
public struct CloudLimits: Sendable {
  /// De quanto em quanto tempo o pedido é consultado.
  public var pollInterval: Duration = .seconds(3)
  /// O prazo da reunião inteira (compactar, enviar e esperar): a base, mais uma fração do tamanho do
  /// áudio, entre o mínimo e o máximo. Passou, vale o motor local.
  public var minimumDeadline: Duration = .seconds(180)
  public var baseDeadline: Duration = .seconds(90)
  public var deadlinePerAudioSecond: Double = 0.1
  public var maximumDeadline: Duration = .seconds(900)
  /// Falhas seguidas ao consultar (rede, servidor) antes de desistir.
  public var pollFailures = 5

  public init() {}

  public func deadline(forAudio seconds: TimeInterval) -> Duration {
    let wanted = baseDeadline + .seconds(max(0, seconds) * deadlinePerAudioSecond)
    return min(maximumDeadline, max(minimumDeadline, wanted))
  }
}

/// Como a sessão usa a nuvem (ticket 34). Sem ela, a transcrição é só local.
public struct CloudConfiguration: Sendable {
  /// **Transcrever na nuvem**, lido ao iniciar uma gravação: `nil` quando está desligado.
  public var settings: @Sendable () -> CloudSettings?
  /// O cliente do serviço escolhido, com a chave lida agora. Pode esperar o Keychain.
  public var makeTranscriber: @Sendable (CloudSettings) throws -> any CloudTranscriber
  public var limits: CloudLimits
  /// Com a nuvem ligada, se dá para oferecê-la numa **Transcrever de novo** (ticket 43): o aviso foi
  /// confirmado e há chave. Não lê a chave.
  public var isReady: @Sendable () -> Bool

  public init(
    settings: @escaping @Sendable () -> CloudSettings?,
    makeTranscriber: @escaping @Sendable (CloudSettings) throws -> any CloudTranscriber,
    limits: CloudLimits = CloudLimits(), isReady: @escaping @Sendable () -> Bool = { true }
  ) {
    self.settings = settings
    self.makeTranscriber = makeTranscriber
    self.limits = limits
    self.isReady = isReady
  }
}

/// Transcreve as faixas de uma sessão na nuvem: compacta, envia, pede, espera, guarda e apaga. Cada
/// passo fica no registro da pasta antes do seguinte, para uma queda no meio retomar o mesmo pedido.
struct CloudRun: Sendable {
  /// Uma faixa mais curta que isto o serviço não aceita.
  static let minimumDuration: TimeInterval = 0.2

  struct Track: Sendable {
    var role: TrackRole
    var url: URL
    var duration: TimeInterval
    /// A faixa teve algum som. Uma muda não vai ao serviço: não há o que transcrever.
    var hasSound: Bool

    var isWorthSending: Bool { hasSound && duration >= CloudRun.minimumDuration }
  }

  var session: UUID
  var folder: URL
  var settings: CloudSettings
  /// O idioma de Instruções, em BCP 47.
  var language: String
  var terms: [String]
  var tracks: [Track]
  var configuration: CloudConfiguration
  var deletions: CloudDeletions
  /// O preparo da cópia que vai ao serviço (ticket 40).
  var preparation = AudioPreparation()

  /// Todas as faixas ou nenhuma: se uma falha, a reunião sai do motor local. `progress` vai de 0 a 1.
  @concurrent
  func run(progress: @escaping @Sendable (Double) -> Void = { _ in }) async
    -> Result<[TrackRole: CloudTranscript], CloudError>
  {
    let started = ContinuousClock.now
    let audio = tracks.map(\.duration).max() ?? 0
    do {
      let transcripts = try await Self.within(configuration.limits.deadline(forAudio: audio)) {
        try await transcribeAll(progress)
      }
      Log.session.notice(
        "Nuvem: reunião de \(Int(audio), privacy: .public) s pronta em \(Self.elapsed(since: started), privacy: .public) s"
      )
      return .success(transcripts)
    } catch {
      let failure = CloudError.from(error)
      Log.session.notice(
        "Nuvem: falhou (\(failure.logCode, privacy: .public)) depois de \(Self.elapsed(since: started), privacy: .public) s"
      )
      return .failure(failure)
    }
  }

  private func transcribeAll(_ progress: @escaping @Sendable (Double) -> Void) async throws
    -> [TrackRole: CloudTranscript]
  {
    let record = RecordKeeper(folder: folder, settings: settings)
    let meter = ProgressMeter(roles: tracks.map(\.role), report: progress)
    // A chave só sai do cofre se alguma faixa ainda precisa do serviço.
    var needsService = false
    for track in tracks where track.isWorthSending {
      if await record.track(track.role).transcript == nil { needsService = true }
    }
    let service = needsService ? try configuration.makeTranscriber(settings) : nil
    return try await withThrowingTaskGroup(of: (TrackRole, CloudTranscript).self) { group in
      for track in tracks {
        group.addTask {
          let transcript = try await transcribe(track, with: service, record: record, meter: meter)
          await meter.set(track.role, to: 1)
          return (track.role, transcript)
        }
      }
      var transcripts: [TrackRole: CloudTranscript] = [:]
      for try await (role, transcript) in group { transcripts[role] = transcript }
      return transcripts
    }
  }

  private func transcribe(
    _ track: Track, with service: (any CloudTranscriber)?, record: RecordKeeper,
    meter: ProgressMeter
  ) async throws -> CloudTranscript {
    let saved = await record.track(track.role)
    if let transcript = saved.transcript { return transcript }
    guard track.isWorthSending else { return CloudTranscript() }
    guard let service else { throw CloudError.missingKey }
    if let request = saved.request {
      Log.session.notice(
        "Nuvem: faixa \(track.role.rawValue, privacy: .public), retoma o pedido sem novo envio")
      do {
        return try await wait(
          for: request, of: track, with: service, record: record, meter: meter)
      } catch CloudError.notFound {
        // O pedido sumiu do serviço: a faixa começa do zero.
        await record.update(track.role) { $0 = CloudRecord.Track() }
      }
    }
    // Sem fala nenhuma (ticket 39), nada vai ao serviço.
    guard let request = try await create(for: track, with: service, record: record, meter: meter)
    else { return CloudTranscript() }
    return try await wait(for: request, of: track, with: service, record: record, meter: meter)
  }

  /// O pedido da faixa: reaproveita o áudio já enviado, ou compacta e envia. `nil` quando não há o
  /// que enviar.
  private func create(
    for track: Track, with service: any CloudTranscriber, record: RecordKeeper, meter: ProgressMeter
  ) async throws -> String? {
    if let upload = await record.track(track.role).upload {
      do {
        return try await submit(upload, for: track, with: service, record: record, meter: meter)
      } catch CloudError.refused, CloudError.forbidden, CloudError.notFound {
        // O áudio enviado antes pode já ter saído do serviço.
        await record.update(track.role) {
          $0.upload = nil
          $0.map = nil
        }
      }
    }
    guard let sent = try await send(track, with: service) else { return nil }
    let upload = sent.upload
    // O mapa fica anotado com o envio: depois de uma queda, o resultado volta aos instantes da faixa.
    await record.update(track.role) {
      $0.upload = upload
      $0.map = sent.map
    }
    await meter.set(track.role, to: 0.45)
    return try await submit(upload, for: track, with: service, record: record, meter: meter)
  }

  private func send(_ track: Track, with service: any CloudTranscriber) async throws
    -> (upload: String, map: TimeMap?)?
  {
    let file = folder.appending(path: CloudAudio.fileName(for: track.role))
    defer { try? FileManager.default.removeItem(at: file) }
    var started = ContinuousClock.now
    // O microfone vai sem o eco da reunião (ticket 41), quando ela teve som.
    let meeting = tracks.first { $0.role == .remote && $0.hasSound }?.url
    let prepared = try await preparation.prepare(
      track: track.url, reference: track.role == .microphone ? meeting : nil, in: folder)
    defer { prepared.discard() }
    guard let audio = prepared.url else { return nil }
    do {
      try await CloudAudio.compress(audio, to: file)
    } catch {
      if Task.isCancelled { throw CancellationError() }
      Log.session.error("Nuvem, envio: \(error.localizedDescription, privacy: .private)")
      throw CloudError.audio
    }
    let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
    Log.session.notice(
      "Nuvem: faixa \(track.role.rawValue, privacy: .public), \(Int(track.duration), privacy: .public) s em \(size / 1_000, privacy: .public) KB, compactada em \(Self.elapsed(since: started), privacy: .public) s"
    )
    started = ContinuousClock.now
    let upload = try await service.upload(file)
    Log.session.notice(
      "Nuvem: faixa \(track.role.rawValue, privacy: .public), enviada em \(Self.elapsed(since: started), privacy: .public) s"
    )
    return (upload, prepared.map)
  }

  private func submit(
    _ upload: String, for track: Track, with service: any CloudTranscriber, record: RecordKeeper,
    meter: ProgressMeter
  ) async throws -> String {
    let started = ContinuousClock.now
    let job = CloudJob(language: language, separatesVoices: track.role == .remote, terms: terms)
    let role = track.role
    // Um pedido que o serviço aceitou precisa ser anotado para ser apagado: ele não é abandonado no
    // meio, mesmo que a outra faixa falhe ou o prazo passe.
    let request = try await Task { [deletions, settings, session] in
      let request = try await service.submit(upload, job: job)
      // A nota da exclusão vem antes do registro: uma queda no meio não deixa pedido sem dono.
      await deletions.add(request, settings: settings, session: session)
      await record.update(role) { $0.request = request }
      return request
    }.value
    await meter.set(track.role, to: 0.5)
    Log.session.notice(
      "Nuvem: faixa \(track.role.rawValue, privacy: .public), pedido criado em \(Self.elapsed(since: started), privacy: .public) s"
    )
    return request
  }

  private func wait(
    for request: String, of track: Track, with service: any CloudTranscriber, record: RecordKeeper,
    meter: ProgressMeter
  ) async throws -> CloudTranscript {
    let started = ContinuousClock.now
    // Só para a barra andar enquanto o serviço trabalha.
    let expected = 20 + track.duration * 0.05
    var failures = 0
    while true {
      try Task.checkCancellation()
      do {
        if case .completed(let heard) = try await service.status(of: request) {
          // O serviço leu a cópia: os instantes voltam aos da faixa antes de tudo.
          let transcript = heard.restored(by: await record.track(track.role).map)
          // No disco antes de apagar no serviço.
          await record.update(track.role) { $0.transcript = transcript }
          await deletions.markDone(request, settings: settings, session: session)
          sweepInBackground()
          Log.session.notice(
            "Nuvem: faixa \(track.role.rawValue, privacy: .public), pronta \(Self.elapsed(since: started), privacy: .public) s depois"
          )
          return transcript
        }
        failures = 0
      } catch let error as CloudError {
        if error == .failedToTranscribe {
          // Este pedido não vai sair: o próximo começa do zero.
          await deletions.markDone(request, settings: settings, session: session)
          await record.update(track.role) { $0 = CloudRecord.Track() }
          sweepInBackground()
        }
        guard error.isTransient else { throw error }
        failures += 1
        guard failures < configuration.limits.pollFailures else { throw error }
      }
      let waited = (ContinuousClock.now - started) / .seconds(1)
      await meter.set(track.role, to: 0.5 + 0.45 * min(1, waited / expected))
      try await Task.sleep(for: configuration.limits.pollInterval)
    }
  }

  /// A exclusão não segura o documento.
  private func sweepInBackground() {
    let deletions = deletions
    let make = configuration.makeTranscriber
    Task { await deletions.sweep(using: make) }
  }

  /// O que vier primeiro: as faixas ou o fim do prazo, que cancela o resto.
  private static func within<Value: Sendable>(
    _ limit: Duration, _ operation: @escaping @Sendable () async throws -> Value
  ) async throws -> Value {
    try await withThrowingTaskGroup(of: Value?.self) { group in
      group.addTask { try await operation() }
      group.addTask {
        try await Task.sleep(for: limit)
        return nil
      }
      defer { group.cancelAll() }
      guard let first = try await group.next(), let value = first else { throw CloudError.timedOut }
      return value
    }
  }

  private static func elapsed(since start: ContinuousClock.Instant) -> String {
    String(format: "%.1f", (ContinuousClock.now - start) / .seconds(1))
  }
}

/// O registro da pasta, uma escrita de cada vez.
private actor RecordKeeper {
  private var record: CloudRecord
  private let folder: URL

  init(folder: URL, settings: CloudSettings) {
    self.folder = folder
    record = CloudRecord.read(in: folder, settings: settings)
  }

  func track(_ role: TrackRole) -> CloudRecord.Track {
    record.tracks[role.rawValue] ?? CloudRecord.Track()
  }

  func update(_ role: TrackRole, _ change: @Sendable (inout CloudRecord.Track) -> Void) {
    var track = track(role)
    change(&track)
    record.tracks[role.rawValue] = track
    do {
      try record.write(in: folder)
    } catch {
      // Sem o registro, uma queda reenviaria o áudio; a reunião segue.
      Log.session.error("Registro da nuvem: \(error.localizedDescription, privacy: .private)")
    }
  }
}

/// A barra de **Preparando transcrição**: a média das faixas, sem recuar.
private actor ProgressMeter {
  private var fractions: [TrackRole: Double]
  private var reported = 0.0
  private let report: @Sendable (Double) -> Void

  init(roles: [TrackRole], report: @escaping @Sendable (Double) -> Void) {
    fractions = Dictionary(uniqueKeysWithValues: roles.map { ($0, 0) })
    self.report = report
  }

  func set(_ role: TrackRole, to fraction: Double) {
    fractions[role] = max(fractions[role] ?? 0, min(max(fraction, 0), 1))
    let average = fractions.values.reduce(0, +) / Double(max(fractions.count, 1))
    guard average > reported else { return }
    reported = average
    report(average)
  }
}
