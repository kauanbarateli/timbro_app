import SwiftUI

/// Cores e medidas da janela de Configurações, na linguagem do painel: fundo grafite, cartões um
/// tom acima e a mesma tinta de texto. As pranchas 04 a 07 do Figma não estavam ao alcance de quem
/// escreveu esta janela, então ela segue o painel e se confere por captura (decisão D10).
enum SettingsStyle {
  static let windowSize = CGSize(width: 640, height: 620)
  static let tabStripHeight: CGFloat = 56
  static let contentPadding: CGFloat = 28

  static let card = Color(hex: 0x1B1B1B)
  static let cardStroke = Color(hex: 0x2A2A2A)
  static let previewText = Color(hex: 0xD6D6D6)

  static let good = Color(hex: 0x4CC38A)
  static let warning = Color(hex: 0xE5A64A)
  static let bad = Color(hex: 0xE5655A)
  static let neutral = Color(hex: 0x6B6B6B)
}

/// Um grupo da janela: título, uma linha de explicação e o conteúdo.
struct SettingsSection<Content: View>: View {
  var title: String
  var detail: String?
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.white)
        if let detail {
          Text(detail)
            .font(.system(size: 11.5))
            .foregroundStyle(Palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      content
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct SettingsCard<Content: View>: View {
  var padding: CGFloat = 14
  @ViewBuilder var content: Content

  var body: some View {
    content
      .padding(padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(SettingsStyle.card, in: .rect(cornerRadius: 10))
      .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(SettingsStyle.cardStroke) }
  }
}

/// Botão da janela. O principal é branco, como **Iniciar gravação**; o outro, um tom acima do fundo.
struct SettingsButtonStyle: ButtonStyle {
  enum Kind { case primary, secondary }
  var kind: Kind = .secondary

  @Environment(\.isEnabled) private var isEnabled
  @State private var isHovering = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 12, weight: .medium))
      .foregroundStyle(kind == .primary ? Palette.primaryButtonText : Color.white)
      .padding(.horizontal, 14)
      .frame(height: 28)
      .background(
        fill(pressed: configuration.isPressed), in: .rect(cornerRadius: Metrics.Panel.controlRadius)
      )
      .opacity(isEnabled ? 1 : 0.4)
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
      .onHover { isHovering = $0 }
  }

  private func fill(pressed: Bool) -> Color {
    switch kind {
    case .primary: isHovering || pressed ? Palette.primaryButtonHover : Palette.primaryButton
    case .secondary: isHovering || pressed ? Palette.controlHover : Palette.control
    }
  }
}

struct SettingsButton: View {
  var title: String
  var kind: SettingsButtonStyle.Kind = .secondary
  var action: () -> Void

  var body: some View {
    Button(title, action: action).buttonStyle(SettingsButtonStyle(kind: kind))
  }
}

/// A pílula de estado: "Ativo", "Em breve".
struct SettingsPill: View {
  var text: String
  var tint: Color = Palette.secondaryText

  var body: some View {
    Text(text)
      .font(.system(size: 10.5, weight: .medium))
      .foregroundStyle(tint)
      .padding(.horizontal, 8)
      .frame(height: 19)
      .background(Palette.control, in: .capsule)
  }
}

/// Uma linha "rótulo à esquerda, valor à direita" com a bolinha de estado.
struct StatusRow: View {
  var label: String
  var value: String
  var tint: Color

  var body: some View {
    HStack(spacing: 8) {
      Text(label)
        .font(.system(size: 12))
        .foregroundStyle(Palette.secondaryText)
        .frame(width: 64, alignment: .leading)
      Circle().fill(tint).frame(width: 7, height: 7).accessibilityHidden(true)
      Text(value)
        .font(.system(size: 12.5))
        .foregroundStyle(.white)
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .combine)
  }
}

/// O campo de texto de uma linha, no tom dos chips do painel.
struct SettingsTextField: View {
  /// O nome do campo para o VoiceOver: o `prompt` some quando há texto, e o título da seção não é
  /// o rótulo do campo.
  var label: String
  var placeholder: String
  @Binding var text: String

  var body: some View {
    TextField(label, text: $text, prompt: Text(placeholder).foregroundStyle(Palette.secondaryText))
      .textFieldStyle(.plain)
      .font(.system(size: 12.5))
      .foregroundStyle(.white)
      .padding(.horizontal, 10)
      .frame(height: 30)
      .background(Palette.control, in: .rect(cornerRadius: Metrics.Panel.controlRadius))
      .accessibilityLabel(label)
  }
}

/// Uma linha com título, explicação e o interruptor à direita.
struct SettingsToggleRow: View {
  var title: String
  var detail: String
  @Binding var isOn: Bool

  var body: some View {
    HStack(alignment: .center, spacing: 16) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.system(size: 12.5, weight: .medium))
          .foregroundStyle(.white)
        Text(detail)
          .font(.system(size: 11.5))
          .foregroundStyle(Palette.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
      Toggle(title, isOn: $isOn)
        .labelsHidden()
        .toggleStyle(.switch)
        .tint(SettingsStyle.good)
    }
  }
}
