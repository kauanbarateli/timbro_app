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
  /// (com o ScreenCaptureKit como alternativa), `SpeechTranscriber` da Apple, a separação de vozes
  /// do FluidAudio (que nunca baixa o modelo sozinha) e as pastas do usuário. Nada disto roda até a pessoa clicar em **Iniciar gravação**.
  static func liveConfiguration() -> SessionConfiguration {
    SessionConfiguration(
      makeMicrophone: { MicrophoneSource(deviceUID: $0) },
      captureMethod: captureMethod,
      transcriber: AppleSpeechTranscriber(),
      diarizer: FluidAudioDiarizer(models: VoiceSeparation.shared.models),
      otherPersonName: { MainActor.assumeIsolated { VoiceSeparation.shared.nameForSession } },
      storageRoot: sessionsFolder,
      destination: { exportFolder },
      keepAudio: keepAudio)
  }

  /// **Manter áudio** (D16): guarda a pasta da sessão depois de salvar. Desligado por padrão, e
  /// sem tela até as Configurações (ticket 18): `defaults write com.kauanbarateli.timbro
  /// retention.keepAudio -bool true`, e o Timbro precisa ser aberto de novo.
  static var keepAudio: Bool {
    UserDefaults.standard.bool(forKey: "retention.keepAudio")
  }

  /// O método de captura do áudio da reunião: o tap de processo, a menos que a pessoa troque pelo
  /// ScreenCaptureKit (decisão D5 provisória) até Ajustes existir (ticket 18):
  /// `defaults write com.kauanbarateli.timbro capture.method screenCaptureKit`.
  static var captureMethod: CaptureMethod {
    UserDefaults.standard.string(forKey: "capture.method").flatMap(CaptureMethod.init(rawValue:))
      ?? .tapApp
  }

  /// `~/Library/Application Support/Timbro/Sessoes`, uma pasta por sessão.
  nonisolated static var sessionsFolder: URL {
    URL.applicationSupportDirectory.appending(path: "Timbro/Sessoes", directoryHint: .isDirectory)
  }

  /// `~/Documents/Reuniões`, a pasta padrão dos arquivos. A pasta escolhida em Configurações
  /// (ticket 18) vai ocupar o lugar desta.
  nonisolated static var exportFolder: URL {
    URL.documentsDirectory.appending(path: "Reuniões", directoryHint: .isDirectory)
  }

  // MARK: Ações

  func start() {
    // Depois de um resultado, **Iniciar gravação** da barra de menus abre uma sessão nova.
    switch session.state {
    case .saved, .failed, .exportPending: session.dismiss()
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
  func revealDestination() {
    if case .saved(let file, _, _) = session.state {
      NSWorkspace.shared.activateFileViewerSelecting([file])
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
