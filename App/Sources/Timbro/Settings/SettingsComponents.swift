import AppKit
import SwiftUI

/// Medidas e cores da janela de Configurações. Ela usa as cores, os materiais e a aparência do
/// macOS (ticket 35); o que sobra de próprio é pouco.
enum SettingsStyle {
  static let defaultSize = CGSize(width: 780, height: 620)
  static let minimumSize = CGSize(width: 700, height: 460)
  /// Mais larga que isto, as linhas ficam longas demais para ler.
  static let maximumWidth: CGFloat = 960
  static let sidebarWidth: CGFloat = 200

  static let good = Color(nsColor: .systemGreen)
  static let warning = Color(nsColor: .systemOrange)
  static let bad = Color(nsColor: .systemRed)
  static let neutral = Color(nsColor: .tertiaryLabelColor)
  /// Texto de aviso: o laranja puro tem pouco contraste sobre o branco.
  static let warningText = Color.adaptive(light: 0x8A5700, dark: 0xFFB454)
  static let errorText = Color.adaptive(light: 0xB3261E, dark: 0xFF7A70)
}

extension Color {
  /// Uma cor com um valor para a aparência clara e outro para a escura, resolvida na hora de
  /// desenhar: a janela troca de tema sem ser recriada.
  nonisolated static func adaptive(light: UInt32, dark: UInt32) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let hex = isDark ? dark : light
        return NSColor(
          srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
          blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
      })
  }
}

/// O texto de exemplo de um campo vazio, apagado o bastante para não passar por valor preenchido.
enum SettingsPrompt {
  static func text(_ value: String) -> Text {
    Text(value).foregroundStyle(.tertiary)
  }
}

extension View {
  /// Um campo de texto com contorno, à direita da linha: o exemplo dentro dele não passa por valor
  /// preenchido.
  func settingsField(width: CGFloat) -> some View {
    labelsHidden()
      .textFieldStyle(.roundedBorder)
      // O exemplo começa à esquerda; o que se digita, também.
      .multilineTextAlignment(.leading)
      .frame(width: width)
  }
}

/// Um interruptor com título e explicação, como nos Ajustes do Sistema.
struct SettingsToggle: View {
  var title: String
  var detail: String
  @Binding var isOn: Bool

  var body: some View {
    Toggle(isOn: $isOn) {
      Text(title)
      Text(detail)
    }
    .accessibilityLabel(title)
    .accessibilityHint(detail)
  }
}

/// "Rótulo à esquerda, bolinha e valor à direita". A cor acompanha o texto, nunca o substitui.
struct StatusValue: View {
  var label: String
  var value: String
  var tint: Color

  var body: some View {
    LabeledContent(label) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Circle().fill(tint).frame(width: 7, height: 7).accessibilityHidden(true)
        Text(value)
          .multilineTextAlignment(.trailing)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .accessibilityElement(children: .combine)
  }
}

/// Um texto secundário: a explicação de um grupo ou de um campo.
struct SettingsNote: View {
  enum Kind { case plain, warning, error, success }

  var text: String
  var kind: Kind = .plain

  var body: some View {
    Text(text)
      .font(.callout)
      .foregroundStyle(color)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var color: Color {
    switch kind {
    case .plain: .secondary
    case .warning: SettingsStyle.warningText
    case .error: SettingsStyle.errorText
    case .success: .primary
    }
  }
}

/// Uma linha inteira de uma escolha de um só: o círculo, o nome e a explicação, como um botão de
/// opção do macOS. À direita, o que a escolha ainda pede (baixar, por exemplo).
struct ChoiceRow<Trailing: View>: View {
  var title: String
  var detail: String
  var isSelected: Bool
  var isSelectable: Bool
  var unavailableHint: String?
  var choose: () -> Void
  @ViewBuilder var trailing: Trailing

  init(
    title: String, detail: String, isSelected: Bool, isSelectable: Bool = true,
    unavailableHint: String? = nil, choose: @escaping () -> Void,
    @ViewBuilder trailing: () -> Trailing = { EmptyView() }
  ) {
    self.title = title
    self.detail = detail
    self.isSelected = isSelected
    self.isSelectable = isSelectable
    self.unavailableHint = unavailableHint
    self.choose = choose
    self.trailing = trailing()
  }

  var body: some View {
    HStack(alignment: .center, spacing: 12) {
      Button(action: choose) {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            // Sem o modelo, só o círculo esmaece: a explicação continua legível.
            .opacity(isSelectable ? 1 : 0.45)
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(.primary)
            Text(detail)
              .font(.callout)
              .foregroundStyle(.secondary)
              .fixedSize(horizontal: false, vertical: true)
          }
          Spacer(minLength: 0)
        }
        .contentShape(.rect)
      }
      .buttonStyle(RowButtonStyle())
      .disabled(!isSelectable)
      .accessibilityLabel(title)
      .accessibilityHint(isSelectable ? detail : (unavailableHint ?? detail))
      .accessibilityAddTraits(isSelected ? .isSelected : [])
      trailing
    }
  }
}

/// Uma linha inteira clicável, como `.plain`, mas sem esmaecer o texto quando desligada: quem
/// esmaece é o que a linha marcar, e a explicação continua legível nos dois temas.
struct RowButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
  }
}

/// Os filhos lado a lado, passando para a linha de baixo quando não cabem.
nonisolated struct WrappingRow: Layout {
  var spacing: CGFloat = 8

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    arrange(subviews, width: proposal.width ?? .infinity).size
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    for (subview, origin) in zip(subviews, arrange(subviews, width: bounds.width).origins) {
      subview.place(
        at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
    }
  }

  private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, origins: [CGPoint]) {
    var origins: [CGPoint] = []
    var next = CGPoint.zero
    var lineHeight: CGFloat = 0
    var widest: CGFloat = 0
    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if next.x > 0, next.x + size.width > width {
        next = CGPoint(x: 0, y: next.y + lineHeight + spacing)
        lineHeight = 0
      }
      origins.append(next)
      widest = max(widest, next.x + size.width)
      lineHeight = max(lineHeight, size.height)
      next.x += size.width + spacing
    }
    return (CGSize(width: widest, height: next.y + lineHeight), origins)
  }
}
