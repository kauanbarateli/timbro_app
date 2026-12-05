import AppKit
import TimbroKit

/// Liga a `Session` do TimbroKit ao app: monta as peças de verdade (microfone, transcrição da
/// Apple, pastas do usuário) e traduz as ações do painel e da barra de menus em chamadas à sessão.
final class RecordingController {
  let session: Session
  let microphone: MicrophoneChoice
  let meetingAudio: MeetingAudioChoice

  init(
    microphone: MicrophoneChoice, meetingAudio: MeetingAudioChoice,
    configuration: SessionConfiguration? = nil
  ) {
    self.microphone = microphone
    self.meetingAudio = meetingAudio
    session = Session(configuration: configuration ?? Self.liveConfiguration())
  }

  /// A configuração de verdade: microfone do Mac, tap de processo do app para o áudio da reunião
  /// (com o ScreenCaptureKit como alternativa), `SpeechTranscriber` da Apple (o motor padrão) e o
  /// Parakeet (só usado quando a pessoa o escolhe e baixa o modelo; tickets 23 e 31), a separação de
  /// vozes do FluidAudio (que nunca baixa o modelo sozinha) e as pastas do usuário. Nada disto roda até
  /// a pessoa clicar em **Iniciar gravação**. A pasta dos arquivos, as instruções do modo Local e
  /// **Manter áudio** vêm das preferências (Configurações), lidas de novo a cada uso. A transcrição
  /// na nuvem (ticket 34) só roda com **Transcrever na nuvem** ligado.
  static func liveConfiguration(preferences: Preferences = AppPreferences.shared)
    -> SessionConfiguration
  {
    let claudeCodeModel = organizationModel
    return SessionConfiguration(
      makeMicrophone: { MicrophoneSource(deviceUID: $0) },
      captureMethod: captureMethod,
      transcriber: AppleSpeechTranscriber(),
      parakeet: ParakeetTranscriber(),
      // A transcrição durante a gravação (ticket 28), com o motor da Apple:
      // `defaults write com.kauanbarateli.timbro processing.liveTranscription -bool false` desliga.
      liveTranscriber: AppleSpeechTranscriber(),
      transcribesLive: { preferences.liveTranscription },
      diarizer: FluidAudioDiarizer(models: VoiceSeparation.shared.models),
      // E durante a gravação, em janelas (ticket 33), com o mesmo interruptor da transcrição ao vivo.
      windowDiarizer: FluidAudioDiarizer(models: VoiceSeparation.shared.models),
      otherPersonName: { MainActor.assumeIsolated { VoiceSeparation.shared.nameForSession } },
      storageRoot: sessionsFolder,
      destination: { preferences.effectiveDestination },
      instructions: { preferences.instructions },
      keepAudioProvider: { preferences.keepAudio },
      // **Organizar com o Claude**: o Claude Code do Mac, com o login da pessoa (ticket 24), ou a
      // API com a chave do Keychain (ticket 21), conforme a escolha de Configurações.
      organizer: .chosen(
        preferences: preferences, vault: AppAPI.vault,
        claudeCode: { ClaudeCLI(model: claudeCodeModel) }, api: AppAPI.client),
      organizesWithClaude: { preferences.organizeWithClaude },
      // **Transcrever na nuvem** (ticket 34), desligado por padrão, com a chave do Keychain.
      cloud: AppCloud.configuration(preferences: preferences),
      // **Limpar a transcrição no Mac** (ticket 42), com o modelo do Apple Intelligence.
      cleanupModel: AppCleanup.model,
      // O preparo da cópia que vai ao motor (ticket 40), pelas preferências `processing.audioPrep.*`.
      preparation: { preferences.audioPreparation() })
  }

  /// O modelo que o Claude Code usa para organizar. Ajustes não tem seletor para isto: a troca
  /// segue por `defaults write com.kauanbarateli.timbro organize.model sonnet`. O modelo da API se
  /// escolhe em Configurações.
  static var organizationModel: String {
    UserDefaults.standard.string(forKey: "organize.model") ?? ClaudeCLI.defaultModel
  }

  /// O método de captura do áudio da reunião: o tap de processo, a menos que a pessoa troque pelo
  /// ScreenCaptureKit (decisão D5 provisória). Ajustes não tem seletor para isto, então a troca
  /// segue por `defaults write com.kauanbarateli.timbro capture.method screenCaptureKit`.
  static var captureMethod: CaptureMethod {
    UserDefaults.standard.string(forKey: "capture.method").flatMap(CaptureMethod.init(rawValue:))
      ?? .tapApp
  }

  /// `~/Library/Application Support/Timbro/Sessoes`, uma pasta por sessão.
  nonisolated static var sessionsFolder: URL {
    URL.applicationSupportDirectory.appending(path: "Timbro/Sessoes", directoryHint: .isDirectory)
  }

  // MARK: Ações

  func start() {
    // Depois de um resultado, **Iniciar gravação** da barra de menus abre uma sessão nova. Do
    // arquivo salvo quem sai é a própria sessão, sem perder a organização que falhou.
    switch session.state {
    case .failed, .exportPending: session.dismiss()
    default: break
    }
    let uid = microphone.effectiveUID
    let app = meetingAudio.selected
    Task { await session.start(microphone: uid, sourceApp: app) }
  }

  func stop() {
    Task { await session.stop() }
  }

  func pause() {
    Task { await session.pause() }
  }

  func resume() {
    Task { await session.resume() }
  }

  func retry() {
    Task { await session.retry() }
  }

  /// **Transcrever de novo** com o motor escolhido (ticket 43). `draft` é a revisão aberta.
  func retranscribe(with choice: RetranscriptionChoice, keeping draft: SessionDocument? = nil) {
    Task { await session.retranscribe(with: choice, keeping: draft) }
  }

  /// **Processar o que foi gravado**, no painel da gravação interrompida.
  func recover() {
    guard case .interrupted(let id) = session.state else { return }
    Task { await session.recover(id) }
  }

  /// **Descartar**, no mesmo painel.
  func discard() {
    session.discard()
  }

  /// **Escolher outro local**: exporta o documento já processado para a pasta escolhida.
  func export(to folder: URL) {
    session.export(to: folder)
  }

  /// A pessoa leu o aviso de sessões antigas apagadas.
  func acknowledgeRetentionNotice() {
    session.acknowledgeRetentionNotice()
  }

  func dismiss() {
    session.dismiss()
  }

  /// **Ver destino**: mostra o arquivo salvo no Finder.
  ///
  /// O painel não ativa o app (ticket 19), e desde o macOS 14 um app só traz outro para a frente se
  /// ele mesmo estiver ativo. Sem ativar o Timbro e ceder a vez ao Finder, a janela do Finder abria
  /// atrás do Meet, ou noutro Space, e o clique parecia não fazer nada.
  func revealDestination() {
    if case .saved(let file, _, _) = session.state {
      NSApp.activate(ignoringOtherApps: true)
      NSApp.yieldActivation(toApplicationWithBundleIdentifier: "com.apple.finder")
      if FileManager.default.fileExists(atPath: file.path) {
        NSWorkspace.shared.activateFileViewerSelecting([file])
      } else {
        // Movido ou apagado por fora: abre ao menos a pasta onde ele foi salvo.
        NSWorkspace.shared.open(file.deletingLastPathComponent())
      }
    }
    session.dismiss()
  }

  /// O painel de Privacidade da permissão que falta, nos Ajustes do Mac.
  func openPrivacy(_ permission: Permission) {
    let pane =
      switch permission {
      case .microphone: "Privacy_Microphone"
      case .systemAudio: "Privacy_AudioCapture"
      case .screenRecording: "Privacy_ScreenCapture"
      }
    guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")
    else { return }
    NSWorkspace.shared.open(url)
  }
}
