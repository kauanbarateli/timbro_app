import AppKit
import SwiftUI

/// Cores e medidas da janela de Configurações. A janela segue a aparência do macOS (decisão do
/// Kauan, 02/12): o corpo tem um valor claro, medido nas pranchas 04 a 07 exportadas, e um escuro,
/// na linguagem do painel. A faixa de abas e as prévias são escuras nos dois, como nas pranchas
/// 04 e 06. As pranchas não foram comparadas no Figma, então a janela se confere por captura
/// (decisão D10).
enum SettingsStyle {
  static let windowSize = CGSize(width: 640, height: 620)
  static let tabStripHeight: CGFloat = 68
  /// As abas ficam numa linha abaixo dos botões do semáforo, como nas pranchas: cinco delas na
  /// mesma linha encostariam neles.
  static let tabStripTopInset: CGFloat = 22
  static let contentPadding: CGFloat = 28

  // MARK: Corpo, claro ou escuro

  static let background = Color.adaptive(light: 0xFDFDFD, dark: 0x151515)
  /// Texto principal e o que mais pede o contraste dele: marcas de seleção e progresso.
  static let ink = Color.adaptive(light: 0x1B1B1B, dark: 0xFFFFFF)
  static let secondaryText = Color.adaptive(light: 0x6B6B6B, dark: 0xA6A6A6)
  static let hairline = Color.adaptive(light: 0xEBEBEB, dark: 0x242424)
  static let card = Color.adaptive(light: 0xFFFFFF, dark: 0x1B1B1B)
  static let cardStroke = Color.adaptive(light: 0xE6E6E6, dark: 0x2A2A2A)
  /// Botão secundário e campos. No claro são brancos com borda; no escuro, um tom acima do fundo.
  static let control = Color.adaptive(light: 0xFFFFFF, dark: 0x222222)
  static let controlHover = Color.adaptive(light: 0xF4F4F4, dark: 0x2C2C2C)
  static let controlStroke = Color.adaptive(light: 0xE2E2E2, dark: 0x222222)
  /// O cartão marcado ou sob o ponteiro, e o fundo das pílulas de estado.
  static let highlight = Color.adaptive(light: 0xF4F4F4, dark: 0x222222)
  static let selectionStroke = Color.adaptive(light: 0x1B1B1B, dark: 0xDCDCDC)
  static let primaryButton = Color.adaptive(light: 0x222222, dark: 0xFFFFFF)
  static let primaryButtonHover = Color.adaptive(light: 0x3A3A3A, dark: 0xEDEDED)
  static let primaryButtonText = Color.adaptive(light: 0xFFFFFF, dark: 0x151515)
  /// O interruptor ligado: grafite no claro (prancha 06), verde no escuro.
  static let switchTint = Color.adaptive(light: 0x1B1B1B, dark: 0x4CC38A)
  static let good = Color.adaptive(light: 0x17744A, dark: 0x4CC38A)
  static let warning = Color.adaptive(light: 0x8A5700, dark: 0xE5A64A)
  static let bad = Color.adaptive(light: 0xB3362A, dark: 0xE5655A)
  static let neutral = Color.adaptive(light: 0x8C8C8C, dark: 0x6B6B6B)

  // MARK: Escuros nos dois temas

  /// A faixa de abas (pranchas 04 a 07).
  static let header = Color.adaptive(light: 0x1B1B1B, dark: 0x151515)
  static let previewText = Color(hex: 0xD6D6D6)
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

extension View {
  /// Uma superfície que é escura nos dois temas (a faixa de abas e as prévias): as cores de
  /// `SettingsStyle` dentro dela resolvem para o valor escuro.
  func settingsDarkSurface() -> some View { environment(\.colorScheme, .dark) }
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
          .foregroundStyle(SettingsStyle.ink)
        if let detail {
          Text(detail)
            .font(.system(size: 11.5))
            .foregroundStyle(SettingsStyle.secondaryText)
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
      .contrastBorder(radius: 10)
  }
}

/// Uma linha inteira clicável, como `.plain`, mas sem esmaecer o texto quando desligada: quem
/// esmaece é o que a linha marcar, e a explicação continua legível nos dois temas.
struct SettingsRowButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
  }
}

/// Botão da janela. O principal tem a tinta da janela (grafite no claro, branco no escuro, como
/// **Iniciar gravação**); o outro é um controle de fundo.
struct SettingsButtonStyle: ButtonStyle {
  enum Kind { case primary, secondary }
  var kind: Kind = .secondary

  @Environment(\.isEnabled) private var isEnabled
  @State private var isHovering = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 12, weight: .medium))
      .foregroundStyle(kind == .primary ? SettingsStyle.primaryButtonText : SettingsStyle.ink)
      .padding(.horizontal, 14)
      .frame(height: 28)
      .background(
        fill(pressed: configuration.isPressed), in: .rect(cornerRadius: Metrics.Panel.controlRadius)
      )
      .overlay {
        if kind == .secondary {
          RoundedRectangle(cornerRadius: Metrics.Panel.controlRadius)
            .strokeBorder(SettingsStyle.controlStroke)
        }
      }
      // O principal já se destaca pelo fundo; o outro é quase da cor da janela.
      .contrastBorder(radius: Metrics.Panel.controlRadius, isWanted: kind == .secondary)
      .opacity(isEnabled ? 1 : 0.4)
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
      .onHover { isHovering = $0 }
  }

  private func fill(pressed: Bool) -> Color {
    switch kind {
    case .primary:
      isHovering || pressed ? SettingsStyle.primaryButtonHover : SettingsStyle.primaryButton
    case .secondary: isHovering || pressed ? SettingsStyle.controlHover : SettingsStyle.control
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

/// A pílula de estado: "Ativo", "Em Arquivos".
struct SettingsPill: View {
  var text: String
  var tint: Color = SettingsStyle.secondaryText

  var body: some View {
    Text(text)
      .font(.system(size: 10.5, weight: .medium))
      .foregroundStyle(tint)
      .padding(.horizontal, 8)
      .frame(height: 19)
      .background(SettingsStyle.highlight, in: .capsule)
  }
}

/// Uma linha "rótulo à esquerda, valor à direita" com a bolinha de estado.
struct StatusRow: View {
  var label: String
  var value: String
  var tint: Color
  var labelWidth: CGFloat = 64

  var body: some View {
    HStack(spacing: 8) {
      Text(label)
        .font(.system(size: 12))
        .foregroundStyle(SettingsStyle.secondaryText)
        .frame(width: labelWidth, alignment: .leading)
      Circle().fill(tint).frame(width: 7, height: 7).accessibilityHidden(true)
      Text(value)
        .font(.system(size: 12.5))
        .foregroundStyle(SettingsStyle.ink)
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .combine)
  }
}

/// O campo de texto de uma linha.
struct SettingsTextField: View {
  /// O nome do campo para o VoiceOver: o `prompt` some quando há texto, e o título da seção não é
  /// o rótulo do campo.
  var label: String
  var placeholder: String
  @Binding var text: String

  var body: some View {
    TextField(
      label, text: $text, prompt: Text(placeholder).foregroundStyle(SettingsStyle.secondaryText)
    )
    .textFieldStyle(.plain)
    .font(.system(size: 12.5))
    .foregroundStyle(SettingsStyle.ink)
    .padding(.horizontal, 10)
    .frame(height: 30)
    .settingsField()
    .accessibilityLabel(label)
  }
}

extension View {
  /// O fundo e a borda de um campo de texto.
  func settingsField() -> some View {
    background(SettingsStyle.control, in: .rect(cornerRadius: Metrics.Panel.controlRadius))
      .overlay {
        RoundedRectangle(cornerRadius: Metrics.Panel.controlRadius)
          .strokeBorder(SettingsStyle.controlStroke)
          .allowsHitTesting(false)
      }
      .contrastBorder(radius: Metrics.Panel.controlRadius)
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
          .foregroundStyle(SettingsStyle.ink)
        Text(detail)
          .font(.system(size: 11.5))
          .foregroundStyle(SettingsStyle.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
      Toggle(title, isOn: $isOn)
        .labelsHidden()
        .toggleStyle(.switch)
        .tint(SettingsStyle.switchTint)
    }
  }
}
