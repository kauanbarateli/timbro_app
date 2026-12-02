import SwiftUI

/// Glifo de ajustes do quadro: duas linhas com um botão deslizante cada (ícone "settings-2" da
/// biblioteca Lucide, recortado em 16 × 16 unidades).
nonisolated struct SlidersGlyph: Shape {
  func path(in rect: CGRect) -> Path {
    let scale = rect.width / 16
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
      // As coordenadas originais vão de 4 a 20 nos dois eixos.
      CGPoint(x: rect.minX + (x - 4) * scale, y: rect.minY + (y - 4) * scale)
    }
    var path = Path()
    path.move(to: point(20, 7))
    path.addLine(to: point(13, 7))
    path.move(to: point(11, 17))
    path.addLine(to: point(4, 17))
    path.addEllipse(
      in: CGRect(origin: point(14, 14), size: CGSize(width: 6 * scale, height: 6 * scale)))
    path.addEllipse(
      in: CGRect(origin: point(4, 4), size: CGSize(width: 6 * scale, height: 6 * scale)))
    return path
  }
}
