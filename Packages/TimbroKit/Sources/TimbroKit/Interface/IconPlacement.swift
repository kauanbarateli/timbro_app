import CoreGraphics
import Foundation

/// Decide onde o ícone flutuante aparece ao abrir o app.
///
/// As coordenadas são as globais do AppKit (origem embaixo à esquerda). Quem chama passa as
/// áreas visíveis dos monitores, sem a barra de menus e sem o Dock, para o ícone nunca cair
/// debaixo delas.
public enum IconPlacement {
  /// Margem entre o ícone e a borda da tela na posição padrão.
  public static let defaultMargin: CGFloat = 24

  /// Devolve a origem (canto inferior esquerdo) do ícone.
  ///
  /// - Sem posição salva, ou com a posição salva fora de todos os monitores (o monitor foi
  ///   desconectado), usa o canto superior direito do primeiro monitor, que é o principal.
  /// - Com a posição salva parcialmente fora do monitor, empurra o ícone para dentro dele.
  public static func resolve(
    saved: CGPoint?,
    iconSize: CGSize,
    screens: [CGRect],
    margin: CGFloat = defaultMargin
  ) -> CGPoint {
    guard let main = screens.first else { return saved ?? .zero }

    let fallback = CGPoint(
      x: main.maxX - iconSize.width - margin,
      y: main.maxY - iconSize.height - margin
    )
    guard let saved else { return fallback }

    let iconRect = CGRect(origin: saved, size: iconSize)
    let host =
      screens
      .map { (screen: $0, overlap: $0.intersection(iconRect)) }
      .filter { !$0.overlap.isNull && !$0.overlap.isEmpty }
      .max { $0.overlap.area < $1.overlap.area }?
      .screen
    guard let host else { return fallback }

    return CGPoint(
      x: min(max(saved.x, host.minX), host.maxX - iconSize.width),
      y: min(max(saved.y, host.minY), host.maxY - iconSize.height)
    )
  }
}

extension IconPlacement {
  /// Onde o ícone fica depois que os monitores mudaram: um foi ligado, desligado, trocado por
  /// outro ou reorganizado nos Ajustes do Mac.
  ///
  /// - `preferred` é a posição que a pessoa escolheu por último (a salva). Se ela voltou a cair
  ///   num monitor, o ícone vai para lá: religar o monitor devolve o ícone ao lugar que ele tinha.
  /// - Sem ela, ou com ela fora de todos os monitores, vale `current`: o ícone fica onde está,
  ///   empurrado para dentro do monitor que o cobre, ou no canto padrão do monitor principal se
  ///   nenhum o cobre.
  public static func settle(
    preferred: CGPoint?,
    current: CGPoint,
    iconSize: CGSize,
    screens: [CGRect],
    margin: CGFloat = defaultMargin
  ) -> CGPoint {
    guard !screens.isEmpty else { return current }
    if let preferred, covers(preferred, iconSize: iconSize, screens: screens) {
      return resolve(saved: preferred, iconSize: iconSize, screens: screens, margin: margin)
    }
    return resolve(saved: current, iconSize: iconSize, screens: screens, margin: margin)
  }

  private static func covers(_ origin: CGPoint, iconSize: CGSize, screens: [CGRect]) -> Bool {
    let icon = CGRect(origin: origin, size: iconSize)
    return screens.contains { !$0.intersection(icon).isNull && !$0.intersection(icon).isEmpty }
  }
}

extension CGRect {
  fileprivate var area: CGFloat { width * height }
}
