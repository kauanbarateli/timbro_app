import AppKit
import SwiftUI
import TimbroKit

/// Painel de aviso no layout da prancha 02 · Permissão de áudio (Figma 6-109): ícone de atenção,
/// texto e **Tentar novamente**. Serve à permissão do microfone, às falhas e, no ticket 08, à
/// gravação interrompida, à pasta indisponível e ao aviso de sessões apagadas: esses três não
/// existem nos quadros e seguem o layout da permissão (decisão D10).
struct NoticeScreen: View {
  struct Content {
    var title: String
    var message: String
    /// Texto do botão principal.
    var primaryTitle: String
    var showsClose: Bool
    /// Atalho para os Ajustes do Mac, quando a permissão só muda lá.
    var settingsLinkTitle: String?
    /// Segunda ação, em texto, ao lado da principal (**Descartar**, **Agora não**).
    var secondaryTitle: String?
    var messageLineLimit = 3
  }

  let content: Content
  let height: CGFloat
  let primary: Action
  var secondary: Action = {}
  let close: Action
  let openSystemSettings: Action
  @FocusState private var primaryFocused: Bool

  private static let messageFontSize: CGFloat = 11.5
  private static let messageLineSpacing: CGFloat = 3
  /// O que a tela tem além da mensagem: margens (19 + 19), título (19), vão até a mensagem (15),
  /// vão até os botões (22) e os botões.
  private static let chromeHeight: CGFloat =
    19 + 19 + 15 + 22 + PanelStyle.compact.buttonHeight + 19

  /// A altura da tela que acompanha a mensagem, para a **Gravação interrompida**: ela costuma ter
  /// duas linhas, e reservar três deixava um vão antes dos botões.
  static func height(fitting message: String, lineLimit: Int = 3) -> CGFloat {
    let text = PanelText.measure(
      message, fontSize: messageFontSize, lineSpacing: messageLineSpacing,
      width: Metrics.Panel.width - 2 * Metrics.Panel.padding, limit: lineLimit)
    return (chromeHeight + text.height).rounded(.up)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 9) {
        Image(systemName: "exclamationmark.circle")
          .font(.system(size: 15, weight: .regular))
          .foregroundStyle(.white)
          .accessibilityHidden(true)
        Text(content.title)
          .font(.system(size: 15.5))
          .foregroundStyle(.white)
          .accessibilityAddTraits(.isHeader)
      }

      Text(content.message)
        .font(.system(size: Self.messageFontSize))
        .foregroundStyle(Palette.secondaryText)
        .lineSpacing(Self.messageLineSpacing)
        .lineLimit(content.messageLineLimit)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 15)

      if let link = content.settingsLinkTitle {
        Button(action: openSystemSettings) {
          HStack(spacing: 4) {
            Text(link)
            Image(systemName: "arrow.up.right").font(.system(size: 8, weight: .semibold))
          }
        }
        .buttonStyle(LinkButtonStyle())
        .panelKeys(ringRadius: 4, openSystemSettings)
        .padding(.top, 10)
      }

      Spacer(minLength: 0)

      HStack(spacing: PanelStyle.compact.buttonSpacing) {
        Button(action: primary) {
          Text(content.primaryTitle)
        }
        .buttonStyle(PrimaryButtonStyle())
        .panelKeys(primary)
        .panelPrimaryFocus($primaryFocused)

        if let secondaryTitle = content.secondaryTitle {
          Button(action: secondary) {
            Text(secondaryTitle)
              .font(.system(size: PanelStyle.compact.buttonFontSize, weight: .medium))
              .foregroundStyle(.white)
              .padding(.horizontal, 14)
              .frame(height: PanelStyle.compact.buttonHeight)
          }
          .buttonStyle(ControlButtonStyle())
          .panelKeys(secondary)
        }

        if content.showsClose {
          Button(action: close) {
            Image(systemName: "xmark")
              .font(.system(size: 11.5, weight: .regular))
              .foregroundStyle(.white)
          }
          .buttonStyle(SquareButtonStyle())
          .panelKeys(close)
          .accessibilityLabel("Fechar")
        }
      }
      .padding(.bottom, 19)
    }
    .padding(.horizontal, Metrics.Panel.padding)
    .padding(.top, 19)
    .frame(width: Metrics.Panel.width, height: height, alignment: .topLeading)
  }
}

extension NoticeScreen.Content {
  static let microphonePermission = NoticeScreen.Content(
    title: "Permitir microfone",
    message: "Autorize o Timbro a usar o microfone para gravar a sua voz e transcrever a reunião.",
    primaryTitle: "Tentar novamente", showsClose: true,
    settingsLinkTitle: "Abrir Ajustes do Mac")

  static let meetingAudioPermission = NoticeScreen.Content(
    title: "Permitir áudio da reunião",
    message:
      "Autorize a captura do áudio do sistema para incluir as outras pessoas na transcrição.",
    primaryTitle: "Tentar novamente", showsClose: true,
    settingsLinkTitle: "Abrir Ajustes do Mac")

  /// Com o ScreenCaptureKit como método, a permissão é a de gravação de tela.
  static let screenRecordingPermission = NoticeScreen.Content(
    title: "Permitir áudio da reunião",
    message:
      "Autorize a gravação de tela e áudio do sistema para incluir as outras pessoas na transcrição.",
    primaryTitle: "Tentar novamente", showsClose: true,
    settingsLinkTitle: "Abrir Ajustes do Mac")

  static let microphoneAndMeetingAudioPermission = NoticeScreen.Content(
    title: "Permitir microfone e áudio",
    message:
      "Faltam o microfone, para a sua voz, e o áudio do sistema, para as outras pessoas da reunião.",
    primaryTitle: "Tentar novamente", showsClose: true,
    settingsLinkTitle: "Abrir Ajustes do Mac")

  /// O texto para as permissões que faltam: diz qual é.
  static func permission(missing: Set<Permission>) -> Self {
    let needsMeetingAudio = missing.contains(.systemAudio) || missing.contains(.screenRecording)
    switch (missing.contains(.microphone), needsMeetingAudio) {
    case (true, true): return .microphoneAndMeetingAudioPermission
    case (false, true):
      return missing.contains(.systemAudio) ? .meetingAudioPermission : .screenRecordingPermission
    default: return .microphonePermission
    }
  }

  /// A permissão cujo painel de Privacidade o link abre: o microfone primeiro, que é o que a
  /// gravação mais precisa.
  static func firstMissing(_ missing: Set<Permission>) -> Permission? {
    [Permission.microphone, .systemAudio, .screenRecording].first { missing.contains($0) }
  }

  /// Ao abrir o app havia uma gravação que parou no meio.
  static func interrupted(message: String) -> Self {
    NoticeScreen.Content(
      title: "Gravação interrompida", message: message,
      primaryTitle: "Processar o que foi gravado", showsClose: false, settingsLinkTitle: nil,
      secondaryTitle: "Descartar")
  }

  /// O app fechou no meio de uma **Transcrever de novo** (ticket 43): nada se perdeu.
  static func retranscriptionInterrupted(message: String) -> Self {
    NoticeScreen.Content(
      title: "Transcrição interrompida", message: message,
      primaryTitle: "Continuar", showsClose: false, settingsLinkTitle: nil,
      secondaryTitle: "Manter a anterior")
  }

  /// A pasta de destino não serve: o texto está guardado, e a pessoa escolhe onde salvar.
  static func exportPending(message: String) -> Self {
    NoticeScreen.Content(
      title: "Pasta indisponível", message: message,
      primaryTitle: "Escolher outro local", showsClose: false, settingsLinkTitle: nil,
      secondaryTitle: "Agora não")
  }

  /// A organização pelo Claude de uma reunião já fechada falhou (ticket 24). A transcrição está
  /// salva: **Entendi** deixa como está.
  static func organizationFailed(message: String) -> Self {
    NoticeScreen.Content(
      title: organizationFailedTitle, message: message,
      primaryTitle: "Tentar de novo", showsClose: false, settingsLinkTitle: nil,
      secondaryTitle: "Entendi", messageLineLimit: organizationFailedLineLimit)
  }

  static let organizationFailedTitle = "Reunião não organizada"
  /// A mensagem traz o título da reunião: com um título comprido, três linhas não bastam.
  static let organizationFailedLineLimit = 4

  /// Um aviso que só precisa ser lido.
  static func notice(title: String, message: String) -> Self {
    NoticeScreen.Content(
      title: title, message: message, primaryTitle: "Entendi", showsClose: false,
      settingsLinkTitle: nil)
  }

  static func failure(title: String, message: String, canRetry: Bool) -> Self {
    NoticeScreen.Content(
      title: title, message: message,
      primaryTitle: canRetry ? "Tentar novamente" : "Fechar", showsClose: canRetry,
      settingsLinkTitle: nil)
  }
}
