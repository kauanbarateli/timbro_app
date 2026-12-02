import SwiftUI

/// O que o painel **Gravar reunião** ganha quando há um app de reunião escolhido (ticket 09): o
/// campo do nome da outra pessoa, para a chamada individual, e a linha que baixa o modelo de
/// separação de vozes enquanto ele falta. Com **Só o microfone**, o painel é o do quadro.
struct ControlsExtras: Equatable {
  /// A linha do modelo. Some quando o modelo está baixado.
  enum ModelRow: Equatable {
    case missing
    case installing(Double)
    case failed(String)
  }

  var showsName = false
  var model: ModelRow?

  static let none = ControlsExtras()

  var isEmpty: Bool { !showsName && model == nil }

  /// Espaço entre uma linha extra e a de cima, e a altura de cada uma.
  static let rowSpacing: CGFloat = 8
  static let nameHeight: CGFloat = Metrics.Panel.chipHeight
  static let modelHeight: CGFloat = 15

  /// Quanto o painel cresce em relação ao quadro.
  var extraHeight: CGFloat {
    (showsName ? Self.rowSpacing + Self.nameHeight : 0)
      + (model != nil ? Self.rowSpacing + Self.modelHeight : 0)
  }

  var panelHeight: CGFloat { Metrics.Panel.height + extraHeight }
}
