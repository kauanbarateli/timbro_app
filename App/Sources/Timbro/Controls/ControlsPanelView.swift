import SwiftUI
import TimbroKit

@Observable
final class ControlsPresentation {
  /// Verdadeiro enquanto o painel está aberto. A animação de entrada e de saída parte dele.
  var isPresented = false
  /// Canto de onde o painel cresce: o mais perto do ícone.
  var anchor: UnitPoint = .topTrailing
  /// A tela mostrada, que acompanha o estado da sessão.
  var screen: PanelScreen = .controls
  /// O Vínculo com a extensão, para a linha do painel de gravação.
  var link: TimbroKit.Link?
  /// Se a pessoa abriu o painel e o teclado está com ele (ticket 19).
  var keyboard = PanelKeyboard()
}

/// Ações do painel. Gravar, encerrar, tentar de novo e ver o destino são reais. Os Ajustes do
/// Timbro chegam no ticket 18.
struct ControlsActions {
  var startRecording: Action = {}
  var stopRecording: Action = {}
  var pauseRecording: Action = {}
  var resumeRecording: Action = {}
  var retry: Action = {}
  /// **Processar o que foi gravado**, no painel da gravação interrompida (ticket 08).
  var recoverInterrupted: Action = {}
  /// **Descartar**, no mesmo painel.
  var discardInterrupted: Action = {}
  /// **Escolher outro local**, no painel de pasta indisponível.
  var chooseOtherFolder: Action = {}
  /// **Entendi**, no aviso de sessões antigas apagadas ou de uma organização que falhou.
  var acknowledgeNotice: Action = {}
  /// **Tentar de novo**, na organização pelo Claude que falhou (ticket 24).
  var retryOrganization: Action = {}
  /// **Nova gravação**, no painel de arquivo salvo: vai aos controles (ticket 26).
  var newRecording: Action = {}
  /// Fecha a tela de resultado e volta aos controles.
  var dismiss: Action = {}
  var revealDestination: Action = {}
  /// **Revisar falantes**: abre a janela de revisão (ticket 10).
  var reviewSpeakers: Action = {}
  /// **Transcrever de novo…**: o painel salvo passa à escolha do motor (ticket 43).
  var askRetranscription: Action = {}
  /// O motor escolhido.
  var retranscribe: @MainActor (RetranscriptionChoice) -> Void = { _ in }
  /// **Voltar**, da escolha do motor ao arquivo salvo.
  var leaveRetranscriptionChoice: Action = {}
  /// **Cancelar** a nova transcrição em andamento.
  var cancelRetranscription: Action = {}
  /// Os Ajustes do Timbro (ticket 18).
  var openSettings: Action = {}
  /// Os Ajustes do Mac, no painel de Privacidade da permissão que falta.
  var openPrivacy: @MainActor (Permission) -> Void = { _ in }
}

/// A tela atual do painel, sem a margem da sombra.
struct PanelScreenView: View {
  let screen: PanelScreen
  let actions: ControlsActions
  let microphone: MicrophoneChoice

  var body: some View {
    Group {
      switch screen {
      // Uma ramificação só: ganhar ou perder as linhas extras não refaz a tela, e o foco do teclado
      // fica no chip em que a pessoa escolheu o app. Refeita, a tela o levaria a **Iniciar
      // gravação**, e um segundo Espaço começaria a gravar.
      case .controls, .controlsExtended:
        ControlsScreen(actions: actions, microphone: microphone, extras: screen.controlsExtras)
      case .recording(let elapsed):
        RecordingScreen(elapsed: elapsed, actions: actions)
      case .paused(let elapsed, let reason):
        PausedScreen(elapsed: elapsed, reason: reason, actions: actions)
      case .preparing(let step, let progress, let retranscribing):
        PreparingScreen(
          step: step, progress: progress, retranscribingWith: retranscribing,
          cancel: actions.cancelRetranscription)
      case .saved(
        let fileName, let folder, let note, let canReview, let canRetryOrganization,
        let offersNewRecording, let offersRetranscription):
        SavedScreen(
          fileName: fileName, folder: folder, note: note, canReview: canReview,
          canRetryOrganization: canRetryOrganization, offersNewRecording: offersNewRecording,
          offersRetranscription: offersRetranscription, actions: actions)
      case .retranscriptionChoice(let options):
        RetranscriptionChoiceScreen(
          options: options, choose: actions.retranscribe, back: actions.leaveRetranscriptionChoice)
      case .permission(let missing):
        NoticeScreen(
          content: .permission(missing: missing), height: screen.size.height,
          primary: actions.retry, close: actions.dismiss,
          openSystemSettings: {
            if let first = NoticeScreen.Content.firstMissing(missing) { actions.openPrivacy(first) }
          })
      case .failure(let title, let message, let canRetry):
        NoticeScreen(
          content: .failure(title: title, message: message, canRetry: canRetry),
          height: screen.size.height,
          primary: canRetry ? actions.retry : actions.dismiss, close: actions.dismiss,
          openSystemSettings: {})
      case .interrupted(let message):
        NoticeScreen(
          content: .interrupted(message: message), height: screen.size.height,
          primary: actions.recoverInterrupted, secondary: actions.discardInterrupted,
          close: actions.dismiss, openSystemSettings: {})
      case .retranscriptionInterrupted(let message):
        NoticeScreen(
          content: .retranscriptionInterrupted(message: message), height: screen.size.height,
          primary: actions.recoverInterrupted, secondary: actions.discardInterrupted,
          close: actions.dismiss, openSystemSettings: {})
      case .exportPending(let message):
        NoticeScreen(
          content: .exportPending(message: message), height: screen.size.height,
          primary: actions.chooseOtherFolder, secondary: actions.dismiss, close: actions.dismiss,
          openSystemSettings: {})
      case .notice(let title, let message):
        NoticeScreen(
          content: .notice(title: title, message: message), height: screen.size.height,
          primary: actions.acknowledgeNotice, close: actions.acknowledgeNotice,
          openSystemSettings: {})
      case .organizationFailed(let message):
        NoticeScreen(
          content: .organizationFailed(message: message), height: screen.size.height,
          primary: actions.retryOrganization, secondary: actions.acknowledgeNotice,
          close: actions.acknowledgeNotice, openSystemSettings: {})
      }
    }
    .background(Palette.panel, in: .rect(cornerRadius: screen.cornerRadius))
  }
}

/// Painel com a sombra e a animação de abrir e fechar, como a janela o mostra.
struct ControlsPanelView: View {
  let presentation: ControlsPresentation
  let actions: ControlsActions
  let microphone: MicrophoneChoice

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let screen = presentation.screen
    let size = screen.size
    ZStack {
      PanelScreenView(screen: screen, actions: actions, microphone: microphone)
        // Cada tipo de tela é uma identidade: o progresso muda dentro da tela, sem refazê-la.
        .id(screen.kind)
        .transition(.opacity)
    }
    .environment(\.link, presentation.link)
    .environment(\.panelKeyboard, presentation.keyboard)
    .animation(.easeOut(duration: 0.14), value: screen.kind)
    // Sem o grupo, o SwiftUI projeta uma sombra para cada elemento de dentro do painel.
    .compositingGroup()
    .shadow(color: .black.opacity(0.2), radius: 12, x: 0, y: 8)
    // O painel cresce a partir do canto do ícone, e some mais rápido do que aparece. A saída
    // também é `easeOut`: o `easeIn` atrasa o começo, que é o que o olho vê. O **Esc** fecha sem
    // animar (`ControlsPanelController.close`). Com Reduzir Movimento, só a opacidade muda.
    .scaleEffect(presentation.isPresented || reduceMotion ? 1 : 0.96, anchor: presentation.anchor)
    .opacity(presentation.isPresented ? 1 : 0)
    .animation(
      .easeOut(duration: presentation.isPresented ? 0.16 : 0.1), value: presentation.isPresented
    )
    .frame(
      width: size.width + Metrics.Panel.shadowInset * 2,
      height: size.height + Metrics.Panel.shadowInset * 2
    )
  }
}
