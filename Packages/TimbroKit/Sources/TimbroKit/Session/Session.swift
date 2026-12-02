import Foundation
import Observation

/// Único dono do estado de uma gravação, do **Iniciar** ao arquivo salvo (especificação, seções
/// 4.1 e 5). Liga permissões, captura, transcrição e exportação, e grava o manifesto a cada
/// transição. Uma ação inválida no estado atual é ignorada e registrada no log.
@MainActor
@Observable
public final class Session {
  public private(set) var state: SessionState = .ready
  /// Nível do microfone, de 0 a 1. Publicado à parte do estado para a interface não redesenhar
  /// tudo a cada buffer.
  public private(set) var amplitude: Float = 0

  /// Chamada depois de cada mudança de estado, já com o manifesto gravado.
  @ObservationIgnored
  public var onStateChange: (@MainActor (SessionState) -> Void)?

  /// O vínculo com a extensão do navegador (ticket 11). A sessão só o avisa de cada mudança de
  /// estado; as regras do vínculo vivem em `Link`.
  @ObservationIgnored
  public var link: Link?

  @ObservationIgnored private let configuration: SessionConfiguration
  @ObservationIgnored private var active: ActiveSession?
  @ObservationIgnored private var lastMicrophoneUID: String?
  @ObservationIgnored private var isStarting = false
  @ObservationIgnored private var levelTask: Task<Void, Never>?

  /// Tudo o que a sessão em andamento carrega entre uma etapa e outra.
  private struct ActiveSession {
    let id: UUID
    let folder: URL
    let startedAt: Date
    let microphoneUID: String?
    let writer: TrackWriter
    let source: any AudioSource
    var timeline: Timeline
    var endedAt: Date?
    var duration: TimeInterval?
    /// Documento já processado. Se a exportação falha, **Tentar novamente** parte dele, sem
    /// transcrever outra vez.
    var document: SessionDocument?
    var exportedFile: String?

    var trackURL: URL { folder.appending(path: "microfone.caf") }
    var manifestURL: URL { folder.appending(path: "manifesto.json") }
  }

  public init(configuration: SessionConfiguration) {
    self.configuration = configuration
  }

  // MARK: Iniciar

  /// **Iniciar gravação**, ou **Tentar novamente** depois de `needsPermission`. `microphone` é o
  /// UID do dispositivo escolhido, e `nil` é o microfone padrão do sistema.
  public func start(microphone: String? = nil) async {
    guard !isStarting, canStart else {
      Log.session.notice("Iniciar ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    isStarting = true
    defer { isStarting = false }
    lastMicrophoneUID = microphone

    guard await microphoneIsAllowed() else {
      transition(to: .needsPermission(missing: [.microphone]))
      return
    }

    let id = configuration.makeID()
    let folder = configuration.storageRoot.appending(
      path: id.uuidString.lowercased(), directoryHint: .isDirectory)
    let writer: TrackWriter
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      writer = try TrackWriter(url: folder.appending(path: "microfone.caf"))
    } catch {
      try? FileManager.default.removeItem(at: folder)
      Log.session.error("Pasta da sessão: \(error.localizedDescription, privacy: .private)")
      transition(
        to: .failed(
          reason: .storage("Não foi possível criar a pasta da gravação."), recoverable: false))
      return
    }

    let clock = configuration.clock
    let startedAt = clock.now()
    let source = configuration.makeMicrophone(microphone)
    let session = ActiveSession(
      id: id, folder: folder, startedAt: startedAt, microphoneUID: microphone, writer: writer,
      source: source, timeline: Timeline(startHost: clock.hostTime(), startWallClock: startedAt))

    let (levels, continuation) = AsyncStream<Float>.makeStream(bufferingPolicy: .bufferingNewest(1))
    levelTask = Task { [weak self] in
      for await level in levels { self?.amplitude = level }
    }

    do {
      try await source.start(
        writer: writer, clock: clock, onLevel: { continuation.yield($0) })
    } catch {
      continuation.finish()
      levelTask?.cancel()
      levelTask = nil
      writer.finish()
      try? FileManager.default.removeItem(at: folder)
      Log.session.error("Microfone não abriu: \(error.localizedDescription, privacy: .private)")
      transition(to: .failed(reason: .capture(Self.describe(error)), recoverable: false))
      return
    }

    active = session
    transition(to: .recording(startedAt: startedAt))
  }

  private var canStart: Bool {
    switch state {
    case .ready, .needsPermission: true
    default: false
    }
  }

  private func microphoneIsAllowed() async -> Bool {
    switch configuration.permissions.status(for: .microphone) {
    case .granted: true
    case .denied: false
    case .notDetermined: await configuration.permissions.request(.microphone)
    }
  }

  // MARK: Encerrar

  /// **Encerrar gravação**: fecha a faixa, transcreve e salva o Markdown.
  public func stop() async {
    guard case .recording = state, var session = active else {
      Log.session.notice("Encerrar ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    let clock = configuration.clock
    session.duration = session.timeline.recordingTime(atHost: clock.hostTime())
    session.endedAt = clock.now()
    active = session
    // O painel já mostra o progresso enquanto o microfone fecha.
    transition(to: .processing(step: .transcribing, progress: 0))

    await session.source.stop()
    levelTask?.cancel()
    levelTask = nil
    amplitude = 0
    session.writer.finish()

    await process()
  }

  /// **Tentar novamente**: pede a permissão de novo depois de `needsPermission`, ou refaz o que
  /// falhou sem perder a faixa.
  public func retry() async {
    switch state {
    case .needsPermission:
      await start(microphone: lastMicrophoneUID)
    case .failed(_, recoverable: true):
      await process()
    default:
      Log.session.notice("Tentar novamente ignorado no estado \(self.state.kind, privacy: .public)")
    }
  }

  /// Fecha o painel de resultado e volta a `ready`. Depois de salvo, a faixa e os arquivos da
  /// sessão são apagados, salvo com **Manter áudio**. Uma falha recuperável guarda a sessão.
  public func dismiss() {
    switch state {
    case .saved:
      if let active, !configuration.keepAudio {
        try? FileManager.default.removeItem(at: active.folder)
      }
      active = nil
      transition(to: .ready)
    case .failed, .needsPermission:
      active = nil
      transition(to: .ready)
    default:
      Log.session.notice("Fechar ignorado no estado \(self.state.kind, privacy: .public)")
    }
  }

  // MARK: Processamento

  private func process() async {
    guard var session = active else { return }

    if session.document == nil {
      transition(to: .processing(step: .transcribing, progress: 0))
      let segments: [Segment]
      do {
        segments = try await transcribe(session)
      } catch {
        Log.session.error("Transcrição: \(error.localizedDescription, privacy: .private)")
        transition(to: .failed(reason: .transcription(Self.describe(error)), recoverable: true))
        return
      }
      transition(to: .processing(step: .writingMarkdown, progress: 0))

      let duration = session.duration ?? 0
      let document = DocumentBuilder.microphoneOnly(
        sessionID: session.id,
        title: SessionTitle.make(
          meetingTitle: nil, startedAt: session.startedAt, timeZone: configuration.timeZone),
        startedAt: session.startedAt, duration: duration, segments: segments,
        userName: configuration.userName)
      session.document = document
      active = session
      persist(segments, as: "transcricao-bruta.json", in: session.folder)
      persist(document, as: "documento.json", in: session.folder)
    } else {
      transition(to: .processing(step: .writingMarkdown, progress: 0))
    }

    guard let document = session.document else { return }
    do {
      let result = try configuration.exporter.export(
        document, to: configuration.destination(), timeZone: configuration.timeZone)
      session.exportedFile = result.url.lastPathComponent
      active = session
      transition(
        to: .saved(file: result.url, version: document.version, needsReview: false))
    } catch {
      Log.session.error("Exportação: \(error.localizedDescription, privacy: .private)")
      transition(to: .failed(reason: .export(Self.describe(error)), recoverable: true))
    }
  }

  /// Transcreve a faixa e leva o progresso real do motor ao estado, em ordem e sem recuar.
  private func transcribe(_ session: ActiveSession) async throws -> [Segment] {
    let (updates, continuation) = AsyncStream<Double>.makeStream()
    let consumer = Task { [weak self] in
      for await fraction in updates { self?.advanceTranscription(to: fraction) }
    }
    defer { continuation.finish() }
    do {
      let segments = try await configuration.transcriber.transcribe(
        track: session.trackURL, language: configuration.language, vocabulary: [],
        progress: { continuation.yield($0) })
      continuation.finish()
      await consumer.value
      return segments
    } catch {
      continuation.finish()
      await consumer.value
      throw error
    }
  }

  private func advanceTranscription(to fraction: Double) {
    guard case .processing(.transcribing, let current) = state, fraction > current else { return }
    // Atualiza só o que a tela mostra: o manifesto registra a etapa, não cada ponto percentual.
    transition(to: .processing(step: .transcribing, progress: min(fraction, 1)), persist: false)
  }

  // MARK: Transições

  private func transition(to newState: SessionState, persist writeManifest: Bool = true) {
    state = newState
    if writeManifest { saveManifest() }
    link?.sessionDidChange(to: newState, sessionID: active?.id)
    onStateChange?(newState)
  }

  private func saveManifest() {
    guard let session = active else { return }
    var manifest = SessionManifest(
      id: session.id, state: state.kind, startedAt: session.startedAt,
      endedAt: session.endedAt, duration: session.duration,
      tracks: ["microphone": "microfone.caf"], microphoneUID: session.microphoneUID,
      exportedFile: session.exportedFile, version: session.document?.version,
      updatedAt: configuration.clock.now())
    switch state {
    case .processing(let step, _): manifest.step = step.rawValue
    case .failed(let reason, _): manifest.failure = reason.kind
    default: break
    }
    do {
      try manifest.write(to: session.manifestURL)
    } catch {
      Log.session.error("Manifesto: \(error.localizedDescription, privacy: .private)")
    }
  }

  private func persist<Value: Encodable>(_ value: Value, as name: String, in folder: URL) {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    do {
      try encoder.encode(value).write(to: folder.appending(path: name), options: .atomic)
    } catch {
      Log.session.error(
        "\(name, privacy: .public): \(error.localizedDescription, privacy: .private)")
    }
  }

  private static func describe(_ error: any Error) -> String {
    switch error {
    case let error as LocalizedError: error.errorDescription ?? error.localizedDescription
    case let error as ExportError:
      switch error {
      case .folderUnavailable: "A pasta de destino não está disponível."
      case .writeFailed: "Não foi possível gravar o arquivo na pasta de destino."
      }
    default: error.localizedDescription
    }
  }
}
