import SwiftUI
import TimbroKit

/// Painel de aviso no layout da prancha 02 · Permissão de áudio (Figma 6-109): ícone de atenção,
/// texto e **Tentar novamente**. Serve à permissão do microfone e às falhas.
struct NoticeScreen: View {
  struct Content {
    var title: String
    var message: String
    /// Texto do botão principal.
    var primaryTitle: String
    var showsClose: Bool
    /// Atalho para os Ajustes do Mac, quando a permissão só muda lá.
    var settingsLinkTitle: String?
  }

  let content: Content
  let height: CGFloat
  let primary: Action
  let close: Action
  let openSystemSettings: Action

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
        .font(.system(size: 11.5))
        .foregroundStyle(Palette.secondaryText)
        .lineSpacing(3)
        .lineLimit(3)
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
        .padding(.top, 10)
      }

      Spacer(minLength: 0)

      HStack(spacing: PanelStyle.compact.buttonSpacing) {
        Button(action: primary) {
          Text(content.primaryTitle)
        }
        .buttonStyle(PrimaryButtonStyle())

        if content.showsClose {
          Button(action: close) {
            Image(systemName: "xmark")
              .font(.system(size: 11.5, weight: .regular))
              .foregroundStyle(.white)
          }
          .buttonStyle(SquareButtonStyle())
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

  static func failure(title: String, message: String, canRetry: Bool) -> Self {
    NoticeScreen.Content(
      title: title, message: message,
      primaryTitle: canRetry ? "Tentar novamente" : "Fechar", showsClose: canRetry,
      settingsLinkTitle: nil)
  }
}
