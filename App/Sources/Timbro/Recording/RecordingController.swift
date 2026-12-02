import AppKit
import TimbroKit

/// Liga a `Session` do TimbroKit ao app: monta as peças de verdade (microfone, transcrição da
/// Apple, pastas do usuário) e traduz as ações do painel e da barra de menus em chamadas à sessão.
final class RecordingController {
  let session: Session
  let microphone: MicrophoneChoice

  init(microphone: MicrophoneChoice, configuration: SessionConfiguration? = nil) {
    self.microphone = microphone
    session = Session(configuration: configuration ?? Self.liveConfiguration())
  }

  /// A configuração de verdade: microfone do Mac, `SpeechTranscriber` da Apple e as pastas do
  /// usuário. Nada disto roda até a pessoa clicar em **Iniciar gravação**.
  static func liveConfiguration() -> SessionConfiguration {
    SessionConfiguration(
      makeMicrophone: { MicrophoneSource(deviceUID: $0) },
      transcriber: AppleSpeechTranscriber(),
      storageRoot: sessionsFolder,
      destination: { exportFolder })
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
    case .saved, .failed: session.dismiss()
    default: break
    }
    let uid = microphone.effectiveUID
    Task { await session.start(microphone: uid) }
  }

  func stop() {
    Task { await session.stop() }
  }

  func retry() {
    Task { await session.retry() }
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

  /// O painel de Privacidade do microfone nos Ajustes do Mac.
  func openMicrophonePrivacy() {
    guard
      let url = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
    else { return }
    NSWorkspace.shared.open(url)
  }
}
