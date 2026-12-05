import SwiftUI

/// Prancha 03 · Arquivo salvo (Figma 6-103).
struct SavedScreen: View {
  let fileName: String
  let folder: String
  /// O andamento da organização pelo Claude (ticket 24), o motor que fez o texto (ticket 23) e por
  /// que as vozes não foram separadas (ticket 09), um por linha.
  var note: String?
  /// Há falante por conferir: **Revisar falantes** vira o botão principal (ticket 10).
  var canReview = false
  /// A organização pelo Claude falhou: **Tentar de novo** fica junto do motivo (ticket 24).
  var canRetryOrganization = false
  /// **Nova gravação**: começa a próxima sem perder o que o Claude está fazendo (ticket 26).
  var offersNewRecording = false
  /// **Transcrever de novo…**: o áudio ainda está no disco (ticket 43).
  var offersRetranscription = false
  let actions: ControlsActions
  @FocusState private var primaryFocused: Bool
  @Environment(\.panelKeyboard) private var keyboard

  private static let noteFontSize: CGFloat = 11.5
  private static let noteLineSpacing: CGFloat = 2
  private static let noteLineLimit = 8

  /// Quantas linhas a nota ocupa no painel, para a janela ter a altura certa.
  static func noteLines(_ note: String) -> Int {
    PanelText.measure(
      note, fontSize: noteFontSize, lineSpacing: noteLineSpacing,
      width: Metrics.Status.width - 2 * Metrics.Status.padding, limit: noteLineLimit
    ).lines
  }

  private func link(
    _ title: String, systemImage: String, _ action: @escaping Action
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 4) {
        Image(systemName: systemImage).font(.system(size: 9, weight: .semibold))
          .accessibilityHidden(true)
        Text(title)
      }
    }
    .buttonStyle(LinkButtonStyle())
    .panelKeys(ringRadius: 4, action)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 13) {
        Image(systemName: "checkmark")
          .font(.system(size: 15.5, weight: .regular))
          .foregroundStyle(.white)
          .frame(width: 18)
          .accessibilityHidden(true)
        Text("Transcrição salva")
          .font(.system(size: 17.5))
          .foregroundStyle(.white)
          .accessibilityAddTraits(.isHeader)
      }

      Text(fileName)
        .font(.system(size: 13.5))
        .foregroundStyle(.white)
        .lineLimit(1)
        .truncationMode(.middle)
        .padding(.top, 24)

      Text(folder)
        .font(.system(size: 11.5))
        .foregroundStyle(Palette.secondaryText.opacity(0.85))
        .lineLimit(1)
        .truncationMode(.head)
        .padding(.top, 8)

      if let note {
        Text(note)
          .font(.system(size: Self.noteFontSize))
          .foregroundStyle(Palette.secondaryText)
          .lineSpacing(Self.noteLineSpacing)
          .lineLimit(Self.noteLineLimit)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 10)
          .accessibilityLabel(note)
      }

      if canRetryOrganization || offersNewRecording {
        HStack(spacing: 16) {
          if canRetryOrganization {
            link("Tentar de novo", systemImage: "arrow.clockwise", actions.retryOrganization)
          }
          if offersNewRecording {
            link("Nova gravação", systemImage: "record.circle", actions.newRecording)
          }
        }
        .padding(.top, 10)
      }

      if offersRetranscription {
        link("Transcrever de novo…", systemImage: "waveform", actions.askRetranscription)
          .accessibilityHint("Escolhe outro motor para ouvir a mesma gravação")
          .padding(.top, 10)
      }

      Spacer(minLength: 0)

      HStack(spacing: PanelStyle.roomy.buttonSpacing) {
        if canReview {
          Button(action: actions.reviewSpeakers) {
            Text("Revisar falantes")
          }
          .buttonStyle(PrimaryButtonStyle())
          .panelKeys(actions.reviewSpeakers)
          .panelPrimaryFocus($primaryFocused)

          Button(action: actions.revealDestination) {
            Text("Ver destino")
          }
          .buttonStyle(SecondaryButtonStyle())
          .panelKeys(actions.revealDestination)
        } else {
          Button(action: actions.revealDestination) {
            Text("Ver destino")
          }
          .buttonStyle(PrimaryButtonStyle())
          .panelKeys(actions.revealDestination)
          .panelPrimaryFocus($primaryFocused)
        }

        Button(action: actions.dismiss) {
          Image(systemName: "xmark")
            .font(.system(size: 11.5, weight: .regular))
            .foregroundStyle(.white)
        }
        .buttonStyle(SquareButtonStyle())
        .panelKeys(actions.dismiss)
        .accessibilityLabel("Fechar")
      }
      .padding(.bottom, 21)
    }
    .padding(.horizontal, Metrics.Status.padding)
    .padding(.top, 18)
    .frame(
      width: Metrics.Status.width,
      height: PanelScreen.savedHeight(
        note: note,
        linkRows: PanelScreen.savedLinkRows(
          hasOrganizationLinks: canRetryOrganization || offersNewRecording,
          offersRetranscription: offersRetranscription)),
      alignment: .topLeading
    )
    .environment(\.panelStyle, .roomy)
    // **Tentar de novo** some quando a organização recomeça: com o teclado no painel, o foco volta
    // ao botão principal.
    .onChange(of: canRetryOrganization) { _, offered in
      if !offered, keyboard.isActive { primaryFocused = true }
    }
  }
}
