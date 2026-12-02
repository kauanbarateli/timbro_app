import SwiftUI

/// Botão cinza de largura inteira, ao lado do principal: **Ver destino** quando **Revisar
/// falantes** é o principal, e **Sair sem revisar** na janela de revisão.
struct SecondaryButtonStyle: ButtonStyle {
  @Environment(\.panelStyle) private var style

  func makeBody(configuration: Configuration) -> some View {
    ControlSurface(
      isPressed: configuration.isPressed,
      content: configuration.label
        .font(.system(size: style.buttonFontSize, weight: .medium))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: style.buttonHeight)
    )
  }
}
