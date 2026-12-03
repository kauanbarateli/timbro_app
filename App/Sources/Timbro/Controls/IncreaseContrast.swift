import AppKit
import SwiftUI

/// **Aumentar Contraste** do macOS (Ajustes do Sistema › Acessibilidade › Tela), lido do sistema e
/// acompanhado ao vivo. Em desenvolvimento, `TIMBRO_INCREASE_CONTRAST=1` simula a opção ligada, que
/// um agente não liga sem a permissão de acessibilidade.
@Observable
final class IncreaseContrast {
  static let shared = IncreaseContrast()

  private(set) var isOn = IncreaseContrast.current

  private init() {
    // Vive enquanto o app viver: o observador não precisa ser removido.
    _ = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil,
      queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.isOn = IncreaseContrast.current }
    }
  }

  private static var current: Bool {
    #if DEBUG
      if ProcessInfo.processInfo.environment["TIMBRO_INCREASE_CONTRAST"] == "1" { return true }
    #endif
    return NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
  }
}

private struct ContrastBorder: ViewModifier {
  var radius: CGFloat
  var isWanted: Bool

  func body(content: Content) -> some View {
    content.overlay {
      if isWanted && IncreaseContrast.shared.isOn {
        RoundedRectangle(cornerRadius: radius)
          .strokeBorder(Palette.contrastBorder, lineWidth: 1)
          .allowsHitTesting(false)
      }
    }
  }
}

extension View {
  /// Com **Aumentar Contraste**, contorna um controle cinza com 1 pt: o fundo dele fica a 1,15:1 do
  /// painel, e o contorno passa dos 3:1 que o WCAG 1.4.11 pede (também na janela de Configurações,
  /// clara ou escura). `isWanted` é falso quando o controle já se destaca sem o contorno ou, na
  /// revisão, está sem fundo.
  func contrastBorder(radius: CGFloat, isWanted: Bool = true) -> some View {
    modifier(ContrastBorder(radius: radius, isWanted: isWanted))
  }
}
