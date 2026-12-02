#if DEBUG
  import AppKit
  import Foundation

  /// Ganchos de depuração dos monitores (ticket 19): trocam as áreas visíveis por uma geometria
  /// inventada e avisam o app como o macOS avisa quando um monitor é ligado ou desligado. Um agente
  /// não liga nem desliga monitores, e o ícone e o painel só dependem dessas áreas.
  ///
  /// `com.kauanbarateli.timbro.debug.screens` (userInfo `value`):
  /// - `real`: volta aos monitores de verdade;
  /// - `single`: só o monitor principal;
  /// - `two-right` e `two-left`: o principal e um igual a ele ao lado;
  /// - `small`: um monitor pequeno (1280 × 720) no canto do principal;
  /// - `x,y,w,h;x,y,w,h…`: as áreas visíveis, em coordenadas globais (origem embaixo à esquerda).
  @MainActor
  enum ScreenGeometryDebug {
    static func install() {
      DistributedNotificationCenter.default().addObserver(
        forName: .init("com.kauanbarateli.timbro.debug.screens"), object: nil, queue: .main
      ) { note in
        let value = (note.userInfo?["value"] as? String) ?? "real"
        MainActor.assumeIsolated { apply(value) }
      }
    }

    static func apply(_ value: String) {
      let base =
        NSScreen.screens.first?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
      switch value {
      case "real": ScreenGeometry.simulated = nil
      case "single": ScreenGeometry.simulated = [base]
      case "two-right": ScreenGeometry.simulated = [base, base.offsetBy(dx: base.width, dy: 0)]
      case "two-left": ScreenGeometry.simulated = [base, base.offsetBy(dx: -base.width, dy: 0)]
      case "small":
        ScreenGeometry.simulated = [
          NSRect(x: base.minX, y: base.minY, width: 1280, height: 720)
        ]
      default:
        let parsed = value.split(separator: ";").compactMap { part -> NSRect? in
          let numbers = part.split(separator: ",").compactMap { Double($0) }
          guard numbers.count == 4 else { return nil }
          return NSRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
        }
        guard !parsed.isEmpty else {
          Log.ui.error("Geometria de monitores desconhecida")
          return
        }
        ScreenGeometry.simulated = parsed
      }
      // O mesmo aviso que o macOS manda: quem acompanha os monitores reage como reagiria.
      NotificationCenter.default.post(
        name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
    }
  }
#endif
