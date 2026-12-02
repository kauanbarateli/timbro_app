import SwiftUI
import TimbroKit

extension EnvironmentValues {
  /// O Vínculo com a extensão, para a linha do painel de gravação. Vazio nas telas que não o têm.
  @Entry var link: TimbroKit.Link?
}

/// A linha de vínculo do painel de gravação: "Meet vinculado · Firefox" ou "Sem extensão"
/// (especificação, seção 13). Fica na própria view para o painel só acrescentar uma linha.
struct LinkRow: View {
  @Environment(\.link) private var link

  var body: some View {
    let text = Self.text(for: link?.presence ?? .none)
    Text(text.line)
      .font(.system(size: 11))
      .foregroundStyle(text.isLinked ? Color.white : Palette.secondaryText)
      .accessibilityLabel(text.spoken)
  }

  struct Content: Equatable {
    var line: String
    var spoken: String
    var isLinked: Bool
  }

  static func text(for presence: TimbroKit.Link.Presence) -> Content {
    switch presence {
    case .none:
      return Content(line: "Sem extensão", spoken: "Sem extensão do navegador", isLinked: false)
    case .linked(let browser):
      let name = browser?.displayName ?? "navegador"
      return Content(
        line: "Meet vinculado · \(name)", spoken: "Meet vinculado pelo \(name)", isLinked: true)
    }
  }
}
