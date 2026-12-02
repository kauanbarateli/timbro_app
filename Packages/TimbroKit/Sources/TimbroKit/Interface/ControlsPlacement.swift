import CoreGraphics

/// Onde o painel **Gravar reunião** abre em relação ao ícone flutuante.
///
/// Coordenadas globais do AppKit (origem embaixo à esquerda). O padrão do quadro é abrir abaixo
/// do ícone, com a borda direita do painel alinhada à do ícone. Perto das bordas da tela, o painel
/// vira para o lado onde cabe.
public struct ControlsPlacement: Equatable, Sendable {
  public enum Vertical: Sendable { case below, above }
  /// Qual borda do painel fica alinhada à borda correspondente do ícone.
  public enum Horizontal: Sendable { case trailing, leading }

  public var frame: CGRect
  public var vertical: Vertical
  public var horizontal: Horizontal

  public static func resolve(
    anchor: CGRect,
    panelSize: CGSize,
    visibleFrame: CGRect,
    gap: CGFloat = 13,
    edgeInset: CGFloat = 8
  ) -> ControlsPlacement {
    let safe = visibleFrame.insetBy(dx: edgeInset, dy: edgeInset)

    var horizontal = Horizontal.trailing
    var x = anchor.maxX - panelSize.width
    if x < safe.minX {
      horizontal = .leading
      x = anchor.minX
    }
    x = clamp(x, lower: safe.minX, upper: safe.maxX - panelSize.width)

    var vertical = Vertical.below
    var y = anchor.minY - gap - panelSize.height
    if y < safe.minY {
      vertical = .above
      y = anchor.maxY + gap
    }
    y = clamp(y, lower: safe.minY, upper: safe.maxY - panelSize.height)

    return ControlsPlacement(
      frame: CGRect(origin: CGPoint(x: x, y: y), size: panelSize),
      vertical: vertical,
      horizontal: horizontal
    )
  }

  /// Evita o `ClosedRange` do Swift, que trava quando a tela é menor que o painel.
  private static func clamp(_ value: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
    max(lower, min(value, upper))
  }
}
