import CoreGraphics
import Foundation

/// Os formatos do ícone flutuante (especificação, seção 13; pranchas 04 e 05). **Redondo**,
/// **Pílula** e **Quadrado** são as formas clássicas, com a onda sonora. **Orbe** e **Timbro** são
/// os ícones animados. A escolha vive em `Preferences.iconStyle`.
public enum IconStyle: String, CaseIterable, Codable, Sendable, Identifiable {
  case round, pill, square, orb, timbro

  public var id: String { rawValue }

  /// O formato de antes de a pessoa escolher.
  public static let `default` = IconStyle.round

  /// As formas clássicas, na ordem da prancha 04.
  public static let classics: [IconStyle] = [.round, .pill, .square]
  /// Os ícones animados, na ordem da prancha 05.
  public static let animated: [IconStyle] = [.orb, .timbro]

  /// O nome que a janela e o VoiceOver dizem.
  public var title: String {
    switch self {
    case .round: "Redondo"
    case .pill: "Pílula"
    case .square: "Quadrado"
    case .orb: "Orbe"
    case .timbro: "Timbro"
    }
  }

  /// Orbe e Timbro têm prévia de repouso e de gravação (**Simular gravação**, **Ver repouso**).
  public var isAnimated: Bool { Self.animated.contains(self) }

  /// A frase da prancha que descreve o formato.
  public var summary: String {
    switch self {
    case .round: "A forma compacta apresenta a onda sonora no centro."
    case .pill: "A versão horizontal inclui o nome Timbro ao lado da onda."
    case .square: "A forma quadrada mantém o símbolo da onda e os cantos suaves."
    case .orb: "O orbe monocromático permanece recolhido no canto da janela."
    case .timbro: "O balão mantém os dois traços da marca e abre os controles ao ser aplicado."
    }
  }

  // MARK: Geometria

  /// O tamanho do corpo do ícone, sem a margem da sombra, em pontos. As formas medidas nas
  /// pranchas 04 e 05: o Redondo tem 46 pt de diâmetro, a Pílula é mais larga por causa do nome e o
  /// Orbe e o Timbro cabem no mesmo quadrado de 46 pt.
  public var bodySize: CGSize {
    switch self {
    case .pill: CGSize(width: 78, height: 42)
    case .round, .square, .orb, .timbro: CGSize(width: 46, height: 46)
    }
  }

  /// O raio dos cantos da forma que recebe o clique. A Pílula e as formas redondas usam a metade do
  /// lado menor.
  public var cornerRadius: CGFloat {
    switch self {
    case .square: 13
    case .timbro: 12
    case .round, .orb, .pill: min(bodySize.width, bodySize.height) / 2
    }
  }

  /// O ponto, medido do centro do ícone, cai dentro da forma que responde ao clique? A margem da
  /// sombra e os cantos de fora da forma deixam o clique passar para a janela de baixo.
  public func contains(_ point: CGPoint) -> Bool {
    let halfWidth = bodySize.width / 2
    let halfHeight = bodySize.height / 2
    let x = abs(point.x)
    let y = abs(point.y)
    guard x <= halfWidth, y <= halfHeight else { return false }
    // Só o canto arredondado corta o retângulo: o centro do arco fica a `raio` das bordas.
    let radius = cornerRadius
    let dx = x - (halfWidth - radius)
    let dy = y - (halfHeight - radius)
    guard dx > 0, dy > 0 else { return true }
    return dx * dx + dy * dy <= radius * radius
  }
}
