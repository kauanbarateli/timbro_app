import Foundation
import Synchronization

@testable import TimbroKit

let sessionTimeZone = TimeZone(identifier: "America/Sao_Paulo")!
let fixedID = UUID(uuidString: "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F")!

/// Relógio que só avança quando o teste manda. Quem quiser entregar áudio conforme o tempo passa
/// (as fontes falsas) se registra com `onAdvance`.
final class ManualClock: SessionClock {
  private struct Now {
    var wall: Date
    var host: TimeInterval
  }
  private let current: Mutex<Now>
  private let observers = Mutex<[@Sendable (_ from: TimeInterval, _ to: TimeInterval) -> Void]>([])

  /// 2026-12-01 14:03:22 em São Paulo.
  init(wall: Date = Date(timeIntervalSince1970: 1_796_144_602), host: TimeInterval = 5_000) {
    current = Mutex(Now(wall: wall, host: host))
  }

  func advance(_ seconds: TimeInterval) {
    let (from, to) = current.withLock { now -> (TimeInterval, TimeInterval) in
      let from = now.host
      now.wall.addTimeInterval(seconds)
      now.host += seconds
      return (from, now.host)
    }
    for observer in observers.withLock({ $0 }) { observer(from, to) }
  }

  func onAdvance(_ observer: @escaping @Sendable (_ from: TimeInterval, _ to: TimeInterval) -> Void)
  {
    observers.withLock { $0.append(observer) }
  }

  func now() -> Date { current.withLock { $0.wall } }
  func hostTime() -> TimeInterval { current.withLock { $0.host } }
}

/// Permissões que o teste controla, uma a uma.
final class FakePermissions: PermissionProvider {
  private struct State {
    var statuses: [Permission: PermissionStatus]
    var defaultStatus: PermissionStatus
    var answers: [Permission: Bool] = [:]
    var defaultAnswer: Bool
    var requested: [Permission] = []
  }
  private let state: Mutex<State>

  /// `status` vale para todas as permissões, até o teste mudar uma delas.
  init(status: PermissionStatus, answerToRequest: Bool = true) {
    state = Mutex(
      State(statuses: [:], defaultStatus: status, defaultAnswer: answerToRequest))
  }

  var requestCount: Int { state.withLock { $0.requested.count } }
  var requested: [Permission] { state.withLock { $0.requested } }

  func set(_ status: PermissionStatus) {
    state.withLock {
      $0.defaultStatus = status
      $0.statuses = [:]
    }
  }

  func set(_ status: PermissionStatus, for permission: Permission, answerToRequest: Bool? = nil) {
    state.withLock {
      $0.statuses[permission] = status
      if let answerToRequest { $0.answers[permission] = answerToRequest }
    }
  }

  func status(for permission: Permission) -> PermissionStatus {
    state.withLock { $0.statuses[permission] ?? $0.defaultStatus }
  }

  func request(_ permission: Permission) async -> Bool {
    state.withLock {
      $0.requested.append(permission)
      let answer = $0.answers[permission] ?? $0.defaultAnswer
      $0.statuses[permission] = answer ? .granted : .denied
      return answer
    }
  }
}

struct ScriptedSourceError: Error, LocalizedError {
  let message: String
  var errorDescription: String? { message }
}

/// Fonte de áudio falsa. Entrega, conforme o relógio manual avança, os trechos combinados com o
/// horário de host de cada um, como uma fonte de verdade faria. O que fica fora dos trechos é o
/// que a fonte **não** entregou, ou seja, uma lacuna.
final class ScriptedSource: AudioSource {
  /// Um trecho que a fonte entrega, em segundos desde o início da gravação.
  enum Piece {
    case silence(from: Double, to: Double)
    case tone(from: Double, to: Double, frequency: Double = 440, amplitude: Float = 0.5)

    var range: ClosedRange<Double> {
      switch self {
      case .silence(let from, let to), .tone(let from, let to, _, _): from...to
      }
    }
  }

  private struct Counters {
    var starts = 0
    var stops = 0
    var pauses = 0
    var resumes = 0
    var running = false
    var paused = false
    var sink: (any AudioSink)?
  }
  private let counters = Mutex(Counters())
  let pieces: [Piece]
  let startError: String?
  /// Uma fonte de verdade para de entregar quando pausada. Com `false`, esta segue entregando, e o
  /// gravador é quem descarta.
  let honorsPause: Bool

  /// Sem trechos, a fonte entrega silêncio contínuo, como um microfone sem ninguém falando.
  init(
    pieces: [Piece] = [.silence(from: 0, to: .infinity)], startError: String? = nil,
    honorsPause: Bool = true
  ) {
    self.pieces = pieces
    self.startError = startError
    self.honorsPause = honorsPause
  }

  var starts: Int { counters.withLock { $0.starts } }
  var stops: Int { counters.withLock { $0.stops } }
  var pauses: Int { counters.withLock { $0.pauses } }
  var resumes: Int { counters.withLock { $0.resumes } }

  /// A fonte avisa algo ao destino, como o microfone que trocou de dispositivo.
  func emit(_ event: SourceEvent) {
    counters.withLock { $0.sink }?.report(event)
  }

  func start(sink: any AudioSink, clock: any SessionClock) async throws {
    if let startError { throw ScriptedSourceError(message: startError) }
    counters.withLock {
      $0.starts += 1
      $0.running = true
      $0.sink = sink
    }
    let origin = clock.hostTime()
    (clock as? ManualClock)?.onAdvance { [self] from, to in
      guard counters.withLock({ $0.running && !$0.paused }) else { return }
      deliver(from: from - origin, to: to - origin, origin: origin, to: sink)
    }
  }

  func stop() async {
    counters.withLock {
      $0.stops += 1
      $0.running = false
    }
  }

  func pause() async {
    counters.withLock {
      $0.pauses += 1
      if honorsPause { $0.paused = true }
    }
  }

  func resume() async {
    counters.withLock {
      $0.resumes += 1
      $0.paused = false
    }
  }

  private func deliver(
    from: TimeInterval, to: TimeInterval, origin: TimeInterval, to sink: any AudioSink
  ) {
    let rate = 16_000.0
    for piece in pieces {
      let low = max(piece.range.lowerBound, from)
      let high = min(piece.range.upperBound, to)
      guard high > low else { continue }
      let frames = Int(((high - low) * rate).rounded())
      guard frames > 0 else { continue }
      var samples = [Float](repeating: 0, count: frames)
      if case .tone(_, _, let frequency, let amplitude) = piece {
        for index in 0..<frames {
          let time = low + Double(index) / rate
          samples[index] = amplitude * Float(sin(2 * .pi * frequency * time))
        }
      }
      sink.deliver(AudioChunk(hostTime: origin + low, sampleRate: rate, samples: samples))
    }
  }
}

/// Transcritor falso: devolve o que o teste combinou, na ordem, e repete o último resultado. Com
/// `perTrack`, cada faixa tem o seu resultado, pelo nome do arquivo.
final class ScriptedTranscriber: Transcriber {
  enum Outcome {
    case segments([Segment])
    case failure(TranscriptionError)
  }
  private struct State {
    var outcomes: [Outcome]
    var perTrack: [String: Outcome]
    var tracks: [URL] = []
    var languages: [String] = []
  }
  private let state: Mutex<State>
  let progressSteps: [Double]

  init(
    _ outcomes: [Outcome], perTrack: [String: Outcome] = [:],
    progressSteps: [Double] = [0.25, 0.5, 1]
  ) {
    state = Mutex(State(outcomes: outcomes, perTrack: perTrack))
    self.progressSteps = progressSteps
  }

  convenience init(segments: [Segment]) { self.init([.segments(segments)]) }

  /// Um resultado por faixa: `microfone.caf` e `remota.caf`.
  convenience init(microphone: [Segment], remote: [Segment]) {
    self.init(
      [.segments([])],
      perTrack: ["microfone.caf": .segments(microphone), "remota.caf": .segments(remote)])
  }

  var receivedTracks: [URL] { state.withLock { $0.tracks } }
  var receivedLanguages: [String] { state.withLock { $0.languages } }

  func transcribe(
    track: URL, language: Locale, vocabulary: [String],
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> [Segment] {
    let outcome = state.withLock { state -> Outcome in
      state.tracks.append(track)
      state.languages.append(language.identifier(.bcp47))
      if let outcome = state.perTrack[track.lastPathComponent] { return outcome }
      return state.outcomes.count > 1 ? state.outcomes.removeFirst() : state.outcomes[0]
    }
    for step in progressSteps { progress(step) }
    switch outcome {
    case .segments(let segments): return segments
    case .failure(let error): throw error
    }
  }
}

/// O aviso de repouso do Mac, que o teste dispara.
final class FakePowerEvents: PowerEvents {
  private let continuations = Mutex<[AsyncStream<Void>.Continuation]>([])

  func willSleep() -> AsyncStream<Void> {
    let (stream, continuation) = AsyncStream<Void>.makeStream()
    continuations.withLock { $0.append(continuation) }
    return stream
  }

  /// O Mac vai dormir.
  func sleep() {
    for continuation in continuations.withLock({ $0 }) { continuation.yield() }
  }
}

/// O espaço livre que o teste controla.
final class FakeDisk: Sendable {
  private let free = Mutex<Int64?>(50_000_000_000)

  func set(megabytes: Int64?) { free.withLock { $0 = megabytes.map { $0 * 1_000_000 } } }

  /// Confere a cada 5 ms, para os testes não esperarem o minuto de verdade.
  var check: DiskCheck {
    DiskCheck(interval: .milliseconds(5), freeBytes: { self.free.withLock { $0 } })
  }
}

/// Diarizador falso: devolve os turnos combinados, ou a falha combinada, e registra a faixa que
/// recebeu. Não toca em rede nem em modelo.
final class ScriptedDiarizer: Diarizer {
  enum Outcome {
    case turns([VoiceTurn])
    case failure(DiarizationError)
  }
  let outcome: Outcome
  private let tracks = Mutex<[URL]>([])

  init(_ turns: [VoiceTurn]) { outcome = .turns(turns) }
  init(failing error: DiarizationError) { outcome = .failure(error) }

  var receivedTracks: [URL] { tracks.withLock { $0 } }

  func diarize(track: URL) async throws -> [VoiceTurn] {
    tracks.withLock { $0.append(track) }
    switch outcome {
    case .turns(let turns): return turns
    case .failure(let error): throw error
    }
  }
}

// MARK: Bancada

let briefing: [Segment] = [
  Segment(start: 2.9, end: 5.4, text: "Bom dia, vamos começar a reunião."),
  Segment(
    start: 9, end: 15,
    text: "Preciso falar sobre o orçamento de dezembro, os prazos e a ação de revisão."),
  Segment(start: 41.7, end: 44, text: "Pronto, é isso. Obrigado!"),
]

let firefox = SourceApp(bundleID: "org.mozilla.firefox", name: "Firefox")
let whatsApp = SourceApp(bundleID: "net.whatsapp.WhatsApp", name: "WhatsApp")

/// Tudo o que um teste da sessão precisa: pastas temporárias, relógio, fontes e transcritor
/// falsos.
@MainActor
final class Bench {
  let root: URL
  let clock = ManualClock()
  let permissions: FakePermissions
  var source = ScriptedSource()
  var remote = ScriptedSource()
  var transcriber: ScriptedTranscriber
  /// Troca o transcritor de arquivo roteirizado por outro motor falso.
  var fileTranscriber: (any Transcriber)?
  /// O transcritor ao vivo (ticket 28). Sem ele, a sessão transcreve só ao parar.
  var live: (any StreamingTranscriber)?
  var transcribesLive = true
  var liveLimits = LiveTranscriptionLimits()
  var engine = TranscriptionEngine.apple
  var parakeet: (any Transcriber)?
  var diarizer: ScriptedDiarizer?
  /// O separador de vozes ao vivo (ticket 33). Sem ele, a sessão separa só ao parar.
  var windowDiarizer: (any WindowDiarizer)?
  var diarizationLimits = LiveDiarizationLimits()
  var otherPersonName: String?
  var attributionRules = AttributionRules()
  var userName: String?
  /// Os **Nomes e termos preferidos** das instruções congeladas.
  var terms: [String] = []
  /// As Configurações que o teste muda no meio; sem elas, as instruções saem dos campos acima.
  var instructions: (@Sendable () -> LocalInstructions)?
  var keepAudio = false
  /// O Claude da organização (ticket 24). Sem ele, a sessão não organiza.
  var claude: (any ClaudeRunning)?
  /// Troca o organizador inteiro, como o app faz ao seguir a escolha das Configurações (ticket 21).
  var organizer: MeetingOrganizer?
  var organizesWithClaude = true
  /// Chamado quando a sessão pergunta se o Claude organiza: um ponto no meio da escrita do texto
  /// salvo, para os testes de queda copiarem a pasta como ela está.
  var onOrganizesAsked: (@Sendable () -> Void)?
  /// O modelo da limpeza no Mac (ticket 42). Sem ele, a sessão não limpa.
  var cleanupModel: (any CleanupModel)?
  /// **Limpar a transcrição no Mac**, congelado no começo de cada gravação.
  var cleansLocally = false
  /// A transcrição na nuvem (ticket 34). Sem ela, a sessão é só local.
  var cloud: CloudConfiguration?
  /// O preparo da cópia que vai ao motor (ticket 40). Desligado por padrão.
  var preparation = AudioPreparation()
  var levelCheck = LevelCheck()
  /// A vigília de quedas confere de hora em hora, ou seja, nunca: os testes de queda a ligam.
  var stallCheck = StallCheck(pollInterval: .seconds(3_600))
  /// O manifesto é regravado durante a gravação de hora em hora, ou seja, nunca: os testes de
  /// recuperação o encurtam.
  var manifestRefresh = Duration.seconds(3_600)
  /// Troca a pasta de destino (um volume removido, um arquivo no lugar da pasta).
  var destinationOverride: URL?
  let power = FakePowerEvents()
  let disk = FakeDisk()
  var captureMethod = CaptureMethod.tapApp
  var idGenerator: @Sendable () -> UUID = { fixedID }

  var sessionsFolder: URL { root.appending(path: "Sessoes", directoryHint: .isDirectory) }
  var destination: URL {
    destinationOverride ?? root.appending(path: "Documentos/Reuniões", directoryHint: .isDirectory)
  }
  var sessionFolder: URL { sessionsFolder.appending(path: fixedID.uuidString.lowercased()) }

  init(
    permission: PermissionStatus = .granted, answerToRequest: Bool = true,
    transcriber: ScriptedTranscriber = ScriptedTranscriber(segments: briefing)
  ) throws {
    root = FileManager.default.temporaryDirectory.appending(
      path: "timbro-sessao-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: root.appending(path: "Documentos"), withIntermediateDirectories: true)
    permissions = FakePermissions(status: permission, answerToRequest: answerToRequest)
    self.transcriber = transcriber
  }

  func cleanUp() { try? FileManager.default.removeItem(at: root) }

  /// O app aberto de novo depois de cair: uma bancada nova, com as pastas das sessões copiadas
  /// como estão no disco agora. A sessão antiga segue de pé, mas ninguém mais olha para ela.
  static func reopening(_ old: Bench, transcriber: ScriptedTranscriber? = nil) throws -> Bench {
    let fresh = try Bench(transcriber: transcriber ?? old.transcriber)
    if FileManager.default.fileExists(atPath: old.sessionsFolder.path) {
      try FileManager.default.copyItem(at: old.sessionsFolder, to: fresh.sessionsFolder)
    }
    return fresh
  }

  /// Espera a faixa do microfone ter `seconds` de áudio no disco: o gravador escreve numa fila de
  /// fundo, e a "queda" copia a pasta como ela está.
  func waitForMicrophone(seconds: Double) async {
    let url = sessionFolder.appending(path: "microfone.caf")
    await waitUntil { TrackFileProbe.duration(of: url) >= seconds - 0.001 }
  }

  func sessionManifestBytes(of id: UUID = fixedID) throws -> Data {
    try Data(
      contentsOf: sessionsFolder.appending(path: id.uuidString.lowercased())
        .appending(path: "manifesto.json"))
  }

  func makeSession() -> Session {
    let source = source
    let remote = remote
    var instructions = self.instructions
    if instructions == nil, engine != .apple || !terms.isEmpty || cleansLocally {
      var frozen = LocalInstructions(language: "pt-BR", ownName: userName ?? "", terms: terms)
      frozen.engine = engine
      frozen.localCleanup = cleansLocally
      instructions = { [frozen] in frozen }
    }
    return Session(
      configuration: SessionConfiguration(
        clock: clock, permissions: permissions,
        makeMicrophone: { _ in source },
        makeMeetingAudio: { _, _ in remote },
        captureMethod: captureMethod,
        levelCheck: levelCheck, stallCheck: stallCheck, diskCheck: disk.check,
        powerEvents: power, manifestRefresh: manifestRefresh,
        transcriber: fileTranscriber ?? transcriber,
        parakeet: parakeet,
        liveTranscriber: live,
        transcribesLive: { [transcribesLive] in transcribesLive },
        liveLimits: liveLimits,
        diarizer: diarizer,
        windowDiarizer: windowDiarizer,
        diarizationLimits: diarizationLimits,
        otherPersonName: { [otherPersonName] in otherPersonName },
        attributionRules: attributionRules,
        storageRoot: sessionsFolder,
        destination: { [destination] in destination },
        timeZone: sessionTimeZone, userName: userName, instructions: instructions,
        keepAudio: keepAudio,
        makeID: idGenerator,
        organizer: organizer ?? claude.map { MeetingOrganizer(claude: $0) },
        organizesWithClaude: { [organizesWithClaude, onOrganizesAsked] in
          onOrganizesAsked?()
          return organizesWithClaude
        }, cloud: cloud,
        cleanupModel: cleanupModel,
        preparation: { [preparation] in preparation }))
  }

  func sessionFolders() -> [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: sessionsFolder.path))?.sorted() ?? []
  }

  func exportedNames() -> [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: destination.path))?.sorted() ?? []
  }

  func manifest(of id: UUID = fixedID) throws -> SessionManifest {
    let url = sessionsFolder.appending(path: id.uuidString.lowercased()).appending(
      path: "manifesto.json")
    return try SessionManifest.read(from: url)
  }

  func exportedText(_ name: String = "Reunião de 01-12-2026 14h03.md") throws -> String {
    try String(contentsOf: destination.appending(path: name), encoding: .utf8)
  }
}

/// Registra cada estado que a sessão anuncia.
@MainActor
final class StateLog {
  var states: [SessionState] = []
  var manifestStates: [String?] = []

  init(_ session: Session, watching bench: Bench? = nil) {
    session.onStateChange = { [self] state in
      states.append(state)
      manifestStates.append(try? bench?.manifest().state)
    }
  }

  var kinds: [String] {
    states.reduce(into: []) { kinds, state in
      if kinds.last != state.kind { kinds.append(state.kind) }
    }
  }
}

/// Espera, em tempo real e por pouco, uma condição que depende de filas de fundo.
@MainActor
func waitUntil(timeout: Duration = .seconds(3), _ condition: () -> Bool) async {
  let deadline = ContinuousClock.now + timeout
  while !condition(), ContinuousClock.now < deadline {
    try? await Task.sleep(for: .milliseconds(5))
  }
}
