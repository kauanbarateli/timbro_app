import Foundation
import Observation

/// Único dono do estado de uma gravação, do **Iniciar** ao arquivo salvo (especificação, seções
/// 4.1 e 5). Liga permissões, captura, transcrição e exportação, e grava o manifesto a cada
/// transição. Uma ação inválida no estado atual é ignorada e registrada no log.
@MainActor
@Observable
public final class Session {
  public private(set) var state: SessionState = .ready
  /// Nível de cada faixa, de 0 a 1 (RMS), a no máximo 30 Hz. Publicado à parte do estado para a
  /// interface não redesenhar tudo a cada buffer.
  public private(set) var levels = TrackLevels()
  /// Nível do microfone, de 0 a 1.
  public var amplitude: Float { levels.microphone }
  /// Aviso sobre uma fonte durante a gravação, como a faixa remota muda ou cai.
  public private(set) var warning: SourceWarning? {
    didSet { if warning != oldValue { onWarningChange?(warning) } }
  }
  /// Por que a gravação está pausada, enquanto está.
  public private(set) var pauseReason: PauseReason?
  /// Por que a gravação acabou antes de a pessoa encerrar. `nil` numa gravação encerrada por ela.
  public private(set) var stopReason: StopReason?

  /// Por que as vozes da faixa remota não foram separadas na última sessão processada (modelo não
  /// baixado, falha do diarizador), ou `nil`. O painel de resultado mostra o texto.
  public private(set) var voiceSeparationNote: String?
  /// Por que a transcrição não saiu pelo motor escolhido (o modelo do Parakeet sumiu), ou `nil`. O
  /// texto saiu pela Apple.
  public private(set) var engineNote: String?
  /// Por que a última sessão processada não saiu da nuvem (ticket 34), ou `nil`. O texto saiu do
  /// motor local.
  public private(set) var cloudNote: String?
  /// O motor que fez a última **Transcrever de novo** (ticket 43), ou por que ela não saiu.
  public private(set) var retranscriptionNote: String?
  private var retranscriptionFailed = false

  /// O andamento da organização pelo Claude da sessão salva que está na tela.
  public private(set) var organization = OrganizationStatus.off
  /// O andamento da limpeza no Mac (ticket 42) da sessão salva que está na tela.
  public private(set) var cleanup = CleanupStatus.off
  /// Das reuniões anteriores, quantas foram limpas no Mac e quantas não desde que a gravação da
  /// tela começou.
  private var earlierCleaned = 0
  private var earlierNotCleaned = 0
  /// As organizações de sessões já fechadas que falharam, a mais antiga primeiro.
  private var organizationProblems: [OrganizationProblem] = []
  /// Quantas reuniões anteriores foram organizadas desde que a gravação da tela começou.
  private var earlierOrganized = 0
  /// A que o painel pronto avisa agora: **Tentar de novo** (`retryOrganization`) ou **Entendi**
  /// (`dismissOrganizationProblem`). Enquanto uma gravação está sendo iniciada, nenhuma.
  public var organizationProblem: OrganizationProblem? {
    isStarting ? nil : organizationProblems.first
  }

  /// O que o painel de arquivo salvo diz: o andamento da organização ou da limpeza no Mac, o que
  /// houve com as reuniões anteriores, a nova transcrição e os avisos da nuvem, do motor e das
  /// vozes, um por linha, ou `nil` se não há nada.
  public var savedNote: String? {
    let current = [organization.note, cleanup.note]
    let notes =
      (current + earlierNotes + [retranscriptionNote, cloudNote, engineNote, voiceSeparationNote])
      .compactMap { $0 }
    return notes.isEmpty ? nil : notes.joined(separator: "\n")
  }

  /// Se há notícia das reuniões anteriores em `savedNote`.
  public var hasEarlierNotes: Bool { earlierNotes.contains { $0 != nil } }

  private var earlierNotes: [String?] {
    let organized: String? =
      switch earlierOrganized {
      case 0: nil
      case 1: "A reunião anterior foi organizada."
      default: "As \(earlierOrganized) reuniões anteriores foram organizadas."
      }
    let failed: String? =
      switch organizationProblems.count {
      case 0: nil
      case 1: "Uma reunião anterior não foi organizada."
      default: "\(organizationProblems.count) reuniões anteriores não foram organizadas."
      }
    let cleaned: String? =
      switch earlierCleaned {
      case 0: nil
      case 1: "A reunião anterior foi limpa no Mac."
      default: "As \(earlierCleaned) reuniões anteriores foram limpas no Mac."
      }
    let notCleaned: String? =
      switch earlierNotCleaned {
      case 0: nil
      case 1: "Uma reunião anterior não foi limpa no Mac. A transcrição está salva."
      default:
        "\(earlierNotCleaned) reuniões anteriores não foram limpas no Mac. As transcrições estão salvas."
      }
    return [organized, failed, cleaned, notCleaned]
  }

  /// A gravação interrompida que o painel oferece processar ou descartar, enquanto o estado é
  /// `interrupted`.
  public private(set) var recovery: RecoverySummary?
  /// Diz que a retenção apagou sessões com mais de 7 dias ao abrir o app. Fica até a pessoa ler
  /// (`acknowledgeRetentionNotice`).
  public private(set) var retentionNotice: String?

  /// A origem do áudio da reunião da gravação em andamento, ou `nil` quando grava só o microfone.
  public var sourceApp: SourceApp? { active?.sourceApp }

  /// Chamada depois de cada mudança de estado, já com o manifesto gravado.
  @ObservationIgnored
  public var onStateChange: (@MainActor (SessionState) -> Void)?

  /// Chamada quando o andamento da organização muda sem mudança de estado. Com ela, o arquivo do
  /// estado `saved` pode ter passado a ser o organizado.
  @ObservationIgnored
  public var onOrganizationChange: (@MainActor () -> Void)?

  /// O mesmo, para o andamento da limpeza no Mac.
  @ObservationIgnored
  public var onCleanupChange: (@MainActor () -> Void)?

  /// Chamada quando o aviso sobre uma fonte aparece ou some.
  @ObservationIgnored
  public var onWarningChange: (@MainActor (SourceWarning?) -> Void)?

  /// O vínculo com a extensão do navegador (ticket 11). A sessão só o avisa de cada mudança de
  /// estado; as regras do vínculo vivem em `Link`.
  @ObservationIgnored
  public var link: Link? {
    didSet {
      link?.onSignalAccepted = { [weak self] signal, linkID in
        self?.recordSignal(signal, linkID: linkID)
      }
    }
  }

  @ObservationIgnored private let configuration: SessionConfiguration
  /// A fila da organização pelo Claude, quando há quem organize.
  @ObservationIgnored private var organizations: OrganizationQueue?
  /// A fila da limpeza no Mac, quando há um modelo.
  @ObservationIgnored private var cleanups: CleanupQueue?
  @ObservationIgnored private var active: ActiveSession?
  @ObservationIgnored private var lastMicrophoneUID: String?
  @ObservationIgnored private var lastSourceApp: SourceApp?
  @ObservationIgnored private var isStarting = false
  @ObservationIgnored private var levelTask: Task<Void, Never>?
  @ObservationIgnored private var warningTask: Task<Void, Never>?
  /// As vigílias da gravação: quedas, disco e repouso do Mac.
  @ObservationIgnored private var monitorTasks: [Task<Void, Never>] = []
  /// Pausas e retomadas das fontes, uma depois da outra, na ordem em que a pessoa pediu.
  @ObservationIgnored private var sourceControl: Task<Void, Never>?
  @ObservationIgnored private var warningFlags = WarningFlags()
  /// As gravações das partes salvas ao vivo (transcrição e vozes), uma depois da outra.
  @ObservationIgnored private var partialWrites: Task<Void, Never>?
  /// Sessões que o app encontrou ao abrir e ainda não ofereceu, a seguinte primeiro.
  @ObservationIgnored private var pendingSessions: [StoredSession] = []
  /// A sessão interrompida que o painel está oferecendo agora.
  @ObservationIgnored private var offered: StoredSession?
  /// A nova transcrição em andamento: o **Cancelar** a interrompe, e a seguinte espera o motor
  /// largar o áudio.
  @ObservationIgnored private var retranscriptionTask: Task<Void, Never>?
  /// O que falta apagar no serviço de transcrição na nuvem, quando há nuvem.
  @ObservationIgnored private let cloudDeletions: CloudDeletions?

  /// O que cada vigília já viu, para o aviso ser o mais importante entre eles.
  private struct WarningFlags {
    var microphoneStalled = false
    var meetingAudioStalled = false
    var meetingAudioSilent = false
    var microphoneSwitchedTo: String?
  }

  /// O que o ponto de salvamento da transcrição ao vivo gravou por último. Até onde cada faixa está
  /// coberta fica na própria parte salva.
  private struct SavedMark {
    var revision = 0
    /// Tempo gravado quando salvou.
    var recorded: TimeInterval = 0
  }

  /// Tudo o que a sessão em andamento carrega entre uma etapa e outra.
  private struct ActiveSession {
    let id: UUID
    let folder: URL
    let startedAt: Date
    let microphoneUID: String?
    let sourceApp: SourceApp?
    /// As instruções do modo Local como estavam ao iniciar. Valem a sessão inteira, mesmo que
    /// Configurações mude no meio.
    var instructions: LocalInstructions
    /// Uma faixa por fonte: o microfone, e a remota quando há uma origem escolhida.
    let tracks: [RecordingTrack]
    var timeline: Timeline
    /// O motivo de cada pausa de `timeline.pauses`, na mesma ordem.
    var pauseReasons: [PauseReason] = []
    var endedAt: Date?
    var duration: TimeInterval?
    var reports: [TrackRole: TrackReport] = [:]
    /// Documento já processado. Se a exportação falha, **Tentar novamente** parte dele, sem
    /// transcrever outra vez.
    var document: SessionDocument?
    var exportedFile: String?
    /// A **Transcrever de novo** pedida e ainda não concluída. Vai no manifesto (ticket 43).
    var retranscription: RetranscriptionRequest?
    /// Os transcritores ao vivo, um por faixa, enquanto grava e até o processamento pegar o que têm
    /// (ticket 28). Vazio quando a gravação só é transcrita ao parar.
    var live: [TrackRole: LiveTranscriber] = [:]
    /// O que o ao vivo já finalizou: vai ao `transcricao-parcial.json` e é o que o processamento
    /// aproveita, também na recuperação.
    var partial: PartialTranscript?
    var saved = SavedMark()
    /// O separador de vozes ao vivo da faixa remota, enquanto grava e até ele terminar (ticket 33).
    var liveVoices: LiveDiarizer?
    /// As janelas que ele já ouviu: vão ao `vozes-parciais.json` e são o que o processamento
    /// aproveita, também na recuperação.
    var voices: PartialVoices?
    /// A nuvem como estava ao iniciar (ticket 34), ou `nil` para transcrever só no Mac.
    var cloud: CloudSettings?

    // O que uma sessão recuperada do disco traz no lugar das fontes e do relógio da gravação.
    var recoveredFiles: [TrackFile] = []
    var recoveredPauses: [SessionManifest.Pause]?
    var recoveredCaptureMethod: CaptureMethod?

    var manifestURL: URL { folder.appending(path: "manifesto.json") }

    /// Os arquivos das faixas, gravadas agora ou recuperadas.
    var trackFiles: [TrackFile] {
      tracks.isEmpty
        ? recoveredFiles : tracks.map { TrackFile(role: $0.role, url: $0.recorder.url) }
    }
  }

  private struct TrackFile {
    let role: TrackRole
    let url: URL
  }

  public init(configuration: SessionConfiguration) {
    self.configuration = configuration
    let clock = configuration.clock
    cloudDeletions = configuration.cloud.map { _ in
      CloudDeletions(root: configuration.storageRoot) { clock.now() }
    }
    organizations = configuration.organizer.map {
      OrganizationQueue(
        organizer: $0, exporter: configuration.exporter, timeZone: configuration.timeZone,
        isEnabled: configuration.organizesWithClaude)
    }
    organizations?.onEnd = { [weak self] job, end in self?.organizationEnded(job, end) }
    cleanups = configuration.cleanupModel.map {
      CleanupQueue(model: $0, exporter: configuration.exporter, timeZone: configuration.timeZone)
    }
    cleanups?.onEnd = { [weak self] job, end in self?.cleanupEnded(job, end) }
    cleanups?.onProgress = { [weak self] job, percent in self?.cleanupAdvanced(job, percent) }
  }

  // MARK: Iniciar

  /// **Iniciar gravação**, ou **Tentar novamente** depois de `needsPermission`. Do arquivo salvo,
  /// fecha a sessão da tela e começa a próxima, sem esperar a organização dela. `microphone` é o
  /// UID do dispositivo escolhido, e `nil` é o microfone padrão do sistema. `sourceApp` é a origem
  /// do áudio da reunião; sem ela, grava só o microfone.
  public func start(microphone: String? = nil, sourceApp: SourceApp? = nil) async {
    guard !isStarting else {
      Log.session.notice("Iniciar ignorado: já há uma gravação sendo iniciada")
      return
    }
    isStarting = true
    defer { isStarting = false }
    leaveSavedSession()
    guard canStart else {
      Log.session.notice("Iniciar ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    earlierOrganized = 0
    earlierCleaned = 0
    earlierNotCleaned = 0
    // Quem começa a gravar já seguiu em frente: o aviso da retenção não volta mais.
    retentionNotice = nil
    lastMicrophoneUID = microphone
    lastSourceApp = sourceApp

    var required: [Permission] = [.microphone]
    if sourceApp != nil { required.append(configuration.captureMethod.permission) }
    let missing = await missingPermissions(required)
    guard missing.isEmpty else {
      transition(to: .needsPermission(missing: missing))
      return
    }

    let disk = configuration.diskCheck
    if let free = disk.freeBytes(), free < disk.startMinimum {
      transition(
        to: .failed(
          reason: .storage(
            "O Mac tem menos de \(disk.startMinimum / 1_000_000) MB livres. Libere espaço para gravar."
          ), recoverable: false))
      return
    }

    let frozenInstructions = configuration.frozenInstructions()
    let frozenCloud = configuration.cloud?.settings()
    let id = configuration.makeID()
    let folder = configuration.storageRoot.appending(
      path: id.uuidString.lowercased(), directoryHint: .isDirectory)
    var live: [TrackRole: LiveTranscriber] = [:]
    for role in sourceApp == nil ? [TrackRole.microphone] : [.microphone, .remote] {
      live[role] = await makeLiveTranscriber(for: frozenInstructions)
    }
    let voices = sourceApp == nil ? nil : await makeLiveDiarizer()
    let clock = configuration.clock
    let startedAt = clock.now()
    // A origem da linha do tempo, igual para as duas faixas: o segundo N de cada arquivo é o
    // segundo N da gravação.
    let startHost = clock.hostTime()

    resetRecordingFeedback()
    let (levelSamples, continuation) = AsyncStream<LevelSample>.makeStream(
      bufferingPolicy: .bufferingNewest(8))
    var tracks: [RecordingTrack] = []
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      tracks.append(
        RecordingTrack(
          role: .microphone, source: configuration.makeMicrophone(microphone),
          recorder: try TrackRecorder(
            url: folder.appending(path: TrackRole.microphone.fileName), origin: startHost,
            onLevel: LevelPublisher(role: .microphone, clock: clock, continuation: continuation)
              .publish, onAudio: Self.tap(of: live[.microphone]))))
      if let sourceApp {
        tracks.append(
          RecordingTrack(
            role: .remote,
            source: configuration.makeMeetingAudio(sourceApp, configuration.captureMethod),
            recorder: try TrackRecorder(
              url: folder.appending(path: TrackRole.remote.fileName), origin: startHost,
              onLevel: LevelPublisher(role: .remote, clock: clock, continuation: continuation)
                .publish, onAudio: Self.tap(of: live[.remote], voices))))
      }
    } catch {
      continuation.finish()
      for track in tracks { track.recorder.close(atHost: startHost) }
      for track in tracks { _ = track.recorder.finish() }
      await Self.abandon(live, voices)
      try? FileManager.default.removeItem(at: folder)
      Log.session.error("Pasta da sessão: \(error.localizedDescription, privacy: .private)")
      transition(
        to: .failed(
          reason: .storage("Não foi possível criar a pasta da gravação."), recoverable: false))
      return
    }

    levelTask = Task { [weak self] in
      for await sample in levelSamples { self?.apply(sample) }
    }

    var started: [RecordingTrack] = []
    for track in tracks {
      do {
        let role = track.role
        try await track.source.start(
          sink: TrackSink(
            recorder: track.recorder,
            onEvent: { [weak self] event in
              Task { @MainActor in self?.handle(event, from: role) }
            }),
          clock: clock)
        started.append(track)
      } catch {
        continuation.finish()
        levelTask?.cancel()
        levelTask = nil
        levels = TrackLevels()
        for track in started { await track.source.stop() }
        for track in tracks { track.recorder.close(atHost: startHost) }
        for track in tracks { _ = track.recorder.finish() }
        await Self.abandon(live, voices)
        try? FileManager.default.removeItem(at: folder)
        Log.session.error("Fonte não abriu: \(error.localizedDescription, privacy: .private)")
        transition(
          to: .failed(
            reason: .capture(Self.describe(error, role: track.role, app: sourceApp)),
            recoverable: false))
        return
      }
    }

    var session = ActiveSession(
      id: id, folder: folder, startedAt: startedAt, microphoneUID: microphone,
      sourceApp: sourceApp, instructions: frozenInstructions, tracks: tracks,
      timeline: Timeline(startHost: startHost, startWallClock: startedAt))
    session.live = live
    session.liveVoices = voices
    session.cloud = frozenCloud
    if !live.isEmpty {
      session.partial = PartialTranscript(
        engine: .apple, language: frozenInstructions.locale.identifier(.bcp47))
    }
    active = session
    transition(to: .recording(startedAt: startedAt))
    if let remote = tracks.first(where: { $0.role == .remote }), let sourceApp {
      watchForSound(on: remote.recorder, appName: sourceApp.name)
    }
    startMonitors()
  }

  /// **Nova gravação**, no painel de arquivo salvo: volta aos controles sem perder nada da sessão
  /// da tela.
  public func prepareNewRecording() {
    guard case .saved = state else {
      Log.session.notice("Nova gravação ignorada no estado \(self.state.kind, privacy: .public)")
      return
    }
    leaveSavedSession()
  }

  /// Sai do arquivo salvo. Uma organização em andamento segue na fila; uma que falhou vira o aviso
  /// do painel pronto, com **Tentar de novo**.
  private func leaveSavedSession() {
    guard case .saved = state else { return }
    finishSession(keeping: failedOrganization())
  }

  /// A organização da sessão da tela que falhou, para o aviso do painel pronto guardar.
  private func failedOrganization() -> OrganizationProblem? {
    guard let active, case .failed(let failure) = organization, let document = active.document
    else { return nil }
    return OrganizationProblem(job: job(for: document, of: active), failure: failure)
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
          self?.warningFlags.meetingAudioSilent = false
          self?.refreshWarning()
          return
        }
        self?.warningFlags.meetingAudioSilent = true
        self?.refreshWarning()
        try? await Task.sleep(for: check.interval)
      }
    }
  }

  // MARK: Encerrar

  /// **Encerrar gravação**: fecha a faixa, transcreve e salva o Markdown. Vale também com a
  /// gravação pausada.
  public func stop() async {
    await stop(reason: nil)
  }

  /// `reason` é o motivo quando a gravação acaba sem a pessoa pedir (o disco encheu).
  private func stop(reason: StopReason?) async {
    switch state {
    case .recording, .paused: break
    default:
      Log.session.notice("Encerrar ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    guard var session = active else { return }
    let clock = configuration.clock
    let endHost = clock.hostTime()
    // Uma pausa em aberto acaba aqui: o que se gravou fica como estava na pausa.
    session.duration = session.timeline.recordingTime(atHost: endHost)
    session.timeline.resume(atHost: endHost)
    session.endedAt = clock.now()
    active = session
    stopReason = reason
    pauseReason = nil
    // O painel já mostra o progresso enquanto as fontes fecham.
    transition(to: .processing(step: firstStep(of: session), progress: 0))

    stopMonitors()
    warningTask?.cancel()
    warningTask = nil
    resetWarnings()
    // O fim vale para as duas faixas: o que chegar depois é cortado, e quem parou antes é
    // completado com silêncio.
    for track in session.tracks { track.recorder.close(atHost: endHost) }
    await sourceControl?.value
    sourceControl = nil
    for track in session.tracks { await track.source.stop() }
    levelTask?.cancel()
    levelTask = nil
    levels = TrackLevels()
    for track in session.tracks { session.reports[track.role] = track.recorder.finish() }
    active = session

    await process()
  }

  // MARK: Pausar e continuar

  /// **Pausar**: as faixas param onde estão, e a pausa não conta na duração. O vínculo com a
  /// extensão recebe `collect: false`.
  public func pause() async {
    await pause(reason: .user)
  }

  private func pause(reason: PauseReason) async {
    guard case .recording = state, var session = active else {
      Log.session.notice("Pausar ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    let host = configuration.clock.hostTime()
    session.timeline.pause(atHost: host)
    session.pauseReasons.append(reason)
    active = session
    for track in session.tracks { track.recorder.pause(atHost: host) }
    pauseReason = reason
    // Parado, a faixa não tem nível nem queda.
    levels = TrackLevels()
    warningFlags.microphoneStalled = false
    warningFlags.meetingAudioStalled = false
    refreshWarning()
    link?.pause()
    transition(to: .paused(elapsed: session.timeline.recordingTime(atHost: host)))
    controlSources(of: session.tracks, { await $0.source.pause() })
    await sourceControl?.value
  }

  /// **Continuar gravação**: a faixa segue na mesma posição da linha do tempo. Com o disco abaixo
  /// do limite, encerra em vez de continuar.
  public func resume() async {
    guard case .paused = state, var session = active else {
      Log.session.notice("Continuar ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    let disk = configuration.diskCheck
    if let free = disk.freeBytes(), free < disk.stopBelow {
      await stop(reason: .diskFull)
      return
    }
    let clock = configuration.clock
    let host = clock.hostTime()
    session.timeline.resume(atHost: host)
    active = session
    for track in session.tracks { track.recorder.resume(atHost: host) }
    pauseReason = nil
    link?.resume()
    // O início efetivo anda para a frente: agora menos ele é o tempo gravado.
    transition(
      to: .recording(
        startedAt: clock.now().addingTimeInterval(-session.timeline.recordingTime(atHost: host))))
    controlSources(of: session.tracks, { await $0.source.resume() })
    await sourceControl?.value
  }

  /// Pausa ou retoma as fontes em ordem: um pedido não passa na frente do anterior, mesmo que
  /// `pause` e `continuar` venham em seguida.
  private func controlSources(
    of tracks: [RecordingTrack], _ action: @escaping @Sendable (RecordingTrack) async -> Void
  ) {
    let previous = sourceControl
    sourceControl = Task {
      await previous?.value
      for track in tracks { await action(track) }
    }
  }

  /// **Tentar novamente**: pede a permissão de novo depois de `needsPermission`, ou refaz o que
  /// falhou sem perder a faixa.
  public func retry() async {
    switch state {
    case .needsPermission:
      await start(microphone: lastMicrophoneUID, sourceApp: lastSourceApp)
    case .failed(_, recoverable: true), .exportPending:
      await process()
    default:
      Log.session.notice("Tentar novamente ignorado no estado \(self.state.kind, privacy: .public)")
    }
  }

  /// Fecha o painel de resultado e volta a `ready`. Depois de salvo, a faixa e os arquivos da
  /// sessão são apagados (retenção da D16), salvo com **Manter áudio**. Uma falha recuperável ou
  /// uma exportação pendente guarda a sessão: ela volta a ser oferecida ao abrir o app, por até
  /// 7 dias. Uma organização que falhou também guarda a pasta e vira o aviso do painel pronto, com
  /// **Tentar de novo**. Se ao abrir o app havia mais de uma sessão a resolver, a seguinte aparece.
  public func dismiss() {
    switch state {
    case .saved:
      leaveSavedSession()
    case .failed, .needsPermission, .exportPending:
      active = nil
      cloudNote = nil
      retranscriptionNote = nil
      organization = .off
      cleanup = .off
      finishAndPresentNext()
    default:
      Log.session.notice("Fechar ignorado no estado \(self.state.kind, privacy: .public)")
    }
  }

  /// Volta a `ready`, a menos que ainda haja uma sessão encontrada ao abrir o app para oferecer.
  private func finishAndPresentNext() {
    if !presentNextPending() { transition(to: .ready) }
  }

  // MARK: Ao abrir o app

  /// Ao abrir o app (ticket 08; especificação, seções 5, 11 e 12):
  /// 1. apaga as sessões pendentes com mais de 7 dias, e `retentionNotice` avisa;
  /// 2. tenta de novo as exportações que ficaram pendentes: `saved`, ou `exportPending` se a pasta
  ///    ainda não serve;
  /// 3. oferece a gravação que parou no meio (`interrupted`): `recover(_:)` ou `discard()`.
  /// Com mais de uma sessão a resolver, a seguinte aparece quando a anterior se resolve. Ignorada
  /// fora de `ready`.
  public func resumePendingSessions() {
    guard case .ready = state else {
      Log.session.notice(
        "Retomar sessões ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    let store = SessionStore(root: configuration.storageRoot)
    let removed = store.removeExpired(at: configuration.clock.now())
    if !removed.isEmpty { retentionNotice = RetentionNotice.message(removed: removed.count) }
    // O que ficou por apagar no serviço, inclusive das sessões que acabaram de vencer.
    sweepCloud()

    let found = store.sessions()
    resumeOrganizations(found)
    resumeCleanups(found)
    // As exportações pendentes primeiro: se a pasta voltou, resolvem sem perguntar nada.
    pendingSessions =
      found.filter { $0.fate == .exportPending } + found.filter { $0.fate == .interrupted }
    presentNextPending()
  }

  /// **Processar o que foi gravado**: transcreve as faixas e o manifesto que sobraram e salva o
  /// Markdown. As pausas e lacunas já registradas valem; o documento já processado, se a queda foi
  /// durante a gravação do arquivo, não é refeito.
  public func recover(_ id: UUID) async {
    guard case .interrupted(let current) = state, current == id, let stored = offered,
      stored.id == id
    else {
      Log.session.notice("Recuperar ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    // Uma **Transcrever de novo** que caiu ao escrever recomeça do que havia antes dela.
    if stored.manifest?.retranscription != nil {
      RetranscriptionBackup.restore(in: stored.folder, exporter: configuration.exporter)
    }
    guard let session = makeActive(from: stored) else {
      Log.session.notice("Recuperar: a pasta da sessão não se lê")
      return
    }
    offered = nil
    recovery = nil
    resetRecordingFeedback()
    stopReason = stored.manifest?.endReason.flatMap(StopReason.init(rawValue:))
    active = session
    // Uma queda no meio de uma **Transcrever de novo** a retoma; o resto processa a gravação.
    if session.retranscription != nil { await runRetranscription() } else { await process() }
  }

  /// **Descartar**: apaga a pasta da gravação interrompida. Numa **Transcrever de novo**
  /// interrompida é **Manter a anterior**: nada é apagado.
  public func discard() {
    guard case .interrupted(let id) = state, let stored = offered, stored.id == id else {
      Log.session.notice("Descartar ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    if stored.manifest?.retranscription != nil {
      keepPreviousTranscript(of: stored)
      return
    }
    do {
      try FileManager.default.removeItem(at: stored.folder)
    } catch {
      Log.session.error("Descartar: \(error.localizedDescription, privacy: .private)")
    }
    // O pedido de uma gravação descartada é apagado no serviço.
    sweepCloud()
    offered = nil
    recovery = nil
    finishAndPresentNext()
  }

  /// **Escolher outro local**: exporta o documento já processado para `folder`, sem reprocessar.
  /// Só vale em `exportPending`. Se a pasta também falhar, a sessão continua pendente.
  public func export(to folder: URL) {
    guard case .exportPending = state, let session = active, let document = session.document else {
      Log.session.notice("Escolher local ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    exportDocument(document, of: session, to: folder)
  }

  /// A pessoa leu o aviso de que sessões antigas foram apagadas.
  public func acknowledgeRetentionNotice() {
    retentionNotice = nil
  }

  /// Apresenta a próxima sessão que o app encontrou ao abrir. Devolve falso se não há mais nada.
  @discardableResult
  private func presentNextPending() -> Bool {
    while !pendingSessions.isEmpty {
      let stored = pendingSessions.removeFirst()
      switch stored.fate {
      case .exportPending:
        if let session = makeActive(from: stored), let document = session.document {
          active = session
          exportDocument(
            document, of: session, to: configuration.destination(), persistFailure: false)
          return true
        }
        // O documento não abre: vale como uma gravação interrompida, e reprocessa.
        if offer(stored) { return true }
      case .interrupted:
        if offer(stored) { return true }
      case .finished, .unreadable:
        continue
      }
    }
    return false
  }

  /// Mostra **Gravação interrompida** para a sessão. Não mexe no manifesto: ele segue dizendo onde
  /// a gravação parou, e o prazo de 7 dias continua contando do que foi escrito por último.
  private func offer(_ stored: StoredSession) -> Bool {
    guard let manifest = stored.manifest else { return false }
    offered = stored
    recovery = RecoverySummary(
      sessionID: stored.id, startedAt: manifest.startedAt,
      recordedDuration: Self.recordedDuration(of: stored), sourceName: manifest.sourceApp?.name,
      retranscription: manifest.retranscription?.name)
    transition(to: .interrupted(sessionID: stored.id))
    return true
  }

  /// Segundos de áudio que a sessão tem no disco: o da faixa mais longa. Se a gravação chegou a ser
  /// encerrada, vale a duração que o manifesto guardou.
  private static func recordedDuration(of stored: StoredSession) -> TimeInterval {
    guard let manifest = stored.manifest else { return 0 }
    if manifest.endedAt != nil, let duration = manifest.duration { return duration }
    return manifest.tracks.values.map {
      TrackFileProbe.duration(of: stored.folder.appending(path: $0))
    }.max() ?? 0
  }

  /// Remonta a sessão a partir da pasta, sem fontes nem relógio: só o que o processamento usa.
  private func makeActive(from stored: StoredSession) -> ActiveSession? {
    guard let manifest = stored.manifest else { return nil }
    var files: [TrackFile] = []
    var reports: [TrackRole: TrackReport] = [:]
    for role in [TrackRole.microphone, .remote] {
      guard let name = manifest.tracks[role.rawValue] else { continue }
      let url = stored.folder.appending(path: name)
      guard FileManager.default.fileExists(atPath: url.path) else { continue }
      files.append(TrackFile(role: role, url: url))
      let frames = TrackFileProbe.frames(of: url)
      reports[role] = TrackReport(
        fileName: name, frames: frames, duration: Double(frames) / TrackFormat.sampleRate,
        gaps: (manifest.gaps ?? []).filter { $0.track == role.rawValue }.map {
          TrackGap(kind: $0.kind, start: $0.start, duration: $0.duration)
        }, resyncs: 0, heardSound: true)
    }

    var session = ActiveSession(
      id: stored.id, folder: stored.folder, startedAt: manifest.startedAt,
      microphoneUID: manifest.microphoneUID, sourceApp: manifest.sourceApp,
      // As instruções congeladas ao iniciar valem também na recuperação (ticket 18).
      instructions: manifest.instructions ?? configuration.frozenInstructions(), tracks: [],
      timeline: Timeline(startHost: 0, startWallClock: manifest.startedAt))
    session.reports = reports
    session.recoveredFiles = files
    // Com a nuvem congelada, a recuperação consulta o pedido que o registro da pasta guarda.
    session.cloud = manifest.cloud
    session.recoveredPauses = manifest.pauses
    session.recoveredCaptureMethod = manifest.captureMethod
    session.endedAt = manifest.endedAt ?? manifest.updatedAt
    session.duration = Self.recordedDuration(of: stored)
    session.exportedFile = manifest.exportedFile
    session.document = Self.loadDocument(in: stored.folder)
    session.retranscription = manifest.retranscription
    // A parte que o ao vivo já tinha salvo, só com a Apple congelada e o recurso ligado.
    if configuration.liveTranscriber != nil, configuration.transcribesLive(),
      session.instructions.engine == .apple
    {
      session.partial = PartialTranscript.read(
        in: stored.folder, engine: .apple,
        language: session.instructions.locale.identifier(.bcp47),
        durations: Dictionary(
          uniqueKeysWithValues: reports.map { ($0.key.rawValue, $0.value.duration) }))
    }
    // As janelas de vozes já ouvidas, só com o recurso ligado. O motor de transcrição não importa.
    if configuration.windowDiarizer != nil, configuration.transcribesLive(),
      let remote = reports[.remote]
    {
      session.voices = PartialVoices.read(
        in: stored.folder, shape: configuration.diarizationLimits.windows,
        duration: remote.duration)
    }
    return session
  }

  /// O `documento.json` que o processamento deixou na pasta, se está inteiro.
  private static func loadDocument(in folder: URL) -> SessionDocument? {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    guard let data = try? Data(contentsOf: folder.appending(path: "documento.json")) else {
      return nil
    }
    return try? decoder.decode(SessionDocument.self, from: data)
  }

  /// Encerra a sessão salva: apaga a pasta, salvo com **Manter áudio**, e volta a `ready`, ou
  /// apresenta a próxima sessão encontrada ao abrir o app. Com o Claude ou a limpeza no Mac ainda
  /// trabalhando nela, ou com uma falha a resolver (`problem`), a pasta fica até isso acabar.
  private func finishSession(keeping problem: OrganizationProblem? = nil) {
    if let active {
      let isHeld =
        problem != nil || organizations?.contains(active.id) == true
        || cleanups?.contains(active.id) == true
      if isHeld, var record = OrganizationRecord.read(in: active.folder) {
        record.isClosed = true
        record.write(in: active.folder)
      } else {
        OrganizationRecord.remove(in: active.folder)
      }
      if isHeld, var record = CleanupRecord.read(in: active.folder) {
        record.isClosed = true
        record.write(in: active.folder)
      } else {
        CleanupRecord.remove(in: active.folder)
      }
      if configuration.keepAudio {
        saveManifest(stateName: SessionManifest.keptState)
      } else if !isHeld {
        try? FileManager.default.removeItem(at: active.folder)
      }
    }
    if let problem { organizationProblems.append(problem) }
    active = nil
    voiceSeparationNote = nil
    engineNote = nil
    cloudNote = nil
    retranscriptionNote = nil
    organization = .off
    cleanup = .off
    earlierOrganized = 0
    earlierCleaned = 0
    earlierNotCleaned = 0
    finishAndPresentNext()
  }

  // MARK: Revisão de falantes (ticket 10)

  /// **Revisar falantes**: abre a revisão do documento salvo. Devolve o que a janela precisa, ou
  /// `nil` se não há documento salvo para revisar.
  public func beginReview() -> ReviewContext? {
    guard case .saved = state, let active, let document = active.document else {
      Log.session.notice("Revisar ignorado no estado \(self.state.kind, privacy: .public)")
      return nil
    }
    var context = ReviewContext.load(
      document: document,
      remoteTrack: active.trackFiles.first { $0.role == .remote }?.url,
      signalLog: active.folder.appending(path: SignalLog.fileName))
    context.retranscription = retranscriptionOptions()
    transition(to: .reviewing)
    return context
  }

  /// **Salvar revisão**: grava o documento corrigido como a próxima versão do arquivo, no mesmo
  /// exportador da primeira versão. Se a exportação falha, o painel oferece **Tentar novamente**,
  /// que grava o documento já revisado.
  public func saveReview(_ draft: SessionDocument) {
    guard case .reviewing = state, var session = active else {
      Log.session.notice("Salvar revisão ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    // A limpeza que terminou com a revisão aberta não se perde.
    let document = Review.finalized(draft).takingCleanedText(from: session.document ?? draft)
    session.document = document
    active = session
    retranscriptionNote = nil
    Self.persist(document, as: "documento.json", in: session.folder)
    // Uma organização ou uma limpeza em andamento é da versão com os nomes antigos: não pode
    // escrever mais.
    forgetOrganization(of: session)
    cleanups?.cancel(session.id)
    do {
      // O versionamento do ticket 08: substitui o arquivo da última exportação, ou salva ao lado
      // se a pessoa o editou por fora.
      let result = try configuration.exporter.exportNextVersion(
        of: document, sessionFolder: session.folder, fallbackFolder: configuration.destination(),
        timeZone: configuration.timeZone, format: session.instructions.format)
      session.exportedFile = result.url.lastPathComponent
      active = session
      refine(document, of: session)
      transition(
        to: .saved(
          file: result.url, version: result.version, needsReview: Review.needsReview(document)))
    } catch let error as ExportError {
      Log.session.error("Exportação da revisão: \(String(describing: error), privacy: .private)")
      transition(to: .exportPending(reason: ExportFailure(error)))
    } catch {
      Log.session.error("Exportação da revisão: \(error.localizedDescription, privacy: .private)")
      transition(to: .failed(reason: .export(Self.describe(error)), recoverable: true))
    }
  }

  /// **Sair sem revisar**: o arquivo continua como está, e a sessão volta a `ready`, com a pasta
  /// apagada conforme a retenção. Uma organização que falhou vira o aviso do painel pronto.
  public func leaveReview() {
    guard case .reviewing = state else {
      Log.session.notice("Sair da revisão ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    finishSession(keeping: failedOrganization())
  }

  // MARK: Transcrever de novo (ticket 43)

  /// O que a nova transcrição tem a dizer no estado atual.
  public var retranscription: RetranscriptionStatus {
    switch state {
    case .processing:
      active?.retranscription.map { .running(engine: $0.name) } ?? .none
    case .interrupted:
      recovery?.retranscription == nil ? .none : .interrupted
    case .saved:
      retranscriptionNote.map { .finished(note: $0, failed: retranscriptionFailed) } ?? .none
    default: .none
    }
  }

  /// Os motores que podem ouvir de novo a gravação da tela: no arquivo salvo e na revisão, e só com
  /// as faixas no disco. Vazio quando a ação não existe.
  public func retranscriptionOptions() -> [RetranscriptionOption] {
    switch state {
    case .saved, .reviewing: break
    default: return []
    }
    guard let active, active.document != nil, let audio = Self.audio(of: active) else { return [] }
    let hasTurns = Self.loadTurns(in: active.folder) != nil
    let separating = !hasTurns && configuration.diarizer != nil ? audio.remote : 0
    return retranscriptionRequests().map { request in
      let time = RetranscriptionEstimate.text(
        for: request, audio: audio.total, separating: separating,
        hasTerms: !active.instructions.vocabulary.isEmpty)
      return RetranscriptionOption(
        choice: request.choice, name: request.name,
        detail: time ?? "pela sua conta; o áudio sai do Mac")
    }
  }

  /// **Transcrever de novo** com o motor escolhido: o mesmo caminho por arquivo, sobre as mesmas
  /// vozes e os mesmos nomes, na próxima versão do `.md`. `draft` é o documento da revisão aberta,
  /// com o que a pessoa já corrigiu: ele fica guardado mesmo que a nova transcrição não saia.
  public func retranscribe(
    with choice: RetranscriptionChoice, keeping draft: SessionDocument? = nil
  ) async {
    guard !retranscriptionOptions().isEmpty,
      let request = retranscriptionRequests().first(where: { $0.choice == choice }),
      var session = active
    else {
      Log.session.notice(
        "Transcrever de novo ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    if case .reviewing = state, let draft, draft.sessionID == session.id {
      // A limpeza no Mac que terminou com a revisão aberta não se perde.
      let kept = draft.takingCleanedText(from: session.document ?? draft)
      session.document = kept
      Self.persist(kept, as: "documento.json", in: session.folder)
    }
    session.retranscription = request
    active = session
    // Uma cópia que sobrou de uma passada anterior não vale para esta.
    RetranscriptionBackup.remove(in: session.folder)
    await runRetranscription()
  }

  /// **Cancelar** a nova transcrição: volta ao arquivo salvo de antes. O motor que ainda estiver
  /// ouvindo é avisado, e o que ele devolver é ignorado.
  public func cancelRetranscription() {
    guard case .processing(let step, _) = state, step != .writingMarkdown,
      active?.retranscription != nil
    else {
      Log.session.notice(
        "Cancelar a nova transcrição ignorado no estado \(self.state.kind, privacy: .public)")
      return
    }
    retranscriptionTask?.cancel()
    Log.session.notice("Transcrever de novo: cancelado")
    showPreviousTranscript(note: nil)
  }

  /// Os pedidos que podem rodar agora.
  private func retranscriptionRequests() -> [RetranscriptionRequest] {
    var requests = [RetranscriptionRequest(choice: .apple)]
    if let version = (configuration.parakeet as? any ParakeetTranscribing)?.installedVersion {
      requests.append(RetranscriptionRequest(choice: .parakeet, parakeetModel: version))
    }
    if cloudDeletions != nil, let cloud = configuration.cloud, let settings = cloud.settings(),
      cloud.isReady()
    {
      requests.append(RetranscriptionRequest(choice: .cloud, cloud: settings))
    }
    return requests
  }

  /// O que a nova transcrição ouve: o microfone e, se a reunião tinha uma origem, a faixa remota,
  /// com os segundos de cada uma. `nil` se falta alguma no disco.
  private static func audio(of session: ActiveSession) -> (
    total: TimeInterval, remote: TimeInterval
  )? {
    var seconds: [TrackRole: TimeInterval] = [:]
    for file in session.trackFiles where FileManager.default.fileExists(atPath: file.url.path) {
      let duration = session.reports[file.role]?.duration ?? TrackFileProbe.duration(of: file.url)
      if duration > 0 { seconds[file.role] = duration }
    }
    guard let microphone = seconds[.microphone],
      session.sourceApp == nil || seconds[.remote] != nil
    else { return nil }
    let remote = seconds[.remote] ?? 0
    return (microphone + remote, remote)
  }

  private static func loadTurns(in folder: URL) -> [VoiceTurn]? {
    guard let data = try? Data(contentsOf: folder.appending(path: "turnos-de-voz.json")),
      let turns = try? JSONDecoder().decode([VoiceTurn].self, from: data), !turns.isEmpty
    else { return nil }
    return turns
  }

  private func runRetranscription() async {
    guard let session = active, let request = session.retranscription else { return }
    guard session.document != nil, Self.audio(of: session) != nil else {
      showPreviousTranscript(note: "Não transcrevi de novo: o áudio não está mais no Mac.")
      return
    }
    retranscriptionNote = nil
    // A organização do texto de antes não pode gravar por cima do novo: o registro dela fica, e ela
    // volta se a nova transcrição não sair.
    organizations?.cancel(session.id)
    Log.session.notice("Transcrever de novo: motor \(request.choice.rawValue, privacy: .public)")
    let step: ProcessingStep = request.choice == .cloud ? .transcribingInCloud : .transcribing
    transition(to: .processing(step: step, progress: 0))
    let previous = retranscriptionTask
    let id = session.id
    let task = Task { [weak self] in
      // Um motor que não larga o áudio ao ser cancelado não disputa com o seguinte. O progresso
      // atrasado dele não vale para esta passada.
      await previous?.value
      self?.restartProgress(step, of: id)
      await self?.listenAgain(request, of: id)
    }
    retranscriptionTask = task
    await task.value
  }

  private func restartProgress(_ step: ProcessingStep, of id: UUID) {
    guard !Task.isCancelled, active?.id == id, case .processing(step, let progress) = state,
      progress > 0
    else { return }
    transition(to: .processing(step: step, progress: 0), persist: false)
  }

  /// Ouve as faixas de novo e, com o texto pronto, grava a próxima versão.
  private func listenAgain(_ request: RetranscriptionRequest, of id: UUID) async {
    guard !Task.isCancelled, let session = active, session.id == id, let old = session.document
    else { return }
    // O mesmo caminho por arquivo da sessão, com o motor do pedido e sem as partes ouvidas ao vivo.
    var listening = session
    listening.instructions = request.applied(to: session.instructions)
    listening.partial = nil
    listening.voices = nil
    listening.cloud = request.cloud
    let notes = (cloudNote, engineNote, voiceSeparationNote)
    var turns = Self.loadTurns(in: session.folder)
    let transcripts: [TrackRole: [Segment]]
    do {
      if request.choice == .cloud {
        guard let run = startCloud(of: listening) else { throw CloudError.missingKey }
        let heard = try await withTaskCancellationHandler {
          await run.value
        } onCancel: {
          run.cancel()
        }.get()
        transcripts = heard.mapValues(\.segments)
        turns = turns ?? heard[.remote].map(\.turns).flatMap { $0.isEmpty ? nil : $0 }
      } else {
        guard
          let engine = request.choice == .parakeet
            ? configuration.parakeet : configuration.transcriber
        else { throw TranscriptionError.engineModelMissing(request.name) }
        transcripts = try await transcribeTracks(of: listening, with: engine)
      }
      try Task.checkCancellation()
    } catch {
      await finishCloud(of: listening)
      guard !Task.isCancelled, active?.id == id else { return }
      Log.session.error("Transcrever de novo: \(error.localizedDescription, privacy: .private)")
      (cloudNote, engineNote, voiceSeparationNote) = notes
      let reason = (error as? CloudError)?.message ?? Self.describe(error)
      showPreviousTranscript(
        note: "Não transcrevi de novo \(request.phrase): \(reason) A anterior continua salva.")
      return
    }
    // Sem turnos salvos, as vozes são separadas como no processamento normal.
    var separation: String?
    if turns == nil {
      turns = await separateVoices(
        of: listening, transcript: transcripts[.remote], settling: Task {})
      separation = voiceSeparationNote
      // O painel já voltou ao arquivo de antes: o aviso desta separação não é dele.
      if Task.isCancelled { voiceSeparationNote = notes.2 }
    }
    guard !Task.isCancelled, let current = active, current.id == id else {
      await finishCloud(of: listening)
      return
    }
    transition(to: .processing(step: .writingMarkdown, progress: 0))
    var document = Relinking.retranscribed(
      old, microphone: transcripts[.microphone] ?? [], remote: transcripts[.remote], turns: turns)
    // O **ouvido como** vale para o texto novo também (ticket 37), com as grafias da gravação.
    document = TermAliases(instructions: listening.instructions).apply(to: document)
    document = suggestNames(for: document, in: current)
    // A versão passa à frente também da organizada, que o documento não conta.
    if let last = ExportLedger.read(in: current.folder).last {
      document.version = max(document.version, last.version + 1)
    }
    do {
      // O que há no disco agora: uma queda no meio da escrita volta a isto.
      let rendered = MarkdownRenderer.render(
        document, timeZone: configuration.timeZone, format: current.instructions.format)
      try RetranscriptionBackup.save(in: current.folder, writing: Data(rendered.utf8))
      let result = try configuration.exporter.exportNextVersion(
        of: document, sessionFolder: current.folder, fallbackFolder: configuration.destination(),
        timeZone: configuration.timeZone, format: current.instructions.format)
      document.version = result.version
      keep(document, heard: transcripts, turns: turns, file: result.url)
      Log.session.notice("Transcrever de novo: versão \(result.version, privacy: .public) salva")
      retranscriptionNote = "Transcrito de novo \(request.phrase)."
      retranscriptionFailed = false
      (cloudNote, engineNote, voiceSeparationNote) = (nil, nil, separation)
      if let saved = active {
        // A limpeza era do texto de antes.
        forgetCleanup(of: saved)
        refine(document, of: saved)
      }
      transition(
        to: .saved(
          file: result.url, version: result.version, needsReview: Review.needsReview(document)))
      // Só depois de o manifesto saber que o pedido foi cumprido.
      RetranscriptionBackup.remove(in: current.folder)
    } catch let error as ExportError {
      Log.session.error("Exportação: \(String(describing: error), privacy: .private)")
      keep(document, heard: transcripts, turns: turns, file: nil)
      (cloudNote, engineNote, voiceSeparationNote) = (nil, nil, separation)
      // O que havia de organização e de limpeza era do texto de antes.
      if let pending = active {
        forgetOrganization(of: pending)
        forgetCleanup(of: pending)
      }
      transition(to: .exportPending(reason: ExportFailure(error)))
      RetranscriptionBackup.remove(in: current.folder)
    } catch {
      Log.session.error("Exportação: \(error.localizedDescription, privacy: .private)")
      (cloudNote, engineNote, voiceSeparationNote) = notes
      showPreviousTranscript(
        note: "Não transcrevi de novo: \(Self.describe(error)) A anterior continua salva.")
      RetranscriptionBackup.remove(in: current.folder)
    }
    await finishCloud(of: listening)
  }

  /// O texto novo passa a ser o da sessão, e o pedido está cumprido.
  private func keep(
    _ document: SessionDocument, heard: [TrackRole: [Segment]], turns: [VoiceTurn]?, file: URL?
  ) {
    guard var session = active else { return }
    session.document = document
    if let file { session.exportedFile = file.lastPathComponent }
    session.retranscription = nil
    active = session
    Self.persist(
      RawTranscript(microphone: heard[.microphone] ?? [], remote: heard[.remote]),
      as: "transcricao-bruta.json", in: session.folder)
    if let turns { Self.persist(turns, as: "turnos-de-voz.json", in: session.folder) }
    Self.persist(document, as: "documento.json", in: session.folder)
  }

  /// Volta ao arquivo salvo da sessão da tela, como o exportador o deixou, sem o pedido pendente.
  private func showPreviousTranscript(note: String?) {
    guard var session = active, let document = session.document else {
      active = nil
      finishAndPresentNext()
      return
    }
    session.retranscription = nil
    active = session
    retranscriptionNote = note
    // Uma nota aqui é sempre o motivo de não ter saído; cancelar não deixa nota.
    retranscriptionFailed = note != nil
    let last = ExportLedger.read(in: session.folder).last
    let file =
      last?.url
      ?? configuration.destination().appending(path: session.exportedFile ?? "\(document.title).md")
    restoreOrganization(of: session)
    restoreCleanup(of: session)
    transition(
      to: .saved(
        file: file, version: last?.version ?? document.version,
        needsReview: Review.needsReview(document)))
  }

  /// A organização do texto que continua salvo volta a ser o que era: a que a nova transcrição
  /// interrompeu anda de onde parou, e a que falhou ou ficou pronta continua dita.
  private func restoreOrganization(of session: ActiveSession) {
    guard let organizations, let document = session.document,
      let record = OrganizationRecord.read(in: session.folder)
    else { return }
    switch record.stage {
    case .pending:
      guard !organizations.contains(session.id) else { return }
      organization = .organizing
      organizations.submit(job(for: document, of: session))
    case .failed: organization = .failed(record.failure ?? .claudeFailed)
    case .done: organization = .organized
    }
  }

  /// O mesmo para a limpeza no Mac do texto que continua salvo. Depois de uma queda no meio da
  /// nova transcrição, a pendente anda de onde parou, e a resolvida não é refeita.
  private func restoreCleanup(of session: ActiveSession) {
    guard let cleanups, let document = session.document,
      let record = CleanupRecord.read(in: session.folder)
    else { return }
    switch record.stage {
    case .pending:
      guard !cleanups.contains(session.id) else { return }
      cleanup = .cleaning(percent: 0)
      cleanups.submit(cleanupJob(for: document, of: session))
    case .failed: cleanup = .failed(record.failure ?? .modelFailed)
    case .done:
      guard cleanup == .off else { return }
      cleanup = document.isCleaned ? .cleaned(kept: 0) : .unchanged
    }
  }

  /// **Manter a anterior**, numa nova transcrição que o app não terminou: o `.md` e a pasta ficam
  /// como estavam antes do pedido. Se a queda veio antes da escrita, nada mudou, e nada é gravado.
  private func keepPreviousTranscript(of stored: StoredSession) {
    offered = nil
    recovery = nil
    RetranscriptionBackup.restore(in: stored.folder, exporter: configuration.exporter)
    guard let session = makeActive(from: stored), session.document != nil else {
      finishAndPresentNext()
      return
    }
    active = session
    showPreviousTranscript(note: nil)
    Task { await finishCloud(of: session) }
  }

  // MARK: Organização pelo Claude (ticket 24)

  /// **Tentar de novo**: organiza a sessão salva da tela, ou a sessão do aviso.
  public func retryOrganization() {
    if case .saved = state, case .failed = organization, let active, let document = active.document
    {
      organization = .organizing
      organizations?.submit(job(for: document, of: active))
    } else if case .ready = state, let problem = organizationProblem {
      organizationProblems.removeFirst()
      organizations?.submit(problem.job)
    } else {
      Log.session.notice(
        "Tentar organizar de novo ignorado em \(self.state.kind, privacy: .public)")
      return
    }
    Log.session.notice("Organização: nova tentativa pedida")
    onOrganizationChange?()
  }

  /// **Entendi**, no aviso de uma organização que falhou: a transcrição fica como está.
  public func dismissOrganizationProblem() {
    guard !organizationProblems.isEmpty else { return }
    releaseOrganized(organizationProblems.removeFirst().job.folder)
    onOrganizationChange?()
  }

  /// Ao fechar o app: encerra o `claude` em andamento. A organização fica pendente e é refeita na
  /// próxima abertura.
  public func cancelOrganizations() {
    organizations?.cancelAll()
  }

  /// O que roda depois de salvar: a organização pelo Claude ou, sem ela, a limpeza no Mac.
  private func refine(_ document: SessionDocument, of session: ActiveSession) {
    organize(document, of: session)
    if organization == .organizing {
      forgetCleanup(of: session)
    } else if organizations == nil || !configuration.organizesWithClaude() {
      cleanUp(document, of: session)
    }
  }

  /// Manda a reunião recém-salva ao Claude, se **Organizar com o Claude** está ligado.
  private func organize(_ document: SessionDocument, of session: ActiveSession) {
    forgetOrganization(of: session)
    guard let organizations, configuration.organizesWithClaude(),
      MeetingOrganizer.canOrganize(document)
    else { return }
    organization = .organizing
    organizations.submit(job(for: document, of: session))
  }

  private func forgetOrganization(of session: ActiveSession) {
    organizations?.cancel(session.id)
    OrganizationRecord.remove(in: session.folder)
    organization = .off
  }

  private func job(for document: SessionDocument, of session: ActiveSession) -> OrganizationJob {
    OrganizationJob(
      sessionID: session.id, folder: session.folder, document: document,
      instructions: session.instructions)
  }

  private func organizationEnded(_ job: OrganizationJob, _ end: OrganizationEnd) {
    let isOnScreen = active?.id == job.sessionID
    switch end {
    case .organized(let result):
      if isOnScreen {
        organization = .organized
        adopt(result)
      } else {
        earlierOrganized += 1
        releaseOrganized(job.folder)
      }
    case .failed(let failure):
      if isOnScreen {
        organization = .failed(failure)
      } else {
        organizationProblems.append(OrganizationProblem(job: job, failure: failure))
      }
    case .switchedOff:
      if isOnScreen {
        OrganizationRecord.remove(in: job.folder)
        organization = .off
      } else {
        releaseOrganized(job.folder)
      }
    }
    onOrganizationChange?()
  }

  /// O arquivo da sessão na tela passou a ser o organizado. O estado continua o mesmo, então nem o
  /// vínculo nem o ícone são avisados.
  private func adopt(_ result: ExportResult) {
    active?.exportedFile = result.url.lastPathComponent
    if case .saved(_, _, let needsReview) = state {
      state = .saved(file: result.url, version: result.version, needsReview: needsReview)
    }
    saveManifest()
  }

  /// A organização de uma sessão fora da tela está resolvida. Se a pessoa já tinha fechado a
  /// sessão, vale a retenção; se não, a pasta segue até os 7 dias, como toda revisão em aberto.
  private func releaseOrganized(_ folder: URL) {
    guard let record = OrganizationRecord.read(in: folder) else { return }
    OrganizationRecord.remove(in: folder)
    release(folder, ifClosed: record.isClosed)
  }

  /// A pasta de uma sessão fora da tela, depois do que rodava nela.
  private func release(_ folder: URL, ifClosed isClosed: Bool) {
    guard isClosed else { return }
    if configuration.keepAudio {
      SessionManifest.markKept(in: folder)
    } else {
      try? FileManager.default.removeItem(at: folder)
    }
  }

  /// O que ficou de organização quando o app fechou: a pendente é refeita; a que falhou volta a
  /// avisar, sem gastar o plano sozinha.
  private func resumeOrganizations(_ sessions: [StoredSession]) {
    guard organizations != nil else { return }
    // Da mais antiga para a mais recente, na ordem em que foram gravadas.
    for stored in sessions.reversed() where stored.fate == .finished {
      guard let record = OrganizationRecord.read(in: stored.folder) else { continue }
      guard record.stage != .done, configuration.organizesWithClaude(),
        let manifest = stored.manifest, let document = Self.loadDocument(in: stored.folder)
      else {
        releaseOrganized(stored.folder)
        continue
      }
      let job = OrganizationJob(
        sessionID: stored.id, folder: stored.folder, document: document,
        instructions: manifest.instructions ?? configuration.frozenInstructions())
      if record.stage == .failed {
        organizationProblems.append(
          OrganizationProblem(job: job, failure: record.failure ?? .claudeFailed))
      } else {
        organizations?.submit(job)
      }
    }
  }

  // MARK: Limpeza no Mac (ticket 42)

  /// Ao fechar o app: a limpeza fica pendente e continua na próxima abertura.
  public func cancelCleanups() {
    cleanups?.cancelAll()
  }

  /// Limpa a reunião recém-salva no Mac, se a opção estava ligada ao gravar. Uma limpeza já
  /// resolvida desta sessão não é refeita (a revisão salva o texto limpo junto).
  private func cleanUp(_ document: SessionDocument, of session: ActiveSession) {
    guard let cleanups, session.instructions.localCleanup, !document.utterances.isEmpty else {
      return
    }
    switch cleanup {
    case .cleaned, .unchanged, .failed: return
    case .off, .cleaning: break
    }
    cleanup = .cleaning(percent: 0)
    cleanups.submit(cleanupJob(for: document, of: session))
  }

  private func forgetCleanup(of session: ActiveSession) {
    cleanups?.cancel(session.id)
    CleanupRecord.remove(in: session.folder)
    cleanup = .off
  }

  private func cleanupJob(for document: SessionDocument, of session: ActiveSession) -> CleanupJob {
    CleanupJob(
      sessionID: session.id, folder: session.folder, document: document,
      instructions: session.instructions)
  }

  private func cleanupAdvanced(_ job: CleanupJob, _ percent: Int) {
    guard active?.id == job.sessionID else { return }
    cleanup = .cleaning(percent: percent)
    onCleanupChange?()
  }

  private func cleanupEnded(_ job: CleanupJob, _ end: CleanupEnd) {
    let isOnScreen = active?.id == job.sessionID
    switch end {
    case .cleaned(let document, let export, let kept):
      if isOnScreen {
        let onScreen = active?.document
        active?.document = onScreen?.takingCleanedText(from: document)
        cleanup = export == nil ? .unchanged : .cleaned(kept: kept)
        if let export { adopt(export) }
      } else {
        earlierCleaned += 1
        releaseCleaned(job.folder)
      }
    case .failed(let failure):
      if isOnScreen {
        cleanup = .failed(failure)
      } else {
        earlierNotCleaned += 1
        releaseCleaned(job.folder)
      }
    }
    onCleanupChange?()
  }

  /// A limpeza de uma sessão fora da tela está resolvida. Se a pessoa já tinha fechado a sessão,
  /// vale a retenção.
  private func releaseCleaned(_ folder: URL) {
    guard let record = CleanupRecord.read(in: folder) else { return }
    CleanupRecord.remove(in: folder)
    release(folder, ifClosed: record.isClosed)
  }

  /// O que ficou de limpeza quando o app fechou continua de onde parou, com as instruções da
  /// gravação.
  private func resumeCleanups(_ sessions: [StoredSession]) {
    guard let cleanups else { return }
    // Da mais antiga para a mais recente, na ordem em que foram gravadas.
    for stored in sessions.reversed() where stored.fate == .finished {
      guard let record = CleanupRecord.read(in: stored.folder) else { continue }
      guard record.stage == .pending, let instructions = stored.manifest?.instructions,
        let document = Self.loadDocument(in: stored.folder)
      else {
        releaseCleaned(stored.folder)
        continue
      }
      cleanups.submit(
        CleanupJob(
          sessionID: stored.id, folder: stored.folder, document: document,
          instructions: instructions))
    }
  }

  // MARK: Processamento

  private func process() async {
    guard var session = active else { return }

    if session.document == nil {
      cloudNote = nil
      transition(to: .processing(step: firstStep(of: session), progress: 0))
      // A separação ao vivo termina a última janela enquanto o texto é fechado.
      let settlingVoices = Task { await settleVoices() }
      // A nuvem corre enquanto o motor local fecha o que ouviu ao vivo, que fica de reserva.
      let inCloud = startCloud(of: session)
      await settleLive()
      let fromCloud = await inCloud?.value
      guard let settled = active else { return }
      session = settled
      let transcripts: [TrackRole: [Segment]]
      let turns: [VoiceTurn]?
      if case .success(let heard)? = fromCloud {
        engineNote = nil
        voiceSeparationNote = nil
        transcripts = heard.mapValues(\.segments)
        turns = heard[.remote].map(\.turns).flatMap { $0.isEmpty ? nil : $0 }
      } else {
        if case .failure(let error)? = fromCloud {
          cloudNote = Self.describeCloudFailure(error)
          transition(to: .processing(step: .transcribing, progress: 0))
        }
        do {
          transcripts = try await transcribeTracks(of: session)
        } catch {
          Log.session.error("Transcrição: \(error.localizedDescription, privacy: .private)")
          transition(to: .failed(reason: .transcription(Self.describe(error)), recoverable: true))
          return
        }
        turns = await separateVoices(
          of: session, transcript: transcripts[.remote], settling: settlingVoices)
      }
      await settlingVoices.value
      guard let heard = active, heard.id == session.id else { return }
      session = heard
      transition(to: .processing(step: .writingMarkdown, progress: 0))

      let duration = session.duration ?? 0
      var document = DocumentBuilder.build(
        sessionID: session.id,
        title: SessionTitle.make(
          meetingTitle: nil, startedAt: session.startedAt, timeZone: configuration.timeZone),
        startedAt: session.startedAt, duration: duration,
        sourceLabel: session.sourceApp?.name ?? "Microfone",
        microphone: transcripts[.microphone] ?? [], remote: transcripts[.remote], turns: turns,
        microphoneGaps: session.reports[.microphone]?.gaps ?? [],
        remoteGaps: session.reports[.remote]?.gaps ?? [], userName: session.instructions.userName,
        remoteName: configuration.otherPersonName())
      // O **ouvido como** (ticket 37) vale para o texto de qualquer motor, com a lista congelada no
      // começo. O que o motor devolveu continua no `transcricao-bruta.json`.
      document = TermAliases(instructions: session.instructions).apply(to: document)
      // O fim por falta de espaço entra no texto como nota, no ponto em que a gravação acabou.
      if stopReason == .diskFull {
        document.gaps.append(Gap(start: duration, end: duration, reason: .diskFull))
      }
      document = suggestNames(for: document, in: session)
      session.document = document
      active = session
      Self.persist(
        RawTranscript(microphone: transcripts[.microphone] ?? [], remote: transcripts[.remote]),
        as: "transcricao-bruta.json", in: session.folder)
      if let turns { Self.persist(turns, as: "turnos-de-voz.json", in: session.folder) }
      Self.persist(document, as: "documento.json", in: session.folder)
      // Com o documento no disco, as partes salvas não servem mais. A das vozes guarda as
      // impressões delas, então sai mesmo que não tenha sido aproveitada.
      session.partial = nil
      session.voices = nil
      active = session
      store(nil, in: session.folder)
      storeVoices(nil, in: session.folder)
      await partialWrites?.value
      await finishCloud(of: session)
    } else {
      transition(to: .processing(step: .writingMarkdown, progress: 0))
      // Uma queda logo depois de o documento ser gravado pode ter deixado as vozes salvas.
      storeVoices(nil, in: session.folder)
      await finishCloud(of: session)
    }

    guard let document = session.document else { return }
    exportDocument(document, of: session, to: configuration.destination())
  }

  /// Sugere o nome dos grupos de voz a partir do `sinais.jsonl` (ticket 14). Sem o arquivo, ou sem
  /// sinais, o documento fica como está: a extensão não estava vinculada, ou o Meet não deu nome.
  private func suggestNames(for document: SessionDocument, in session: ActiveSession)
    -> SessionDocument
  {
    let url = session.folder.appending(path: SignalLog.fileName)
    guard let signals = try? SignalLog.read(from: url), !signals.isEmpty else { return document }
    let attributed = NameAttribution.apply(
      to: document, signals: signals,
      pauseStarts: (Self.manifestPauses(session) ?? []).map(\.start),
      ownNames: Set([session.instructions.userName].compactMap { $0 }),
      rules: configuration.attributionRules)
    let suggested = attributed.speakers.compactMap(\.suggestion)
    Log.session.notice(
      "Sugestão de nomes: \(signals.count, privacy: .public) sinais, \(suggested.count, privacy: .public) sugestões, \(suggested.filter(\.isApplied).count, privacy: .public) aplicadas"
    )
    return attributed
  }

  /// Grava o documento já processado em `folder` e conclui: `saved`, `exportPending` se a pasta não
  /// serve (o texto fica guardado, sem reprocessar) ou `failed` para o que não se previu. O
  /// exportador lembra o hash em `exportacoes.json`, na pasta da sessão.
  private func exportDocument(
    _ document: SessionDocument, of session: ActiveSession, to folder: URL,
    persistFailure: Bool = true
  ) {
    var session = session
    do {
      let result = try configuration.exporter.export(
        document, to: folder, sessionFolder: session.folder, timeZone: configuration.timeZone,
        format: session.instructions.format)
      session.exportedFile = result.url.lastPathComponent
      active = session
      refine(document, of: session)
      transition(
        to: .saved(
          file: result.url, version: result.version, needsReview: Review.needsReview(document)))
    } catch let error as ExportError {
      Log.session.error("Exportação: \(String(describing: error), privacy: .private)")
      // Uma nova tentativa ao abrir o app que falha de novo não regrava o manifesto: o prazo de
      // 7 dias conta da última vez que a sessão mudou de verdade.
      transition(to: .exportPending(reason: ExportFailure(error)), persist: persistFailure)
    } catch {
      Log.session.error("Exportação: \(error.localizedDescription, privacy: .private)")
      transition(to: .failed(reason: .export(Self.describe(error)), recoverable: true))
    }
  }

  /// Transcreve todas as faixas com o motor que as instruções congeladas da sessão escolhem. Se o
  /// Parakeet foi o escolhido e o modelo sumiu (ou esta versão não o tem), transcreve de novo pela
  /// Apple, do começo, e `engineNote` diz o que aconteceu: a sessão não falha por isso.
  private func transcribeTracks(of session: ActiveSession) async throws -> [TrackRole: [Segment]] {
    engineNote = nil
    if session.instructions.engine == .parakeet {
      if let parakeet = configuration.parakeet {
        do {
          return try await transcribeTracks(of: session, with: parakeet)
        } catch let error as TranscriptionError {
          guard case .engineModelMissing = error else { throw error }
          Log.session.notice("Parakeet sem modelo: a transcrição segue pela Apple")
          // A barra recomeça: a Apple transcreve tudo de novo.
          transition(to: .processing(step: .transcribing, progress: 0), persist: false)
        }
      }
      // Cabe numa linha do painel de arquivo salvo: o aviso das vozes, se houver, fica logo abaixo.
      engineNote = "Sem o modelo do Parakeet, a Apple fez o texto."
    }
    return try await transcribeTracks(of: session, with: configuration.transcriber)
  }

  private func transcribeTracks(of session: ActiveSession, with transcriber: any Transcriber)
    async throws -> [TrackRole: [Segment]]
  {
    var transcripts: [TrackRole: [Segment]] = [:]
    let files = session.trackFiles
    // A referência do cancelamento de eco: a faixa da reunião, se ela teve som.
    let meeting =
      files.first { $0.role == .remote && session.reports[.remote]?.heardSound != false }?.url
    // Sem fones, o que o microfone ouviu ao vivo tem o eco da reunião.
    let leaked = leakedWhileRecording(session)
    for (index, file) in files.enumerated() {
      let reference = file.role == .microphone ? meeting : nil
      if file.role == .microphone, leaked, meeting != nil {
        do {
          transcripts[file.role] = try await transcribe(
            file.url, reference: reference, trackIndex: index, of: files.count,
            instructions: session.instructions, using: transcriber)
          continue
        } catch {
          if Task.isCancelled { throw CancellationError() }
          // Fica o que foi ouvido ao vivo; a regra pelo texto ainda age na montagem.
          Log.session.error("Microfone sem eco: \(error.localizedDescription, privacy: .private)")
        }
      }
      if let saved = session.partial?.tracks[file.role.rawValue] {
        if saved.isComplete {
          // Já transcrita enquanto gravava: não há o que ler do disco.
          transcripts[file.role] = saved.segments
          advanceTranscription(to: Double(index + 1) / Double(files.count))
          continue
        }
        if let resumed = await resume(
          file, from: saved, reference: reference,
          duration: session.reports[file.role]?.duration ?? 0, trackIndex: index, of: files.count,
          session: session, using: transcriber)
        {
          transcripts[file.role] = resumed
          continue
        }
      }
      transcripts[file.role] = try await transcribe(
        file.url, reference: reference, trackIndex: index, of: files.count,
        instructions: session.instructions, using: transcriber)
    }
    return transcripts
  }

  /// Se o que foi ouvido ao vivo mostra que a gravação foi sem fones e há como cancelar o eco: aí a
  /// faixa do microfone é lida de novo do arquivo, pela cópia sem ele (ticket 41). O ao vivo não
  /// passa pelo cancelamento.
  private func leakedWhileRecording(_ session: ActiveSession) -> Bool {
    guard let partial = session.partial, configuration.preparation().echoCanceller != nil,
      let microphone = partial.tracks[TrackRole.microphone.rawValue]?.segments,
      let remote = partial.tracks[TrackRole.remote.rawValue]?.segments
    else { return false }
    let leaked = EchoTextRule.suggestsLeakage(microphone: microphone, remote: remote)
    if leaked { Log.session.notice("Eco no microfone ao vivo: a faixa é lida de novo, sem ele") }
    return leaked
  }

  /// Aproveita a parte salva de uma faixa e transcreve do arquivo só o que falta, da marca ao fim.
  /// `nil` quando não há o que aproveitar ou o resto não sai: aí a faixa inteira é transcrita.
  private func resume(
    _ file: TrackFile, from saved: PartialTranscript.Track, reference: URL?, duration: TimeInterval,
    trackIndex: Int, of count: Int, session: ActiveSession, using transcriber: any Transcriber
  ) async -> [Segment]? {
    guard saved.covered > 0, duration > 0 else { return nil }
    let start = max(0, saved.covered - configuration.liveLimits.tailLead)
    let tail = session.folder.appending(
      path: file.url.deletingPathExtension().lastPathComponent + "-restante.caf")
    defer { try? FileManager.default.removeItem(at: tail) }
    do {
      try await TrackTail.write(of: file.url, from: start, to: tail)
      let segments = try await transcribe(
        tail, reference: reference, referenceStart: start, trackIndex: trackIndex, of: count,
        from: saved.covered / duration, instructions: session.instructions, using: transcriber)
      Log.session.notice(
        "Faixa \(file.role.rawValue, privacy: .public): parte salva até \(saved.covered, privacy: .public) s, o resto do arquivo"
      )
      return TrackTail.join(
        saved: saved.segments, covered: saved.covered, tail: segments, offset: start)
    } catch {
      Log.session.error("Resto da faixa: \(error.localizedDescription, privacy: .private)")
      return nil
    }
  }

  /// Transcreve uma faixa e leva o progresso real do motor ao estado, em ordem e sem recuar. Com
  /// duas faixas, cada uma ocupa a sua metade da barra. `done` é a fração da faixa que já estava
  /// pronta, quando só o resto vai ao motor. O motor lê a cópia preparada (tickets 40, 39 e 41),
  /// que some depois, e a faixa gravada não muda: as falas voltam aos instantes dela, e uma faixa
  /// sem fala nenhuma não vai ao motor. `reference` é a faixa da reunião, para a do microfone.
  private func transcribe(
    _ track: URL, reference: URL? = nil, referenceStart: TimeInterval = 0, trackIndex: Int,
    of count: Int, from done: Double = 0, instructions: LocalInstructions,
    using transcriber: any Transcriber
  ) async throws -> [Segment] {
    let (updates, continuation) = AsyncStream<Double>.makeStream()
    let consumer = Task { [weak self] in
      for await fraction in updates {
        let ofTrack = done + fraction * (1 - done)
        self?.advanceTranscription(to: (Double(trackIndex) + ofTrack) / Double(count))
      }
    }
    defer { continuation.finish() }
    do {
      let prepared = try await configuration.preparation().prepare(
        track: track, reference: reference, referenceStart: referenceStart,
        in: track.deletingLastPathComponent())
      defer { prepared.discard() }
      var segments: [Segment] = []
      if let audio = prepared.url {
        segments = prepared.restore(
          try await transcriber.transcribe(
            track: audio, language: instructions.locale, vocabulary: instructions.vocabulary,
            progress: { continuation.yield($0) }))
      } else {
        continuation.yield(1)
      }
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
  private func separateVoices(
    of session: ActiveSession, transcript: [Segment]?, settling: Task<Void, Never>
  ) async -> [VoiceTurn]? {
    voiceSeparationNote = nil
    // Uma faixa remota sem nenhuma fala transcrita não tem vozes para separar.
    guard let diarizer = configuration.diarizer, !(transcript ?? []).isEmpty,
      let remote = session.trackFiles.first(where: { $0.role == .remote })
    else { return nil }

    transition(to: .processing(step: .separatingVoices, progress: 0))
    await settling.value
    if let heard = active, heard.id == session.id,
      let turns = await turnsFromWindows(of: heard, track: remote.url)
    {
      return turns
    }
    do {
      return try await diarizer.diarize(track: remote.url)
    } catch {
      Log.session.error("Separação de vozes: \(error.localizedDescription, privacy: .private)")
      voiceSeparationNote = Self.describeSeparationFailure(error)
      return nil
    }
  }

  /// Os turnos a partir das janelas ouvidas durante a gravação: prontas, ou, depois de uma queda,
  /// com o que falta separado do arquivo. `nil` quando não há o que aproveitar, ou o resto não sai:
  /// aí vale a faixa inteira.
  private func turnsFromWindows(of session: ActiveSession, track: URL) async -> [VoiceTurn]? {
    guard let saved = session.voices else { return nil }
    let limits = configuration.diarizationLimits
    var windows = saved.windows
    if !saved.isComplete {
      guard let engine = configuration.windowDiarizer else { return nil }
      do {
        windows = try await LiveDiarizer.complete(
          windows, track: track, windows: limits.windows, engine: engine)
      } catch {
        Log.session.error("Resto das vozes: \(error.localizedDescription, privacy: .private)")
        return nil
      }
      Log.session.notice(
        "Vozes: \(saved.windows.count, privacy: .public) janelas salvas, o resto do arquivo")
    }
    let turns = VoiceLinker.turns(from: windows, rules: limits.linking)
    Log.session.notice(
      "Vozes ligadas em \(windows.count, privacy: .public) janelas: \(Set(turns.map(\.group)).count, privacy: .public) grupos"
    )
    return turns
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

  // MARK: Transcrição na nuvem (ticket 34)

  private func firstStep(of session: ActiveSession) -> ProcessingStep {
    session.cloud != nil && configuration.cloud != nil ? .transcribingInCloud : .transcribing
  }

  /// A transcrição desta sessão na nuvem, ou `nil` quando ela é só local.
  private func startCloud(of session: ActiveSession)
    -> Task<Result<[TrackRole: CloudTranscript], CloudError>, Never>?
  {
    guard let settings = session.cloud, let cloud = configuration.cloud, let cloudDeletions
    else { return nil }
    let run = CloudRun(
      session: session.id, folder: session.folder, settings: settings,
      language: session.instructions.language, terms: session.instructions.vocabulary,
      tracks: session.trackFiles.map { file in
        CloudRun.Track(
          role: file.role, url: file.url, duration: session.reports[file.role]?.duration ?? 0,
          hasSound: session.reports[file.role]?.heardSound ?? true)
      }, configuration: cloud, deletions: cloudDeletions, preparation: configuration.preparation())
    let (updates, continuation) = AsyncStream<Double>.makeStream()
    return Task { [weak self] in
      let consumer = Task { for await fraction in updates { self?.advanceCloud(to: fraction) } }
      let outcome = await run.run { continuation.yield($0) }
      continuation.finish()
      await consumer.value
      return outcome
    }
  }

  private func advanceCloud(to fraction: Double) {
    guard case .processing(.transcribingInCloud, let current) = state, fraction > current else {
      return
    }
    transition(
      to: .processing(step: .transcribingInCloud, progress: min(fraction, 1)), persist: false)
  }

  /// O documento saiu: o registro da pasta some, e tudo o que a sessão pediu ao serviço é apagado.
  private func finishCloud(of session: ActiveSession) async {
    guard let cloudDeletions else { return }
    let record = CloudRecord.read(in: session.folder)
    guard session.cloud != nil || record != nil else { return }
    let recorded =
      record.map { record in
        record.tracks.values.compactMap(\.request).map { ($0, record.settings) }
      } ?? []
    // A exclusão fica anotada antes de o registro sair.
    await cloudDeletions.finish(session: session.id, recorded: recorded)
    CloudRecord.remove(in: session.folder)
    // Uma queda durante o envio pode ter deixado o áudio compactado.
    for file in session.trackFiles {
      try? FileManager.default.removeItem(
        at: session.folder.appending(path: CloudAudio.fileName(for: file.role)))
    }
    sweepCloud()
  }

  /// Apaga no serviço, ao fundo, o que está pronto para apagar.
  private func sweepCloud() {
    guard let cloudDeletions, let cloud = configuration.cloud else { return }
    let make = cloud.makeTranscriber
    Task { await cloudDeletions.sweep(using: make) }
  }

  private static func describeCloudFailure(_ error: CloudError) -> String {
    "A nuvem não respondeu; a transcrição saiu do motor local. \(error.message)"
  }

  // MARK: Transcrição durante a gravação (ticket 28)

  /// O transcritor ao vivo de uma faixa, ou `nil` quando esta gravação só é transcrita ao parar: o
  /// motor congelado é outro, ou `processing.liveTranscription` está desligado.
  private func makeLiveTranscriber(for instructions: LocalInstructions) async -> LiveTranscriber? {
    guard instructions.engine == .apple, let engine = configuration.liveTranscriber,
      configuration.transcribesLive()
    else { return nil }
    return await LiveTranscriber(
      engine: engine, language: instructions.locale, vocabulary: instructions.vocabulary,
      limits: configuration.liveLimits)
  }

  /// O que o gravador de uma faixa entrega a quem a ouve ao vivo: o transcritor e, na faixa remota,
  /// o separador de vozes.
  private static func tap(of live: LiveTranscriber?, _ voices: LiveDiarizer? = nil)
    -> (@Sendable (TrackAudio) -> Void)?
  {
    guard live != nil || voices != nil else { return nil }
    return { (audio: TrackAudio) in
      live?.receive(audio)
      voices?.receive(audio)
    }
  }

  private static func abandon(_ live: [TrackRole: LiveTranscriber], _ voices: LiveDiarizer?) async {
    for transcriber in live.values { await transcriber.cancel() }
    await voices?.cancel()
  }

  /// Leva ao disco o que o ao vivo já finalizou, quando há novidade e passou o intervalo, no áudio
  /// coberto de alguma faixa ou no tempo gravado, ou quando a gravação está pausada. Cada faixa
  /// conta a sua parte: a que alcança a gravação depois da outra também é salva.
  private func saveCheckpoint() async {
    guard let session = active, !session.live.isEmpty else { return }
    var points: [TrackRole: LiveTranscriber.Checkpoint] = [:]
    for (role, live) in session.live { points[role] = await live.checkpoint() }
    // O estado pode ter mudado enquanto esperava.
    guard var current = active, current.id == session.id, !current.live.isEmpty else { return }
    let isPaused: Bool
    switch state {
    case .recording: isPaused = false
    case .paused: isPaused = true
    default: return
    }
    let mark = SavedMark(
      revision: points.values.reduce(0) { $0 + $1.revision },
      recorded: current.timeline.recordingTime(atHost: configuration.clock.hostTime()))
    let every = configuration.liveLimits.checkpointEvery
    let advanced = points.contains { role, point in
      point.covered - (current.partial?.tracks[role.rawValue]?.covered ?? 0) >= every
    }
    guard mark.revision > current.saved.revision,
      isPaused || advanced || mark.recorded - current.saved.recorded >= every
    else { return }
    for (role, point) in points {
      current.partial?.tracks[role.rawValue] = PartialTranscript.Track(
        covered: point.covered, isComplete: false, segments: point.segments)
    }
    current.saved = mark
    active = current
    store(current.partial, in: current.folder)
  }

  /// A gravação acabou: espera cada transcritor ao vivo finalizar. A faixa que ele cobriu inteira
  /// entra no documento sem ler o disco; a que atrasou, falhou ou não terminou no prazo é
  /// transcrita do arquivo.
  private func settleLive() async {
    guard let session = active, !session.live.isEmpty else { return }
    // As faixas terminam juntas, cada uma no seu prazo.
    let finishing = session.live.map { role, live in (role, Task { await live.finish() }) }
    var outcomes: [TrackRole: LiveTranscriber.Outcome] = [:]
    for (role, task) in finishing { outcomes[role] = await task.value }
    guard var current = active, current.id == session.id else { return }
    current.live = [:]
    for (role, outcome) in outcomes {
      if case .complete(let segments) = outcome {
        Log.session.notice(
          "Faixa \(role.rawValue, privacy: .public): transcrita ao vivo, \(segments.count, privacy: .public) trechos"
        )
        current.partial?.tracks[role.rawValue] = PartialTranscript.Track(
          covered: current.reports[role]?.duration ?? 0, isComplete: true, segments: segments)
      } else {
        Log.session.notice(
          "Faixa \(role.rawValue, privacy: .public): ao vivo não serviu (\(String(describing: outcome), privacy: .public)), sai do arquivo"
        )
        current.partial?.tracks[role.rawValue] = nil
      }
    }
    active = current
    store(current.partial, in: current.folder)
  }

  /// Grava (ou, com `nil`, apaga) a parte salva depois das gravações anteriores, em ordem.
  private func store(_ partial: PartialTranscript?, in folder: URL) {
    let previous = partialWrites
    partialWrites = Task {
      await previous?.value
      await PartialTranscript.store(partial, in: folder)
    }
  }

  // MARK: Vozes durante a gravação (ticket 33)

  /// O separador de vozes ao vivo, ou `nil` quando esta gravação só separa ao parar: não há
  /// separador em janelas ou `processing.liveTranscription` está desligado.
  private func makeLiveDiarizer() async -> LiveDiarizer? {
    guard configuration.diarizer != nil, let engine = configuration.windowDiarizer,
      configuration.transcribesLive()
    else { return nil }
    return await LiveDiarizer(engine: engine, limits: configuration.diarizationLimits)
  }

  /// Leva ao disco cada janela nova que o separador ao vivo terminou.
  private func saveVoices() async {
    guard let session = active, let live = session.liveVoices,
      let windows = await live.progress()
    else { return }
    // O estado pode ter mudado enquanto esperava.
    guard var current = active, current.id == session.id, current.liveVoices != nil,
      windows.count > (current.voices?.windows.count ?? 0)
    else { return }
    current.voices = PartialVoices(
      shape: configuration.diarizationLimits.windows, isComplete: false, windows: windows)
    active = current
    storeVoices(current.voices, in: current.folder)
  }

  /// A gravação acabou: espera o separador ao vivo terminar a última janela. O que ele ouviu inteiro
  /// fica pronto para o documento; se atrasou, falhou ou não terminou no prazo, o arquivo é separado.
  private func settleVoices() async {
    guard let session = active, let live = session.liveVoices else { return }
    let outcome = await live.finish()
    guard var current = active, current.id == session.id, current.liveVoices === live else {
      return
    }
    current.liveVoices = nil
    if case .complete(let windows) = outcome {
      Log.session.notice("Vozes: \(windows.count, privacy: .public) janelas ouvidas ao vivo")
      current.voices =
        windows.isEmpty
        ? nil
        : PartialVoices(
          shape: configuration.diarizationLimits.windows, isComplete: true, windows: windows)
    } else {
      Log.session.notice(
        "Vozes: ao vivo não serviu (\(String(describing: outcome), privacy: .public)), sai do arquivo"
      )
      current.voices = nil
    }
    active = current
    storeVoices(current.voices, in: current.folder)
  }

  /// Como `store(_:in:)`, na mesma fila de gravações.
  private func storeVoices(_ voices: PartialVoices?, in folder: URL) {
    let previous = partialWrites
    partialWrites = Task {
      await previous?.value
      await PartialVoices.store(voices, in: folder)
    }
  }

  // MARK: Vigílias da gravação

  private func startMonitors() {
    stopMonitors()
    let clock = configuration.clock
    let stall = configuration.stallCheck
    let disk = configuration.diskCheck
    let refresh = configuration.manifestRefresh
    // O fluxo nasce já, e não dentro da tarefa: um repouso logo depois de iniciar não se perde.
    let sleeps = configuration.powerEvents.willSleep()

    monitorTasks = [
      // Quedas: 3 s sem buffers.
      Task { [weak self] in
        while !Task.isCancelled {
          try? await Task.sleep(for: stall.pollInterval)
          guard !Task.isCancelled, let self else { return }
          self.checkStalls(now: clock.hostTime(), timeout: stall.timeout)
        }
      },
      // Disco: abaixo do limite, a gravação encerra preservando o trecho.
      Task { [weak self] in
        while !Task.isCancelled {
          try? await Task.sleep(for: disk.interval)
          guard !Task.isCancelled, let self else { return }
          if self.diskIsLow() {
            self.stopBecauseOfDisk()
            return
          }
        }
      },
      // Repouso do Mac: pausa, e continuar fica com a pessoa.
      Task { [weak self] in
        for await _ in sleeps {
          guard let self else { return }
          await self.pause(reason: .systemSleep)
        }
      },
      // Manifesto: a cada intervalo leva o tempo gravado e as lacunas até agora ao disco. É o que
      // a recuperação encontra se o app cair no meio da gravação.
      Task { [weak self] in
        while !Task.isCancelled {
          try? await Task.sleep(for: refresh)
          guard !Task.isCancelled, let self else { return }
          self.refreshManifest()
        }
      },
    ]
    // Transcrição e vozes ao vivo: o que já é final vai ao disco aos poucos.
    if active?.live.isEmpty == false || active?.liveVoices != nil {
      let poll = configuration.liveLimits.checkpointPoll
      monitorTasks.append(
        Task { [weak self] in
          while !Task.isCancelled {
            try? await Task.sleep(for: poll)
            guard !Task.isCancelled, let self else { return }
            await self.saveCheckpoint()
            await self.saveVoices()
          }
        })
    }
  }

  private func stopMonitors() {
    for task in monitorTasks { task.cancel() }
    monitorTasks = []
  }

  /// Uma fonte que entregou o último buffer há `timeout` ou mais caiu. Conta a partir da última
  /// retomada, para a pausa não parecer queda. Pausada, não confere.
  private func checkStalls(now: TimeInterval, timeout: TimeInterval) {
    guard case .recording = state, let session = active else { return }
    let floor = max(session.timeline.startHost, session.timeline.pauses.last?.end ?? 0)
    for track in session.tracks {
      let lastBuffer = max(track.recorder.lastDeliveryEnd ?? floor, floor)
      let stalled = now - lastBuffer >= timeout
      switch track.role {
      case .microphone:
        guard warningFlags.microphoneStalled != stalled else { continue }
        warningFlags.microphoneStalled = stalled
        if stalled { levels.microphone = 0 }
      case .remote:
        guard warningFlags.meetingAudioStalled != stalled else { continue }
        warningFlags.meetingAudioStalled = stalled
        if stalled { levels.remote = 0 }
      }
    }
    refreshWarning()
  }

  /// Regrava o manifesto durante a gravação. Só vale gravando ou pausada.
  private func refreshManifest() {
    switch state {
    case .recording, .paused: saveManifest()
    default: break
    }
  }

  private func diskIsLow() -> Bool {
    guard case .recording = state else { return false }
    let disk = configuration.diskCheck
    guard let free = disk.freeBytes() else { return false }
    return free < disk.stopBelow
  }

  /// O encerramento roda numa tarefa solta: `stop` cancela as vigílias, e a que o chamou não pode
  /// levar o cancelamento para dentro da transcrição.
  private func stopBecauseOfDisk() {
    Task { [weak self] in await self?.stop(reason: .diskFull) }
  }

  private func apply(_ sample: LevelSample) {
    // Depois da pausa ainda podem chegar níveis em trânsito: valem só gravando.
    guard case .recording = state else { return }
    switch sample.role {
    case .microphone: if !warningFlags.microphoneStalled { levels.microphone = sample.value }
    case .remote: if !warningFlags.meetingAudioStalled { levels.remote = sample.value }
    }
  }

  /// O que a fonte avisou. Só a troca de microfone vira aviso; o resto fica no log.
  private func handle(_ event: SourceEvent, from role: TrackRole) {
    switch state {
    case .recording, .paused: break
    default: return
    }
    guard role == .microphone, event.kind == SourceEvent.microphoneSwitched else { return }
    warningFlags.microphoneSwitchedTo = event.detail
    refreshWarning()
  }

  /// O aviso mais importante entre os que estão de pé: a fonte que caiu, depois a reunião muda, e
  /// por último a troca de microfone, que só informa.
  private func refreshWarning() {
    let appName = active?.sourceApp?.name ?? "Reunião"
    if warningFlags.microphoneStalled {
      warning = .microphoneStalled
    } else if warningFlags.meetingAudioStalled {
      warning = .meetingAudioStalled(appName: appName)
    } else if warningFlags.meetingAudioSilent {
      warning = .meetingAudioSilent(appName: appName)
    } else if let device = warningFlags.microphoneSwitchedTo {
      warning = .microphoneSwitched(deviceName: device)
    } else {
      warning = nil
    }
  }

  private func resetWarnings() {
    warningFlags = WarningFlags()
    warning = nil
  }

  /// Zera o que a gravação anterior deixou para a interface.
  private func resetRecordingFeedback() {
    resetWarnings()
    levels = TrackLevels()
    pauseReason = nil
    stopReason = nil
  }

  // MARK: Transições

  private func transition(to newState: SessionState, persist writeManifest: Bool = true) {
    state = newState
    switch newState {
    // A limpeza espera enquanto outra reunião grava ou é processada.
    case .recording, .paused, .processing: cleanups?.isPaused = true
    default: cleanups?.isPaused = false
    }
    if writeManifest { saveManifest() }
    link?.sessionDidChange(to: newState, sessionID: active?.id, sourceApp: active?.sourceApp)
    onStateChange?(newState)
  }

  /// Acrescenta um sinal aceito pelo Vínculo ao `sinais.jsonl` da pasta da sessão.
  private func recordSignal(_ signal: AcceptedSignal, linkID: String) {
    guard let active else { return }
    do {
      try SignalLog(url: active.folder.appending(path: SignalLog.fileName))
        .append(signal, linkID: linkID)
    } catch {
      Log.session.error("Sinais: \(String(describing: error), privacy: .public)")
    }
  }

  /// `stateName` troca o nome do estado que o manifesto grava (`kept`, depois de fechar uma sessão
  /// salva com **Manter áudio**).
  private func saveManifest(stateName: String? = nil) {
    guard let session = active else { return }
    var manifest = SessionManifest(
      id: session.id, state: stateName ?? state.kind, startedAt: session.startedAt,
      endedAt: session.endedAt, duration: session.duration ?? liveDuration(of: session),
      tracks: Dictionary(
        uniqueKeysWithValues: session.trackFiles.map {
          ($0.role.rawValue, $0.url.lastPathComponent)
        }
      ),
      microphoneUID: session.microphoneUID, sourceApp: session.sourceApp,
      captureMethod: session.sourceApp == nil
        ? nil : session.recoveredCaptureMethod ?? configuration.captureMethod,
      instructions: session.instructions, cloud: session.cloud,
      gaps: Self.manifestGaps(session),
      pauses: Self.manifestPauses(session), endReason: stopReason?.rawValue,
      exportedFile: session.exportedFile, version: session.document?.version,
      retranscription: session.retranscription, updatedAt: configuration.clock.now())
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

  static func persist<Value: Encodable>(_ value: Value, as name: String, in folder: URL) {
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

  /// Enquanto grava, o tempo gravado até agora, para o manifesto dizer algo se o app cair.
  private func liveDuration(of session: ActiveSession) -> TimeInterval? {
    switch state {
    case .recording, .paused:
      session.timeline.recordingTime(atHost: configuration.clock.hostTime())
    default: nil
    }
  }

  private static func manifestPauses(_ session: ActiveSession) -> [SessionManifest.Pause]? {
    guard !session.timeline.pauses.isEmpty else { return session.recoveredPauses }
    return zip(session.timeline.pauses, session.pauseReasons).map { pause, reason in
      SessionManifest.Pause(
        start: session.timeline.recordingTime(atHost: pause.start),
        duration: pause.end.map { $0 - pause.start }, reason: reason.rawValue)
    }
  }

  /// As lacunas da sessão: as do relatório de cada faixa depois de encerrada, ou, durante a
  /// gravação, as que o gravador já registrou.
  private static func manifestGaps(_ session: ActiveSession) -> [SessionManifest.Gap]? {
    if !session.reports.isEmpty { return manifestGaps(session.reports) }
    let live = session.tracks.sorted { $0.role.rawValue < $1.role.rawValue }.flatMap { track in
      track.recorder.gapsSoFar.map {
        SessionManifest.Gap(
          track: track.role.rawValue, kind: $0.kind, start: $0.start, duration: $0.duration)
      }
    }
    return live.isEmpty ? nil : live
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
