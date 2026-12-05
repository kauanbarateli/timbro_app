#if DEBUG
  import AVFoundation
  import Foundation
  import Synchronization
  import TimbroKit

  /// Peças falsas para exercitar o fluxo inteiro do app sem microfone, sem áudio do sistema, sem
  /// permissão do macOS e sem tocar em Documentos. Só no build Debug, com `--fake-session`. Tudo vai
  /// para uma pasta temporária, que `dump-state` informa. O cenário (permissão do áudio do sistema,
  /// faixa remota muda ou caída, microfone caído, repouso do Mac e disco cheio) muda em tempo real
  /// pelos ganchos `session <ação>`. `session meet-signals` acrescenta sinais do Meet inventados
  /// (`DebugMeetScript`) para a sugestão de nomes do ticket 14; sem ela, nenhum sinal chega. A
  /// organização pelo Claude (ticket 24) usa o `DebugClaude` e, no modo API (ticket 21), o
  /// `DebugAPI`; a transcrição na nuvem (ticket 34), o `DebugCloud`.
  ///
  /// `TIMBRO_FAKE_FOLDER=/caminho` fixa a pasta de trabalho, em vez de uma nova por processo: um
  /// Timbro falso aberto depois de um `kill -9` encontra a gravação que o anterior deixou
  /// (ticket 08, `docs/evidencias/08/`).
  ///
  /// A transcrição durante a gravação (ticket 28) só existe com `TIMBRO_FAKE_LIVE`: `canned` (um
  /// trecho inventado a cada 4 s de áudio), `fail` (o motor ao vivo falha) ou `apple` (o motor de
  /// verdade, ao vivo e por arquivo, alimentado por `TIMBRO_FAKE_AUDIO=<pasta com microphone.caf e
  /// meeting.caf>` sintéticos, em tempo real e sem tocar som: é a medição de CPU e de espera). Sem a
  /// variável, o modo falso transcreve só ao parar, como os roteiros anteriores esperam.
  ///
  /// Com a mesma variável, as vozes também são separadas durante a gravação (ticket 33): o falso, em
  /// janelas de 12 s, anota cada pedido em `pedidos-de-vozes.jsonl`, e `voices-window-fail` e
  /// `voices-window-ok` fazem as próximas janelas falharem ou não.
  /// `TIMBRO_FAKE_VOICE_MODELS=<pasta que contém speaker-diarization/>` troca o separador falso pelo
  /// de verdade, sem rede e com as janelas do app, para medir CPU, memória e espera, e
  /// `TIMBRO_FAKE_LIVE_VOICES=0` separa as vozes só ao parar, para medir o antes.
  enum DebugFakes {
    static var isEnabled: Bool { CommandLine.arguments.contains("--fake-session") }

    nonisolated static let workFolder: URL = {
      if let path = ProcessInfo.processInfo.environment["TIMBRO_FAKE_FOLDER"], !path.isEmpty {
        return URL(fileURLWithPath: path, isDirectory: true)
      }
      return FileManager.default.temporaryDirectory.appending(
        path: "TimbroDebug-\(ProcessInfo.processInfo.processIdentifier)",
        directoryHint: .isDirectory)
    }()

    /// A origem escolhida de saída no modo falso: o Firefox, como na verificação da manhã.
    static let sourceApp = SourceApp(bundleID: "org.mozilla.firefox", name: "Firefox")

    static let scenario = DebugScenario()

    static var liveMode: String? { ProcessInfo.processInfo.environment["TIMBRO_FAKE_LIVE"] }

    /// O que o preparo fez com cada faixa que foi ao motor (ticket 40).
    nonisolated static let preparations = FakePreparationLog()

    /// Se o modelo falso do cancelador de eco está "no disco" (ticket 41).
    nonisolated static let echoModel = Mutex(false)
    nonisolated static var hasEchoModel: Bool { echoModel.withLock { $0 } }
    /// Se o microfone falso "ouviu a reunião": a porta pelo som é falsa, porque tons não são eco.
    nonisolated static let echoLeak = Mutex(true)
    nonisolated static var hasEchoLeak: Bool { echoLeak.withLock { $0 } }

    /// O preparo das preferências (`processing.audioPrep.*`), anotando cada faixa preparada. O
    /// detector de voz e o cancelador de eco são falsos (tickets 39 e 41): o modo falso não lê os
    /// modelos do app. O cancelador só existe depois de `echo-model-present`, como o de verdade só
    /// com o modelo no disco.
    nonisolated static func preparation(preferences: Preferences) -> AudioPreparation {
      var preparation = AudioPreparation(
        filter: preferences.audioPrepFilter,
        speechDetector: preferences.audioPrepSilenceCut ? FakeSpeechDetector() : nil,
        echoCanceller: preferences.audioPrepEchoCancel && hasEchoModel
          ? FakeEchoCanceller() : nil)
      preparation.detectsLeak = { _, _, _ in hasEchoLeak }
      preparation.onPrepared = { preparations.record(track: $0, prepared: $1) }
      return preparation
    }

    /// O modelo de separação de vozes falso (ticket 09). Sai **sem baixar**, como o modelo de
    /// verdade antes de a pessoa clicar em **Baixar**: a sessão falsa segue com Participante 1 e o
    /// painel diz por quê. `diarization-model-present` e `install-model` mudam isso em tempo real.
    static let voiceModel = FakeVoiceModel()

    static let voiceSeparation = makeVoiceSeparation()

    /// O Parakeet falso (tickets 23 e 31): os pesos são pastas de mentira em
    /// `<pasta de trabalho>/Modelos`, com a migração de verdade (`ParakeetModels`) e a rede de
    /// mentira. Sai **sem modelo nenhum**, como o de verdade antes do clique em **Baixar**;
    /// `TIMBRO_FAKE_PARAKEET_KEEP=1` guarda o que a abertura anterior deixou (para o `kill -9`).
    /// `parakeet-model-present` (só o Ultra), `parakeet-v3-present` (só o v3, como quem o baixou
    /// antes) e `parakeet-model-missing` (nada: com o Parakeet escolhido, o modelo que sumiu) mudam
    /// o disco em tempo real; `parakeet-download-fail` e `parakeet-download-ok` fazem o próximo
    /// download falhar ou concluir.
    static let parakeetFake = FakeParakeetRepository(
      directory: workFolder.appending(path: "Modelos", directoryHint: .isDirectory),
      keeps: ProcessInfo.processInfo.environment["TIMBRO_FAKE_PARAKEET_KEEP"] == "1")

    static let parakeetModels = ParakeetModels(
      directory: parakeetFake.directory,
      sessions: workFolder.appending(path: "Sessoes", directoryHint: .isDirectory),
      backend: parakeetFake.backend)

    static let parakeetModel = ModelInstallation.parakeet(models: parakeetModels)

    private static func makeVoiceSeparation() -> VoiceSeparation {
      let model = voiceModel
      return VoiceSeparation.standIn(
        isInstalled: { model.isInstalled },
        installer: { progress in
          // Um download de mentira, sem rede: cinco passos.
          for step in 1...5 {
            try await Task.sleep(for: .milliseconds(200))
            progress(Double(step) / 5)
          }
          model.setInstalled(true)
        })
    }

    static func configuration(preferences: Preferences = AppPreferences.shared)
      -> SessionConfiguration
    {
      let folder = workFolder
      let scenario = scenario
      let voiceModel = voiceModel
      // O painel e a sessão falam com o mesmo modelo falso.
      VoiceSeparation.shared = voiceSeparation
      // Como `~/Documents`, a pasta-mãe de `Reuniões` já existe; o exportador só cria a última.
      try? FileManager.default.createDirectory(
        at: folder.appending(path: "Documentos", directoryHint: .isDirectory),
        withIntermediateDirectories: true)
      var liveLimits = LiveTranscriptionLimits()
      // O falso finaliza de 4 em 4 s, e o ponto de salvamento acompanha.
      if liveMode == "canned" { liveLimits.checkpointEvery = 4 }
      return SessionConfiguration(
        permissions: DebugPermissions(scenario: scenario),
        makeMicrophone: { _ in source(.microphone, scenario: scenario) },
        makeMeetingAudio: { _, _ in source(.meeting, scenario: scenario) },
        // Mais curta que a de verdade (4 s), para o aviso aparecer logo na verificação.
        levelCheck: LevelCheck(delay: .seconds(2), interval: .seconds(1)),
        // O disco confere a cada segundo, e não a cada minuto, para a verificação não esperar.
        diskCheck: DiskCheck(interval: .seconds(1), freeBytes: { scenario.freeBytes }),
        powerEvents: DebugPowerEvents(scenario: scenario),
        transcriber: liveMode == "apple"
          ? AppleSpeechTranscriber()
          : CannedTranscriber(requestLog: folder.appending(path: "pedidos-ao-motor.jsonl")),
        parakeet: CannedParakeetTranscriber(
          models: parakeetModels, requestLog: folder.appending(path: "pedidos-ao-motor.jsonl")),
        liveTranscriber: liveTranscriber(),
        transcribesLive: { preferences.liveTranscription },
        liveLimits: liveLimits,
        diarizer: diarizer(model: voiceModel, folder: folder),
        windowDiarizer: windowDiarizer(model: voiceModel, folder: folder),
        diarizationLimits: diarizationLimits(),
        otherPersonName: { MainActor.assumeIsolated { VoiceSeparation.shared.nameForSession } },
        storageRoot: folder.appending(path: "Sessoes", directoryHint: .isDirectory),
        // Sem pasta escolhida em Ajustes, a pasta falsa de sempre; com uma, o arquivo vai para lá.
        // `destination-gone` faz a pasta sumir como um volume removido, e `destination-back` a traz
        // de volta: o cenário do painel **Pasta indisponível**.
        destination: {
          guard scenario.destinationAvailable else {
            return folder.appending(path: "Volumes/Externo/Reuniões", directoryHint: .isDirectory)
          }
          return preferences.destinationFolder
            ?? folder.appending(path: "Documentos/Reuniões", directoryHint: .isDirectory)
        },
        instructions: { preferences.instructions },
        // **Manter áudio** do modo falso: `TIMBRO_FAKE_KEEP_AUDIO=1` na abertura, ou a preferência.
        keepAudioProvider: { [keep = scenario.keepAudio] in keep || preferences.keepAudio },
        // A organização (tickets 24 e 21) só com `TIMBRO_FAKE_CLAUDE=<modo>` ou
        // `TIMBRO_FAKE_API=<modo>`.
        organizer: organizer(preferences: preferences),
        organizesWithClaude: { preferences.organizeWithClaude },
        // **Transcrever na nuvem** (ticket 34), desligado por padrão; o serviço é o `DebugCloud`.
        cloud: AppCloud.configuration(preferences: preferences),
        // A limpeza no Mac (ticket 42), com o modelo falso: nunca o Apple Intelligence.
        cleanupModel: AppCleanup.model,
        preparation: { preparation(preferences: preferences) })
    }

    /// Quantas janelas de vozes cada pasta de sessão tem salvas no `vozes-parciais.json`.
    static var savedVoiceWindows: [Int] {
      let sessions = workFolder.appending(path: "Sessoes", directoryHint: .isDirectory)
      let folders =
        (try? FileManager.default.contentsOfDirectory(
          at: sessions, includingPropertiesForKeys: nil)) ?? []
      return folders.compactMap { folder in
        guard let data = try? Data(contentsOf: folder.appending(path: "vozes-parciais.json")),
          let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let windows = saved["windows"] as? [Any]
        else { return nil }
        return windows.count
      }
    }

    /// O separador de verdade de `TIMBRO_FAKE_VOICE_MODELS`, quando pedido.
    private static var realVoices: FluidAudioDiarizer? {
      guard let path = ProcessInfo.processInfo.environment["TIMBRO_FAKE_VOICE_MODELS"] else {
        return nil
      }
      let models = DiarizationModels(directory: URL(fileURLWithPath: path, isDirectory: true))
      return FluidAudioDiarizer(models: models)
    }

    private static func diarizer(model: FakeVoiceModel, folder: URL) -> any Diarizer {
      if let realVoices {
        model.setInstalled(true)
        return realVoices
      }
      return CannedDiarizer(model: model, log: folder.appending(path: "pedidos-de-vozes.jsonl"))
    }

    private static func windowDiarizer(model: FakeVoiceModel, folder: URL) -> (any WindowDiarizer)?
    {
      guard liveMode != nil,
        ProcessInfo.processInfo.environment["TIMBRO_FAKE_LIVE_VOICES"] != "0"
      else { return nil }
      if let realVoices { return realVoices }
      return CannedDiarizer(model: model, log: folder.appending(path: "pedidos-de-vozes.jsonl"))
    }

    private static func diarizationLimits() -> LiveDiarizationLimits {
      var limits = LiveDiarizationLimits()
      // O falso ouve em janelas curtas, para uma gravação de teste ter várias.
      if realVoices == nil {
        limits.windows = DiarizationWindows(length: 12, overlap: 2, minimumLast: 6)
      }
      return limits
    }

    private static func liveTranscriber() -> (any StreamingTranscriber)? {
      switch liveMode {
      case "canned": CannedLiveTranscriber()
      case "fail": CannedLiveTranscriber(fails: true)
      case "apple": AppleSpeechTranscriber()
      default: nil
      }
    }

    private nonisolated static func source(_ voice: ToneSource.Voice, scenario: DebugScenario)
      -> any AudioSource
    {
      let name = voice == .microphone ? "microphone.caf" : "meeting.caf"
      if let file = ProcessInfo.processInfo.environment["TIMBRO_FAKE_AUDIO"] {
        return FileSource(url: URL(fileURLWithPath: file, isDirectory: true).appending(path: name))
      }
      return ToneSource(voice: voice, scenario: scenario)
    }

    /// Segue a escolha de Configurações, como no app de verdade, com os falsos dos dois lados.
    private static func organizer(preferences: Preferences) -> MeetingOrganizer? {
      guard DebugClaude.shared != nil || DebugAPI.requested != nil else { return nil }
      return .chosen(
        preferences: preferences, vault: AppAPI.vault,
        claudeCode: {
          guard let claude = DebugClaude.shared else { throw OrganizationFailure.claudeNotFound }
          return claude
        }, api: AppAPI.client,
        // `organize.concurrency` e `organize.partModel` vêm do conjunto de preferências do teste.
        tuning: { OrganizationTuning.read(from: DebugPreferences.defaults ?? .standard) })
    }

    /// Muda o cenário. Devolve `false` se a ação não é de cenário.
    static func apply(scenarioAction action: String) -> Bool {
      if DebugClaude.shared?.apply(action) == true { return true }
      if DebugAPI.shared?.apply(action) == true { return true }
      if DebugCloud.shared?.apply(action) == true { return true }
      if DebugCleanup.shared.apply(action) { return true }
      switch action {
      case "deny-system-audio": scenario.setSystemAudio(.denied)
      case "grant-system-audio": scenario.setSystemAudio(.granted)
      case "remote-silent": scenario.setRemote(.silent)
      case "remote-drop": scenario.setRemote(.dropped)
      case "remote-sound": scenario.setRemote(.speaking)
      case "mic-drop": scenario.setMicrophone(.dropped)
      case "mic-sound": scenario.setMicrophone(.speaking)
      case "sleep": scenario.sleepNow()
      case "disk-full": scenario.setFreeBytes(150_000_000)
      case "disk-ok": scenario.setFreeBytes(50_000_000_000)
      case "destination-gone": scenario.setDestinationAvailable(false)
      case "destination-back": scenario.setDestinationAvailable(true)
      case "echo-model-present": echoModel.withLock { $0 = true }
      case "echo-model-missing": echoModel.withLock { $0 = false }
      case "echo-leak-present": echoLeak.withLock { $0 = true }
      case "echo-leak-absent": echoLeak.withLock { $0 = false }
      case "diarization-model-missing":
        voiceModel.setInstalled(false)
        voiceSeparation.refresh()
      case "diarization-model-present":
        voiceModel.setInstalled(true)
        voiceSeparation.refresh()
      case "install-model": voiceSeparation.install()
      case "parakeet-model-missing":
        parakeetFake.set([])
        parakeetModel.refresh()
      case "parakeet-model-present":
        parakeetFake.set([.ultra, .vocabulary])
        parakeetModel.refresh()
      case "parakeet-v3-present":
        parakeetFake.set([.v3])
        parakeetModel.refresh()
      case "parakeet-download-fail": parakeetFake.setFailsDownload(true)
      case "parakeet-download-ok": parakeetFake.setFailsDownload(false)
      case "voices-window-fail": voiceModel.setFailsWindows(true)
      case "voices-window-ok": voiceModel.setFailsWindows(false)
      case "diarization-one-voice": voiceModel.setOneVoice(true)
      case "diarization-two-voices": voiceModel.setOneVoice(false)
      case _ where action.hasPrefix("set-name:"):
        voiceSeparation.otherPersonName = String(action.dropFirst("set-name:".count))
      default: return false
      }
      return true
    }
  }

  /// O que a fonte remota falsa faz agora.
  nonisolated enum RemoteBehavior: Sendable {
    /// Entrega um tom, como alguém falando.
    case speaking
    /// Entrega silêncio contínuo: o tap sem permissão grava mudo.
    case silent
    /// Não entrega nada: uma queda da fonte, que vira lacuna.
    case dropped
  }

  /// O estado do cenário falso, alterado pelos ganchos e lido pelas fontes e pelas permissões.
  nonisolated final class DebugScenario: Sendable {
    private struct State {
      var systemAudio = PermissionStatus.granted
      var remote = RemoteBehavior.speaking
      var microphone = RemoteBehavior.speaking
      var freeBytes: Int64 = 50_000_000_000
      var destinationAvailable = true
      var sleepObservers: [AsyncStream<Void>.Continuation] = []
    }
    private let state = Mutex(State())

    var systemAudio: PermissionStatus { state.withLock { $0.systemAudio } }
    var remote: RemoteBehavior { state.withLock { $0.remote } }
    var microphone: RemoteBehavior { state.withLock { $0.microphone } }
    var freeBytes: Int64 { state.withLock { $0.freeBytes } }
    var destinationAvailable: Bool { state.withLock { $0.destinationAvailable } }
    /// **Manter áudio** do modo falso: vem de `TIMBRO_FAKE_KEEP_AUDIO=1`, na abertura.
    var keepAudio: Bool { ProcessInfo.processInfo.environment["TIMBRO_FAKE_KEEP_AUDIO"] == "1" }
    func setSystemAudio(_ status: PermissionStatus) { state.withLock { $0.systemAudio = status } }
    func setRemote(_ behavior: RemoteBehavior) { state.withLock { $0.remote = behavior } }
    func setMicrophone(_ behavior: RemoteBehavior) { state.withLock { $0.microphone = behavior } }
    func setFreeBytes(_ bytes: Int64) { state.withLock { $0.freeBytes = bytes } }
    func setDestinationAvailable(_ value: Bool) {
      state.withLock { $0.destinationAvailable = value }
    }

    /// O Mac "vai dormir": avisa a sessão como a notificação de verdade.
    func sleepNow() {
      for observer in state.withLock({ $0.sleepObservers }) { observer.yield() }
    }

    func observeSleep() -> AsyncStream<Void> {
      let (stream, continuation) = AsyncStream<Void>.makeStream()
      state.withLock { $0.sleepObservers.append(continuation) }
      return stream
    }
  }

  /// O repouso do Mac do modo falso: dispara pelo gancho `sleep`.
  nonisolated struct DebugPowerEvents: PowerEvents {
    let scenario: DebugScenario
    func willSleep() -> AsyncStream<Void> { scenario.observeSleep() }
  }

  nonisolated struct DebugPermissions: PermissionProvider {
    let scenario: DebugScenario

    func status(for permission: Permission) -> PermissionStatus {
      permission == .systemAudio ? scenario.systemAudio : .granted
    }

    func request(_ permission: Permission) async -> Bool {
      status(for: permission) == .granted
    }
  }

  /// Um tom escrito em tempo real, no horário de host de verdade: 440 Hz para o microfone e
  /// 330 Hz para a reunião, que obedece ao cenário.
  nonisolated final class ToneSource: AudioSource {
    enum Voice: Sendable { case microphone, meeting }

    private let voice: Voice
    private let scenario: DebugScenario
    private let task = LockedTask()

    init(voice: Voice, scenario: DebugScenario) {
      self.voice = voice
      self.scenario = scenario
    }

    func start(sink: any AudioSink, clock: any SessionClock) async throws {
      let voice = voice
      let scenario = scenario
      task.set(
        Task.detached {
          let rate = 16_000.0
          let frequency = voice == .microphone ? 440.0 : 330.0
          var phase = 0.0
          var last = clock.hostTime()
          while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
            let now = clock.hostTime()
            let frames = Int((now - last) * rate)
            guard frames > 0 else { continue }
            let hostStart = last
            last += Double(frames) / rate

            var amplitude: Float = voice == .microphone ? 0.3 : 0.2
            let behavior = voice == .microphone ? scenario.microphone : scenario.remote
            switch behavior {
            case .dropped: continue
            case .silent: amplitude = 0
            case .speaking: break
            }
            let samples = (0..<frames).map { _ -> Float in
              phase += 2 * .pi * frequency / rate
              return amplitude * Float(sin(phase))
            }
            sink.deliver(AudioChunk(hostTime: hostStart, sampleRate: rate, samples: samples))
          }
        })
    }

    func stop() async { task.cancel() }
  }

  /// Entrega, em tempo real e em pedaços de 100 ms, o áudio de um arquivo sintético, recomeçando
  /// quando acaba. Não toca som: só alimenta o gravador.
  nonisolated final class FileSource: AudioSource {
    private let url: URL
    private let task = LockedTask()

    init(url: URL) { self.url = url }

    func start(sink: any AudioSink, clock: any SessionClock) async throws {
      let file = try AVAudioFile(
        forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
      guard
        let buffer = AVAudioPCMBuffer(
          pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
      else { throw CocoaError(.fileReadCorruptFile) }
      try file.read(into: buffer)
      let samples = Array(
        UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
      let rate = file.processingFormat.sampleRate
      guard !samples.isEmpty else { return }
      task.set(
        Task.detached {
          let start = clock.hostTime()
          var sent = 0
          while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
            let due = Int((clock.hostTime() - start) * rate)
            while sent < due {
              let offset = sent % samples.count
              let count = min(due - sent, Int(rate / 10), samples.count - offset)
              sink.deliver(
                AudioChunk(
                  hostTime: start + Double(sent) / rate, sampleRate: rate,
                  samples: Array(samples[offset..<offset + count])))
              sent += count
            }
          }
        })
    }

    func stop() async { task.cancel() }
  }

  /// O transcritor ao vivo falso (ticket 28): um trecho inventado a cada 4 s de áudio, um segundo
  /// depois de ele passar, como o de verdade, que só finaliza o que já ficou para trás.
  nonisolated struct CannedLiveTranscriber: StreamingTranscriber {
    var fails = false

    func transcribe(
      live audio: LiveAudio, language: Locale, vocabulary: [String],
      finalized: @escaping FinalizedSpeech
    ) async throws {
      if fails { throw TranscriptionError.failed("roteiro") }
      var heard = 0
      var phrases = 0
      for await samples in audio {
        heard += samples.count
        while Double(phrases + 1) * 4 <= Double(heard) / 16_000 - 1 {
          let start = Double(phrases) * 4 + 0.5
          phrases += 1
          await finalized(
            [Segment(start: start, end: start + 2.5, text: "Trecho ao vivo \(phrases).")],
            Double(phrases) * 4)
        }
      }
      await finalized([], Double(heard) / 16_000)
    }
  }

  /// Guarda uma `Task` de forma segura entre threads.
  private nonisolated final class LockedTask: @unchecked Sendable {
    private let lock = NSLock()
    private var task: Task<Void, Never>?
    func set(_ task: Task<Void, Never>) {
      lock.lock()
      self.task = task
      lock.unlock()
    }
    func cancel() {
      lock.lock()
      task?.cancel()
      task = nil
      lock.unlock()
    }
  }

  /// O detector de voz do modo falso (ticket 39): fala é o que passa de −50 dBFS, em quadros de
  /// 100 ms. Com o tom constante das fontes falsas, a faixa é toda fala; um microfone que caiu
  /// (`session mic-drop`) vira uma pausa a cortar, e `session remote-silent`, uma faixa sem fala.
  nonisolated struct FakeSpeechDetector: SpeechDetecting {
    @concurrent func speech(in track: URL) async throws -> [Range<Int>] {
      let file = try AVAudioFile(
        forReading: track, commonFormat: .pcmFormatFloat32, interleaved: false)
      let frame = 1_600
      guard
        let buffer = AVAudioPCMBuffer(
          pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(frame))
      else { return [] }
      var spans: [Range<Int>] = []
      var offset = 0
      while file.framePosition < file.length {
        try file.read(into: buffer, frameCount: AVAudioFrameCount(frame))
        let count = Int(buffer.frameLength)
        guard count > 0, let samples = buffer.floatChannelData?[0] else { break }
        var energy: Float = 0
        for index in 0..<count { energy += samples[index] * samples[index] }
        if (energy / Float(count)).squareRoot() > 0.003 { spans.append(offset..<(offset + count)) }
        offset += count
      }
      return SilenceCut.merged(spans)
    }
  }

  /// O cancelador de eco falso (ticket 41): copia o microfone, que o modo falso faz de tons.
  nonisolated struct FakeEchoCanceller: EchoCancelling {
    func cancel(
      microphone: URL, reference: URL, referenceStart: TimeInterval, to destination: URL
    ) async throws {
      try? FileManager.default.removeItem(at: destination)
      try FileManager.default.copyItem(at: microphone, to: destination)
    }
  }

  /// O que o preparo fez com cada faixa, para o `dump-state` e o `pedidos-ao-motor.jsonl`.
  nonisolated final class FakePreparationLog: Sendable {
    private struct State {
      var entries: [[String: any Sendable]] = []
      var copies: [String: [String: any Sendable]] = [:]
    }
    private let state = Mutex(State())

    var entries: [[String: any Sendable]] { state.withLock { $0.entries } }

    func record(track: URL, prepared: PreparedTrack) {
      let report = prepared.report
      let cut = prepared.map != nil || report.silent
      var entry: [String: any Sendable] = [
        "preparos": [
          report.echo ? "eco" : nil, report.filter ? "filtro" : nil, cut ? "corte" : nil,
        ].compactMap { $0 },
        "ganho": report.gain, "segundos": report.seconds, "poupado": report.removedSeconds,
        "semFala": report.silent,
      ]
      if let leak = report.leak { entry["vazamento"] = leak }
      state.withLock {
        if let copy = prepared.url { $0.copies[copy.path] = entry }
        entry["track"] = track.lastPathComponent
        $0.entries.append(entry)
      }
    }

    /// O que acrescentar ao pedido que o motor recebeu com a cópia `url`.
    func details(forCopy url: URL) -> [String: any Sendable] {
      state.withLock { $0.copies[url.path] ?? [:] }
    }
  }

  /// Devolve falas combinadas por faixa, com o progresso andando devagar para a barra poder ser
  /// vista. As falas são sintéticas.
  nonisolated struct CannedTranscriber: Transcriber {
    /// Uma linha por faixa transcrita, com o idioma e o vocabulário que a sessão pediu: é por ela
    /// que a verificação do ticket 18 vê as instruções congeladas chegarem ao motor.
    var requestLog: URL?

    func transcribe(
      track: URL, language: Locale, vocabulary: [String],
      progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Segment] {
      log(track: track, language: language, vocabulary: vocabulary)
      for step in 0...8 {
        progress(Double(step) / 8)
        try await Task.sleep(for: .milliseconds(300))
      }
      // A reunião longa do ticket 26, com o Claude falso que a pede.
      if let count = DebugClaude.shared?.longMeetingCount {
        return DebugLongMeeting.segments(
          remote: track.lastPathComponent.hasPrefix("remota"), count: count)
      }
      if track.lastPathComponent.hasPrefix("remota") {
        // Com sinais do Meet na pasta da sessão (`session meet-signals`), a conversa é a de
        // `DebugMeetScript`: três pessoas, falas suficientes para a sugestão de nomes (ticket 14).
        if DebugMeetScript.isActive(forTrack: track) { return DebugMeetScript.segments }
        // Com `TIMBRO_FAKE_LOCAL_CLEANUP`, a conversa tem hesitações, para a limpeza ter o que
        // tirar (ticket 42).
        if DebugCleanup.isRequested {
          return [
            Segment(start: 2.4, end: 5.0, text: "Hum, bom dia! Pode falar, né, estamos ouvindo."),
            Segment(
              start: 7.8, end: 10.5, text: "Entendido, hum, vou revisar o orçamento até sexta."),
          ]
        }
        return [
          Segment(start: 2.4, end: 5.0, text: "Bom dia! Pode falar, estamos ouvindo."),
          Segment(start: 7.8, end: 10.5, text: "Entendido. Vou revisar o orçamento até sexta."),
        ]
      }
      if DebugCleanup.isRequested {
        return [
          Segment(start: 1.2, end: 4.0, text: "Bom dia, hum, vamos começar a reunião, né."),
          Segment(start: 6.5, end: 9.0, text: "Ahn, preciso falar sobre o orçamento de dezembro."),
        ]
      }
      return [
        Segment(start: 1.2, end: 4.0, text: "Bom dia, vamos começar a reunião."),
        Segment(start: 6.5, end: 9.0, text: "Preciso falar sobre o orçamento de dezembro."),
      ]
    }
  }

  extension CannedTranscriber {
    fileprivate func log(track: URL, language: Locale, vocabulary: [String]) {
      guard let requestLog else { return }
      var entry: [String: Any] = [
        "engine": "apple", "track": track.lastPathComponent,
        "language": language.identifier(.bcp47), "vocabulary": vocabulary,
      ]
      entry.merge(DebugFakes.preparations.details(forCopy: track)) { old, _ in old }
      guard var data = try? JSONSerialization.data(withJSONObject: entry, options: [.sortedKeys])
      else { return }
      data.append(0x0A)
      if let handle = try? FileHandle(forWritingTo: requestLog) {
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
      } else {
        try? data.write(to: requestLog)
      }
    }
  }

  /// Os pesos do Parakeet no modo falso: cada parte "está no disco" se a pasta dela tem o arquivo
  /// `pronto`, o download falso o escreve devagar o bastante para a barra ser vista, e carregar não
  /// faz nada.
  nonisolated final class FakeParakeetRepository: Sendable {
    struct DownloadFailure: Error {}
    private static let parts: [ParakeetModels.Part] = [.v3, .ultra, .vocabulary]
    let directory: URL
    private let failing = Mutex(false)

    init(directory: URL, keeps: Bool) {
      self.directory = directory
      if !keeps { set([]) }
    }

    var failsDownload: Bool { failing.withLock { $0 } }
    func setFailsDownload(_ value: Bool) { failing.withLock { $0 = value } }

    private func folder(of part: ParakeetModels.Part) -> URL {
      ParakeetModels(directory: directory).folder(of: part)
    }

    /// Deixa no disco só as partes pedidas. As pastas das outras somem, como se nunca tivessem vindo.
    func set(_ present: [ParakeetModels.Part]) {
      for part in Self.parts {
        let folder = folder(of: part)
        try? FileManager.default.removeItem(at: folder)
        if present.contains(part) { write(folder) }
      }
    }

    private func write(_ folder: URL) {
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try? Data("pronto".utf8).write(to: folder.appending(path: "pronto"))
    }

    var backend: ParakeetModels.Backend {
      ParakeetModels.Backend(
        isPresent: { _, folder in
          FileManager.default.fileExists(atPath: folder.appending(path: "pronto").path)
        },
        download: { [self] part, folder, progress in
          // Um download de mentira, sem rede: oito passos no Ultra e dois no CTC.
          let steps = part == .ultra ? 8 : 2
          for step in 1...steps {
            try await Task.sleep(for: .milliseconds(250))
            progress(Double(step) / Double(steps))
            if failsDownload && step == min(steps, 5) { throw DownloadFailure() }
          }
          write(folder)
        },
        load: { _, _ in try await Task.sleep(for: .milliseconds(200)) })
    }
  }

  /// O Parakeet falso: as mesmas conversas de `CannedTranscriber`, com outras palavras, para o
  /// arquivo dizer qual motor o escreveu, e com o tempo de cada palavra, como o de verdade. Usa o
  /// modelo congelado na sessão, como o de verdade, e sem ele falha com `engineModelMissing`, sem
  /// rede: a sessão segue pela Apple. Ignora o idioma; os termos só chegam ao Ultra, e a linha do
  /// log diz o modelo e os termos recebidos.
  nonisolated struct CannedParakeetTranscriber: ParakeetTranscribing {
    let models: ParakeetModels
    var requestLog: URL?

    var versionForNewRecording: ParakeetVersion { models.versionForNewRecording }
    var installedVersion: ParakeetVersion? { models.currentVersion }

    func transcribe(
      track: URL, language: Locale, vocabulary: [String],
      progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Segment] {
      guard let version = models.version(forTrack: track) else {
        throw TranscriptionError.engineModelMissing(TranscriptionEngine.parakeet.name)
      }
      log(track: track, model: version, vocabulary: version == .ultra ? vocabulary : [])
      for step in 0...8 {
        progress(Double(step) / 8)
        try await Task.sleep(for: .milliseconds(300))
      }
      if track.lastPathComponent.hasPrefix("remota") {
        if DebugMeetScript.isActive(forTrack: track) { return DebugMeetScript.segments }
        return [
          Self.segment(2.4, 5.0, "Bom dia, pessoal. Pode falar, estamos ouvindo."),
          Self.segment(7.8, 10.5, "Entendido. Vou revisar o orçamento até sexta-feira."),
        ]
      }
      return [
        Self.segment(1.2, 4.0, "Bom dia a todos. Vamos começar a reunião."),
        Self.segment(6.5, 9.0, "Preciso falar sobre o orçamento de dezembro."),
      ]
    }

    /// Um trecho com as palavras espalhadas por igual entre o começo e o fim.
    private static func segment(_ start: Double, _ end: Double, _ text: String) -> Segment {
      let pieces = text.split(separator: " ").map(String.init)
      let step = (end - start) / Double(max(pieces.count, 1))
      let words = pieces.enumerated().map { index, piece in
        Segment.Word(
          start: start + Double(index) * step, end: start + Double(index + 1) * step,
          text: index == 0 ? piece : " " + piece)
      }
      return Segment(start: start, end: end, text: text, words: words)
    }

    private func log(track: URL, model: ParakeetVersion, vocabulary: [String]) {
      guard let requestLog else { return }
      var entry: [String: Any] = [
        "engine": "parakeet", "model": model.rawValue, "track": track.lastPathComponent,
        "language": "", "vocabulary": vocabulary,
      ]
      entry.merge(DebugFakes.preparations.details(forCopy: track)) { old, _ in old }
      guard var data = try? JSONSerialization.data(withJSONObject: entry, options: [.sortedKeys])
      else { return }
      data.append(0x0A)
      if let handle = try? FileHandle(forWritingTo: requestLog) {
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
      } else {
        try? data.write(to: requestLog)
      }
    }
  }

  /// Se o modelo de separação de vozes "está baixado", no modo falso, e o que já pediram a ele.
  nonisolated final class FakeVoiceModel: Sendable {
    private struct State {
      var installed = false
      /// A faixa remota tem uma voz só, como numa chamada individual.
      var oneVoice = false
      var failsWindows = false
      /// Os segundos de cada janela pedida, em ordem.
      var windows: [Double] = []
      var wholeTracks = 0
    }
    private let state = Mutex(State())
    var isInstalled: Bool { state.withLock { $0.installed } }
    var hasOneVoice: Bool { state.withLock { $0.oneVoice } }
    var failsWindows: Bool { state.withLock { $0.failsWindows } }
    var windowRequests: [Double] { state.withLock { $0.windows } }
    var wholeTrackRequests: Int { state.withLock { $0.wholeTracks } }
    func setInstalled(_ value: Bool) { state.withLock { $0.installed = value } }
    func setOneVoice(_ value: Bool) { state.withLock { $0.oneVoice = value } }
    func setFailsWindows(_ value: Bool) { state.withLock { $0.failsWindows = value } }

    /// Anota um pedido, aqui e em `log`, para um roteiro ler depois de o app cair.
    func record(window seconds: Double?, in log: URL) {
      let line = state.withLock { state -> String in
        if let seconds {
          state.windows.append(seconds)
          return #"{"pedido":"janela","segundos":\#(seconds)}"#
        }
        state.wholeTracks += 1
        return #"{"pedido":"faixa"}"#
      }
      let data = Data((line + "\n").utf8)
      if let handle = try? FileHandle(forWritingTo: log) {
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
      } else {
        try? data.write(to: log)
      }
    }
  }

  /// Separa a faixa remota falsa em duas vozes, com uma pausa para a etapa **Separando as vozes**
  /// poder ser vista. Sem o modelo falso, falha como o de verdade: `modelMissing`, sem rede. Em
  /// janelas, cada pedaço traz as mesmas duas vozes, nos mesmos segundos contados do começo dele.
  nonisolated struct CannedDiarizer: Diarizer, WindowDiarizer {
    let model: FakeVoiceModel
    let log: URL

    func diarize(track: URL) async throws -> [VoiceTurn] {
      model.record(window: nil, in: log)
      guard model.isInstalled else { throw DiarizationError.modelMissing }
      try await Task.sleep(for: .milliseconds(1500))
      if let count = DebugClaude.shared?.longMeetingCount {
        return DebugLongMeeting.turns(count: count)
      }
      // O cenário dos sinais do Meet traz as suas três vozes, uma por pessoa ou homônimo.
      if DebugMeetScript.isActive(forTrack: track) { return DebugMeetScript.turns }
      return turns()
    }

    func diarize(window samples: [Float]) async throws -> WindowVoices {
      let seconds = Double(samples.count) / 16_000
      model.record(window: seconds, in: log)
      guard model.isInstalled else { throw DiarizationError.modelMissing }
      guard !model.failsWindows else { throw DiarizationError.failed("falha pedida pelo teste") }
      try await Task.sleep(for: .milliseconds(300))
      let turns = turns().filter { $0.start < seconds }.map {
        VoiceTurn(group: $0.group, start: $0.start, end: min($0.end, seconds))
      }
      let voices = Set(turns.map(\.group)).sorted().map {
        LocalVoice(group: $0, embedding: $0 == "S1" ? [1, 0] : [0, 1])
      }
      return WindowVoices(turns: turns, voices: voices)
    }

    /// As duas falas de `CannedTranscriber`, cada uma de uma voz.
    private func turns() -> [VoiceTurn] {
      let second = model.hasOneVoice ? "S1" : "S2"
      return [
        VoiceTurn(group: "S1", start: 2.2, end: 5.2),
        VoiceTurn(group: second, start: 7.6, end: 10.7),
      ]
    }
  }
#endif
