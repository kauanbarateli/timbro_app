import SwiftUI

/// Prancha 03 · Arquivo salvo (Figma 6-103).
struct SavedScreen: View {
  let fileName: String
  let folder: String
  /// Por que as vozes não foram separadas, quando não foram (ticket 09).
  var note: String?
  /// Há falante por conferir: **Revisar falantes** vira o botão principal (ticket 10).
  var canReview = false
  let actions: ControlsActions
  @FocusState private var primaryFocused: Bool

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
          .font(.system(size: 11.5))
          .foregroundStyle(Palette.secondaryText)
          .lineSpacing(2)
          .lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 10)
          .accessibilityLabel(note)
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
      width: Metrics.Status.width, height: PanelScreen.savedHeight(note: note),
      alignment: .topLeading
    )
    .environment(\.panelStyle, .roomy)
  }
}
