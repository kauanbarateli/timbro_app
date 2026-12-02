import SwiftUI

/// Prancha 03 · Arquivo salvo (Figma 6-103).
struct SavedScreen: View {
  let fileName: String
  let folder: String
  let actions: ControlsActions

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

      Spacer(minLength: 0)

      HStack(spacing: PanelStyle.roomy.buttonSpacing) {
        Button(action: actions.revealDestination) {
          Text("Ver destino")
        }
        .buttonStyle(PrimaryButtonStyle())

        Button(action: actions.dismiss) {
          Image(systemName: "xmark")
            .font(.system(size: 11.5, weight: .regular))
            .foregroundStyle(.white)
        }
        .buttonStyle(SquareButtonStyle())
        .accessibilityLabel("Fechar")
      }
      .padding(.bottom, 21)
    }
    .padding(.horizontal, Metrics.Status.padding)
    .padding(.top, 18)
    .frame(width: Metrics.Status.width, height: 182, alignment: .topLeading)
    .environment(\.panelStyle, .roomy)
  }
}
