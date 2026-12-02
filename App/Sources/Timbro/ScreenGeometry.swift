import AppKit

/// As áreas visíveis dos monitores (sem a barra de menus nem o Dock), de onde o ícone e o painel
/// tiram o lugar em que cabem. Fica num ponto só para a verificação em desenvolvimento poder
/// trocar os monitores por uma geometria inventada (`ScreenGeometryDebug`), já que um agente não
/// liga nem desliga um monitor.
@MainActor
enum ScreenGeometry {
  #if DEBUG
    /// A geometria simulada, no lugar da dos monitores de verdade. `nil` usa os de verdade.
    static var simulated: [NSRect]?
  #endif

  static var visibleFrames: [NSRect] {
    #if DEBUG
      if let simulated { return simulated }
    #endif
    return NSScreen.screens.map(\.visibleFrame)
  }

  /// A área visível do monitor que mais cobre `rect`; sem nenhum que o cubra, a do primeiro.
  static func visibleFrame(containing rect: NSRect) -> NSRect {
    let frames = visibleFrames
    let best = frames.max { $0.intersection(rect).area < $1.intersection(rect).area }
    return best ?? NSScreen.main?.visibleFrame ?? .zero
  }
}

extension NSRect {
  fileprivate var area: CGFloat { isNull ? 0 : width * height }
}
