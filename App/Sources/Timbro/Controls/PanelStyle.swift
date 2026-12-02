import SwiftUI

/// As medidas de uma família de painéis. As pranchas 02 e 03 foram desenhadas em escalas
/// diferentes (o painel mede 317 pt numa e 346 pt na outra), e cada tela segue a sua.
nonisolated struct PanelStyle: Sendable {
  var buttonHeight: CGFloat
  /// Lado do botão quadrado ao lado do principal.
  var controlSide: CGFloat
  var controlRadius: CGFloat
  var buttonSpacing: CGFloat
  var buttonFontSize: CGFloat

  /// Prancha 02: Controles rápidos e Permissão de áudio.
  static let compact = PanelStyle(
    buttonHeight: 34, controlSide: 34, controlRadius: 8, buttonSpacing: 10, buttonFontSize: 12)
  /// Prancha 03: Gravando, Preparando e Arquivo salvo.
  static let roomy = PanelStyle(
    buttonHeight: 37, controlSide: 38, controlRadius: 9, buttonSpacing: 10.5, buttonFontSize: 13)
}

private struct PanelStyleKey: EnvironmentKey {
  nonisolated static let defaultValue = PanelStyle.compact
}

extension EnvironmentValues {
  var panelStyle: PanelStyle {
    get { self[PanelStyleKey.self] }
    set { self[PanelStyleKey.self] = newValue }
  }
}

private struct OffscreenRenderKey: EnvironmentKey {
  nonisolated static let defaultValue = false
}

extension EnvironmentValues {
  /// Verdadeiro nas imagens de verificação. O `ImageRenderer` não desenha controles do AppKit,
  /// como o menu do chip **Microfone**, então a imagem usa um chip comum no lugar.
  var isOffscreenRender: Bool {
    get { self[OffscreenRenderKey.self] }
    set { self[OffscreenRenderKey.self] = newValue }
  }
}
