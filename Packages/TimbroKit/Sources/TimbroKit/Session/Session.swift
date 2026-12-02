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
  /// Aviso sobre uma fonte durante a gravação, como a faixa remota muda.
  public private(set) var warning: SourceWarning? {
    didSet { if warning != oldValue { onWarningChange?(warning) } }
  }

  /// Por que as vozes da faixa remota não foram separadas na última sessão processada (modelo não
  /// baixado, falha do diarizador), ou `nil`. O painel de resultado mostra o texto.
  public private(set) var voiceSeparationNote: String?

  /// A origem do áudio da reunião da gravação em andamento, ou `nil` quando grava só o microfone.
  public var sourceApp: SourceApp? { active?.sourceApp }

  /// Chamada depois de cada mudança de estado, já com o manifesto gravado.
  @ObservationIgnored
  public var onStateChange: (@MainActor (SessionState) -> Void)?

  /// Chamada quando o aviso sobre uma fonte aparece ou some.
  @ObservationIgnored
  public var onWarningChange: (@MainActor (SourceWarning?) -> Void)?

  /// O vínculo com a extensão do navegador (ticket 11). A sessão só o avisa de cada mudança de
  /// estado; as regras do vínculo vivem em `Link`.
  @ObservationIgnored
  public var link: Link?

  @ObservationIgnored private let configuration: SessionConfiguration
  @ObservationIgnored private var active: ActiveSession?
  @ObservationIgnored private var lastMicrophoneUID: String?
  @ObservationIgnored private var lastSourceApp: SourceApp?
  @ObservationIgnored private var isStarting = false
  @ObservationIgnored private var levelTask: Task<Void, Never>?
  @ObservationIgnored private var warningTask: Task<Void, Never>?

  /// Tudo o que a sessão em andamento carrega entre uma etapa e outra.
  private struct ActiveSession {
    let id: UUID
    let folder: URL
    let startedAt: Date
    let microphoneUID: String?
    let sourceApp: SourceApp?
    /// Uma faixa por fonte: o microfone, e a remota quando há uma origem escolhida.
    let tracks: [RecordingTrack]
    var timeline: Timeline
    var endedAt: Date?
    var duration: TimeInterval?
    var reports: [TrackRole: TrackReport] = [:]
    /// Documento já processado. Se a exportação falha, **Tentar novamente** parte dele, sem
    /// transcrever outra vez.
    var document: SessionDocument?
    var exportedFile: String?

    var manifestURL: URL { folder.appending(path: "manifesto.json") }
  }

  public init(configuration: SessionConfiguration) {
    self.configuration = configuration
  }

  // MARK: Iniciar

  /// **Iniciar gravação**, ou **Tentar novamente** depois de `needsPermission`. `microphone` é o
  /// UID do dispositivo escolhido, e `nil` é o microfone padrão do sistema. `sourceApp` é a origem
  /// do áudio da reunião; sem ela, grava só o microfone.
  public func start(microphone: String? = nil, sourceApp: SourceApp? = nil) async {
    guard !isStarting, canStart else {
      Log.session.notice("Iniciar ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    isStarting = true
    defer { isStarting = false }
    lastMicrophoneUID = microphone
    lastSourceApp = sourceApp

    var required: [Permission] = [.microphone]
    if sourceApp != nil { required.append(configuration.captureMethod.permission) }
    let missing = await missingPermissions(required)
    guard missing.isEmpty else {
      transition(to: .needsPermission(missing: missing))
      return
    }

    let id = configuration.makeID()
    let folder = configuration.storageRoot.appending(
      path: id.uuidString.lowercased(), directoryHint: .isDirectory)
    let clock = configuration.clock
    let startedAt = clock.now()
    // A origem da linha do tempo, igual para as duas faixas: o segundo N de cada arquivo é o
    // segundo N da gravação.
    let startHost = clock.hostTime()

    let (levels, continuation) = AsyncStream<Float>.makeStream(bufferingPolicy: .bufferingNewest(1))
    var tracks: [RecordingTrack] = []
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      tracks.append(
        RecordingTrack(
          role: .microphone, source: configuration.makeMicrophone(microphone),
          recorder: try TrackRecorder(
            url: folder.appending(path: TrackRole.microphone.fileName), origin: startHost,
            onLevel: { continuation.yield($0) })))
      if let sourceApp {
        tracks.append(
          RecordingTrack(
            role: .remote,
            source: configuration.makeMeetingAudio(sourceApp, configuration.captureMethod),
            recorder: try TrackRecorder(
              url: folder.appending(path: TrackRole.remote.fileName), origin: startHost)))
      }
    } catch {
      continuation.finish()
      for track in tracks { track.recorder.close(atHost: startHost) }
      for track in tracks { _ = track.recorder.finish() }
      try? FileManager.default.removeItem(at: folder)
      Log.session.error("Pasta da sessão: \(error.localizedDescription, privacy: .private)")
      transition(
        to: .failed(
          reason: .storage("Não foi possível criar a pasta da gravação."), recoverable: false))
      return
    }

    levelTask = Task { [weak self] in
      for await level in levels { self?.amplitude = level }
    }

    var started: [RecordingTrack] = []
    for track in tracks {
      do {
        try await track.source.start(sink: TrackSink(recorder: track.recorder), clock: clock)
        started.append(track)
      } catch {
        continuation.finish()
        levelTask?.cancel()
        levelTask = nil
        for track in started { await track.source.stop() }
        for track in tracks { track.recorder.close(atHost: startHost) }
        for track in tracks { _ = track.recorder.finish() }
        try? FileManager.default.removeItem(at: folder)
        Log.session.error("Fonte não abriu: \(error.localizedDescription, privacy: .private)")
        transition(
          to: .failed(
            reason: .capture(Self.describe(error, role: track.role, app: sourceApp)),
            recoverable: false))
        return
      }
    }

    let session = ActiveSession(
      id: id, folder: folder, startedAt: startedAt, microphoneUID: microphone,
      sourceApp: sourceApp, tracks: tracks,
      timeline: Timeline(startHost: startHost, startWallClock: startedAt))
    active = session
    transition(to: .recording(startedAt: startedAt))
    if let remote = tracks.first(where: { $0.role == .remote }), let sourceApp {
      watchForSound(on: remote.recorder, appName: sourceApp.name)
    }
  }

  private var canStart: Bool {
    switch state {
    case .ready, .needsPermission: true
    default: false
    }
  }

  /// Confere as permissões, uma por uma. Pede as que ainda não foram decididas e junta as que
  /// faltam, para o painel dizer qual é.
  private func missingPermissions(_ required: [Permission]) async -> Set<Permission> {
    var missing: Set<Permission> = []
    for permission in required {
      switch configuration.permissions.status(for: permission) {
      case .granted: break
      case .denied: missing.insert(permission)
      case .notDetermined:
        if !(await configuration.permissions.request(permission)) { missing.insert(permission) }
      }
    }
    return missing
  }

  /// A checagem de nível (Prova A, observação 2): o tap pode gravar mudo sem dar erro. Depois do
  /// prazo, se a faixa remota ainda não teve som, avisa. O aviso some quando o som chega.
  private func watchForSound(on recorder: TrackRecorder, appName: String) {
    let check = configuration.levelCheck
    warningTask = Task { [weak self] in
      try? await Task.sleep(for: check.delay)
      while !Task.isCancelled {
        if recorder.heardSound {
          self?.warning = nil
          return
        }
        self?.warning = .meetingAudioSilent(appName: appName)
        try? await Task.sleep(for: check.interval)
      }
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
    let endHost = clock.hostTime()
    session.duration = session.timeline.recordingTime(atHost: endHost)
    session.endedAt = clock.now()
    active = session
    // O painel já mostra o progresso enquanto as fontes fecham.
    transition(to: .processing(step: .transcribing, progress: 0))

    warningTask?.cancel()
    warningTask = nil
    warning = nil
    // O fim vale para as duas faixas: o que chegar depois é cortado, e quem parou antes é
    // completado com silêncio.
    for track in session.tracks { track.recorder.close(atHost: endHost) }
    for track in session.tracks { await track.source.stop() }
    levelTask?.cancel()
    levelTask = nil
    amplitude = 0
    for track in session.tracks { session.reports[track.role] = track.recorder.finish() }
    active = session

    await process()
  }

  /// **Tentar novamente**: pede a permissão de novo depois de `needsPermission`, ou refaz o que
  /// falhou sem perder a faixa.
  public func retry() async {
    switch state {
    case .needsPermission:
      await start(microphone: lastMicrophoneUID, sourceApp: lastSourceApp)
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
      voiceSeparationNote = nil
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
      var transcripts: [TrackRole: [Segment]] = [:]
      do {
        for (index, track) in session.tracks.enumerated() {
          transcripts[track.role] = try await transcribe(
            track.recorder.url, trackIndex: index, of: session.tracks.count)
        }
      } catch {
        Log.session.error("Transcrição: \(error.localizedDescription, privacy: .private)")
        transition(to: .failed(reason: .transcription(Self.describe(error)), recoverable: true))
        return
      }
      let turns = await separateVoices(of: session, transcript: transcripts[.remote])
      transition(to: .processing(step: .writingMarkdown, progress: 0))

      let duration = session.duration ?? 0
      let document = DocumentBuilder.build(
        sessionID: session.id,
        title: SessionTitle.make(
          meetingTitle: nil, startedAt: session.startedAt, timeZone: configuration.timeZone),
        startedAt: session.startedAt, duration: duration,
        sourceLabel: session.sourceApp?.name ?? "Microfone",
        microphone: transcripts[.microphone] ?? [], remote: transcripts[.remote], turns: turns,
        microphoneGaps: session.reports[.microphone]?.gaps ?? [],
        remoteGaps: session.reports[.remote]?.gaps ?? [], userName: configuration.userName,
        remoteName: configuration.otherPersonName())
      session.document = document
      active = session
      persist(
        RawTranscript(microphone: transcripts[.microphone] ?? [], remote: transcripts[.remote]),
        as: "transcricao-bruta.json", in: session.folder)
      if let turns { persist(turns, as: "turnos-de-voz.json", in: session.folder) }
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

  /// Transcreve uma faixa e leva o progresso real do motor ao estado, em ordem e sem recuar. Com
  /// duas faixas, cada uma ocupa a sua metade da barra.
  private func transcribe(_ track: URL, trackIndex: Int, of count: Int) async throws -> [Segment] {
    let (updates, continuation) = AsyncStream<Double>.makeStream()
    let consumer = Task { [weak self] in
      for await fraction in updates {
        self?.advanceTranscription(to: (Double(trackIndex) + fraction) / Double(count))
      }
    }
    defer { continuation.finish() }
    do {
      let segments = try await configuration.transcriber.transcribe(
        track: track, language: configuration.language, vocabulary: [],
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

  /// Separa as vozes da faixa remota. Devolve `nil` quando não há o que separar (só o microfone,
  /// ou sem diarizador). Se a separação não acontece (modelo não baixado, falha do diarizador), a
  /// sessão **não falha**: o texto sai com a faixa inteira como **Participante 1**, como antes do
  /// ticket 09, e `voiceSeparationNote` diz por quê.
  private func separateVoices(of session: ActiveSession, transcript: [Segment]?) async
    -> [VoiceTurn]?
  {
    voiceSeparationNote = nil
    // Uma faixa remota sem nenhuma fala transcrita não tem vozes para separar.
    guard let diarizer = configuration.diarizer, !(transcript ?? []).isEmpty,
      let remote = session.tracks.first(where: { $0.role == .remote })
    else { return nil }

    transition(to: .processing(step: .separatingVoices, progress: 0))
    do {
      return try await diarizer.diarize(track: remote.recorder.url)
    } catch {
      Log.session.error("Separação de vozes: \(error.localizedDescription, privacy: .private)")
      voiceSeparationNote = Self.describeSeparationFailure(error)
      return nil
    }
  }

  private static func describeSeparationFailure(_ error: any Error) -> String {
    switch error as? DiarizationError {
    case .modelMissing?: "As vozes não foram separadas: o modelo ainda não foi baixado."
    default: "As vozes não foram separadas: \(describe(error))"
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
      tracks: Dictionary(
        uniqueKeysWithValues: session.tracks.map { ($0.role.rawValue, $0.role.fileName) }),
      microphoneUID: session.microphoneUID, sourceApp: session.sourceApp,
      captureMethod: session.sourceApp == nil ? nil : configuration.captureMethod,
      gaps: session.reports.isEmpty ? nil : Self.manifestGaps(session.reports),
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

  private static func manifestGaps(_ reports: [TrackRole: TrackReport]) -> [SessionManifest.Gap] {
    reports.sorted { $0.key.rawValue < $1.key.rawValue }.flatMap { role, report in
      report.gaps.map {
        SessionManifest.Gap(
          track: role.rawValue, kind: $0.kind, start: $0.start, duration: $0.duration)
      }
    }
  }

  /// O texto de uma fonte que não abriu, com o nome do app quando é a remota.
  private static func describe(_ error: any Error, role: TrackRole, app: SourceApp?) -> String {
    switch role {
    case .microphone: describe(error)
    case .remote: "Não foi possível capturar o áudio do \(app?.name ?? "app"). \(describe(error))"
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
