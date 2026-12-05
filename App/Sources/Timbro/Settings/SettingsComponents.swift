import AppKit
import SwiftUI

/// Cores e medidas da janela de Configurações (ticket 35, decisão do Kauan de 04/12). A barra
/// lateral é a do macOS; o conteúdo leva a identidade das pranchas 04 a 07: monocromático, quase
/// preto sobre quase branco, com os cinzas do texto secundário e sem cor de destaque. A janela segue
/// a aparência do macOS (decisão de 02/12), e o escuro é a mesma linguagem invertida. Os cartões de
/// prévia são escuros nos dois temas. Com **Aumentar Contraste**, o macOS troca a aparência da
/// janela pela de alto contraste, e as cores têm um terceiro e um quarto valor para ela.
enum SettingsStyle {
  static let defaultSize = CGSize(width: 920, height: 660)
  static let minimumSize = CGSize(width: 780, height: 500)
  /// Mais larga que isto, as linhas ficam longas demais para ler.
  static let maximumWidth: CGFloat = 1040
  static let sidebarWidth: CGFloat = 200

  static let pagePadding: CGFloat = 28
  /// O espaço entre os blocos de uma seção.
  static let blockSpacing: CGFloat = 22
  static let columnGap: CGFloat = 24
  static let cardWidth: CGFloat = 232
  static let controlRadius: CGFloat = 8
  static let choiceRadius: CGFloat = 10
  static let cardRadius: CGFloat = 14
  static let fieldHeight: CGFloat = 34

  // MARK: Corpo

  static let page = Color.settings(light: 0xFCFCFC, dark: 0x161616)
  static let ink = Color.settings(light: 0x151515, dark: 0xF5F5F5)
  static let secondaryText = Color.settings(
    light: 0x5F5F5F, dark: 0xA8A8A8, highLight: 0x333333, highDark: 0xD4D4D4)
  /// O exemplo de um campo vazio: 4,6:1 sobre o campo claro e 5,2:1 sobre o escuro.
  static let placeholder = Color.settings(
    light: 0x757575, dark: 0x8F8F8F, highLight: 0x555555, highDark: 0xB0B0B0)
  static let hairline = Color.settings(
    light: 0xE9E9E9, dark: 0x2B2B2B, highLight: 0x8A8A8A, highDark: 0x8A8A8A)
  /// O fundo de campos, cartões de escolha e botões secundários.
  static let field = Color.settings(light: 0xFFFFFF, dark: 0x1D1D1D)
  static let stroke = Color.settings(
    light: 0xE0E0E0, dark: 0x333333, highLight: 0x8A8A8A, highDark: 0x8A8A8A)
  /// O cartão escolhido e o controle sob o ponteiro.
  static let selected = Color.settings(light: 0xF1F1F1, dark: 0x262626)
  static let selectionStroke = Color.settings(light: 0x151515, dark: 0xDCDCDC)
  /// O trilho do controle segmentado e o bloco da opção escolhida (prancha 07).
  static let track = Color.settings(light: 0xEFEFEF, dark: 0x242424)
  static let thumb = Color.settings(light: 0xFFFFFF, dark: 0x474747)
  static let primary = Color.settings(light: 0x151515, dark: 0xF5F5F5)
  static let primaryHover = Color.settings(light: 0x333333, dark: 0xDADADA)
  static let primaryText = Color.settings(light: 0xFFFFFF, dark: 0x151515)
  /// O interruptor ligado: preto no claro (prancha 06); no escuro, um cinza em que o botão branco
  /// ainda aparece.
  static let switchTint = Color.settings(light: 0x151515, dark: 0x8E8E8E)

  // MARK: Estados

  static let warning = Color(nsColor: .systemOrange)
  static let bad = Color(nsColor: .systemRed)
  /// Texto de aviso: o laranja puro tem pouco contraste sobre o branco.
  static let warningText = Color.settings(light: 0x8A5700, dark: 0xFFB454)
  static let errorText = Color.settings(light: 0xB3261E, dark: 0xFF7A70)

  // MARK: Cartão de prévia, escuro nos dois temas

  static let card = Color.settings(light: 0x161616, dark: 0x1F1F1F)
  static let cardStroke = Color.settings(
    light: 0x161616, dark: 0x2E2E2E, highLight: 0x8A8A8A, highDark: 0x8A8A8A)
  static let cardText = Color(hex: 0xF2F2F2)
  static let cardSecondaryText = Color(hex: 0xA8A8A8)
  static let cardHairline = Color(hex: 0x303030)
  static let cardControl = Color(hex: 0x272727)
  static let cardControlHover = Color(hex: 0x333333)
  static let cardSelectedSegment = Color(hex: 0x5C5C5C)
}

extension Color {
  /// Uma cor com um valor para cada aparência, resolvida na hora de desenhar: a janela troca de tema
  /// sem ser recriada. Sem os valores de alto contraste, valem os comuns.
  nonisolated static func settings(
    light: UInt32, dark: UInt32, highLight: UInt32? = nil, highDark: UInt32? = nil
  ) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        let names: [NSAppearance.Name] = [
          .aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
        ]
        let hex: UInt32 =
          switch appearance.bestMatch(from: names) {
          case .darkAqua: dark
          case .accessibilityHighContrastAqua: highLight ?? light
          case .accessibilityHighContrastDarkAqua: highDark ?? dark
          default: light
          }
        return NSColor(
          srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
          blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
      })
  }
}

// MARK: - Página

/// Uma seção da janela: o título grande, a linha que diz para que ela serve e os blocos. Com
/// `card`, o cartão de prévia fica à direita, alinhado ao título, como nas pranchas.
struct SettingsPage<Content: View, Card: View>: View {
  private let pane: SettingsPane
  private let subtitle: String
  private let content: Content
  private let card: Card?

  init(
    _ pane: SettingsPane, subtitle: String, @ViewBuilder content: () -> Content,
    @ViewBuilder card: () -> Card
  ) {
    self.pane = pane
    self.subtitle = subtitle
    self.content = content()
    self.card = card()
  }

  var body: some View {
    ScrollView {
      HStack(alignment: .top, spacing: SettingsStyle.columnGap) {
        VStack(alignment: .leading, spacing: SettingsStyle.blockSpacing) {
          header
          content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // O VoiceOver lê a coluna inteira antes do cartão, em vez de intercalar as duas pela altura.
        .accessibilityElement(children: .contain)
        .accessibilitySortPriority(1)
        if let card {
          card
            .frame(width: SettingsStyle.cardWidth)
            .accessibilityElement(children: .contain)
        }
      }
      .padding(.horizontal, SettingsStyle.pagePadding)
      .padding(.bottom, SettingsStyle.pagePadding)
    }
    .font(.system(size: 13))
    .foregroundStyle(SettingsStyle.ink)
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(pane.title)
        .font(.system(size: 28, weight: .semibold))
        .tracking(-0.7)
        .accessibilityAddTraits(.isHeader)
      Text(subtitle)
        .foregroundStyle(SettingsStyle.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.bottom, 2)
  }
}

extension SettingsPage where Card == Never {
  init(_ pane: SettingsPane, subtitle: String, @ViewBuilder content: () -> Content) {
    self.pane = pane
    self.subtitle = subtitle
    self.content = content()
    card = nil
  }
}

/// Um bloco: o nome acima, uma linha de explicação, o conteúdo e, embaixo, a nota.
struct SettingsGroup<Content: View>: View {
  var title: String
  var detail: String?
  var note: String?
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.system(size: 13, weight: .semibold))
          .accessibilityAddTraits(.isHeader)
        if let detail {
          SettingsNote(text: detail)
        }
      }
      content
      if let note {
        SettingsNote(text: note)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// A divisória fina entre os blocos.
struct SettingsDivider: View {
  var color = SettingsStyle.hairline

  var body: some View {
    Rectangle().fill(color).frame(height: 1).accessibilityHidden(true)
  }
}

// MARK: - Textos

/// Um texto secundário: a explicação de um bloco ou de um campo.
struct SettingsNote: View {
  enum Kind { case plain, warning, error }

  var text: String
  var kind: Kind = .plain

  var body: some View {
    Text(text)
      .font(.system(size: 12))
      .foregroundStyle(color)
      .lineSpacing(1.5)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var color: Color {
    switch kind {
    case .plain: SettingsStyle.secondaryText
    case .warning: SettingsStyle.warningText
    case .error: SettingsStyle.errorText
    }
  }
}

/// A confirmação das pranchas: ✓ e o que aconteceu, ao lado do botão.
struct SettingsConfirmation: View {
  var text: String

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
      Image(systemName: "checkmark")
        .font(.system(size: 11, weight: .semibold))
        .accessibilityHidden(true)
      Text(text)
        .font(.system(size: 12))
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }
}

/// O que um estado quer dizer: o símbolo acompanha o texto, e a cor nunca é o único sinal.
enum StatusTone {
  case good, warning, bad, neutral

  var symbol: String {
    switch self {
    case .good: "checkmark"
    case .warning: "exclamationmark.triangle.fill"
    case .bad: "xmark"
    case .neutral: "circle"
    }
  }

  var color: Color {
    switch self {
    case .good: SettingsStyle.ink
    case .warning: SettingsStyle.warning
    case .bad: SettingsStyle.bad
    case .neutral: SettingsStyle.secondaryText
    }
  }
}

struct StatusMark: View {
  var tone: StatusTone

  var body: some View {
    Image(systemName: tone.symbol)
      .font(.system(size: tone == .neutral ? 8 : 10, weight: .bold))
      .foregroundStyle(tone.color)
      .frame(width: 13)
      .accessibilityHidden(true)
  }
}

/// "Nome à esquerda, símbolo e estado à direita".
struct StatusRow: View {
  var label: String
  var value: String
  var tone: StatusTone

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Text(label)
        .foregroundStyle(SettingsStyle.secondaryText)
        .layoutPriority(1)
      Spacer(minLength: 0)
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        StatusMark(tone: tone)
        Text(value)
          .multilineTextAlignment(.trailing)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(.vertical, 9)
    .accessibilityElement(children: .combine)
  }
}

/// Linhas de uma lista, com uma divisória fina entre elas e em cima e embaixo.
struct SettingsList<Content: View>: View {
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Group(subviews: content) { rows in
        SettingsDivider()
        ForEach(rows) { row in
          row
          SettingsDivider()
        }
      }
    }
  }
}

// MARK: - Botões

/// O botão da janela. O principal é preenchido com a tinta (preto no claro, branco no escuro); o
/// secundário é contornado; o do cartão escuro é um cinza sobre o cartão. Um principal por bloco.
struct SettingsButtonStyle: ButtonStyle {
  enum Kind { case primary, secondary, onCard }
  var kind: Kind = .secondary
  var isSmall = false
  var fillsWidth = false

  func makeBody(configuration: Configuration) -> some View {
    Surface(style: self, configuration: configuration)
  }

  private struct Surface: View {
    var style: SettingsButtonStyle
    var configuration: Configuration

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.iconReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
      let shape = RoundedRectangle(cornerRadius: SettingsStyle.controlRadius)
      configuration.label
        .font(.system(size: style.isSmall ? 12 : 12.5, weight: .medium))
        .foregroundStyle(textColor)
        .lineLimit(1)
        .padding(.horizontal, style.isSmall ? 10 : 15)
        .frame(maxWidth: style.fillsWidth ? .infinity : nil)
        .frame(height: style.isSmall ? 26 : 32)
        .background(fill(pressed: configuration.isPressed), in: shape)
        .overlay {
          if style.kind == .secondary {
            shape.strokeBorder(SettingsStyle.stroke)
          }
        }
        // O principal já se destaca pelo fundo.
        .contrastBorder(radius: SettingsStyle.controlRadius, isWanted: style.kind != .primary)
        .contentShape(shape)
        .contentShape(.focusEffect, shape)
        .opacity(isEnabled ? 1 : 0.4)
        .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
        .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .onHover { isHovering = $0 }
    }

    private var textColor: Color {
      switch style.kind {
      case .primary: SettingsStyle.primaryText
      case .secondary: SettingsStyle.ink
      case .onCard: SettingsStyle.cardText
      }
    }

    private func fill(pressed: Bool) -> Color {
      let isActive = (isHovering || pressed) && isEnabled
      return switch style.kind {
      case .primary: isActive ? SettingsStyle.primaryHover : SettingsStyle.primary
      case .secondary: isActive ? SettingsStyle.selected : SettingsStyle.field
      case .onCard: isActive ? SettingsStyle.cardControlHover : SettingsStyle.cardControl
      }
    }
  }
}

extension ButtonStyle where Self == SettingsButtonStyle {
  static var settingsPrimary: SettingsButtonStyle { SettingsButtonStyle(kind: .primary) }
  static var settings: SettingsButtonStyle { SettingsButtonStyle() }
  static var settingsSmall: SettingsButtonStyle { SettingsButtonStyle(isSmall: true) }
}

/// Uma linha inteira clicável, como `.plain`, mas sem esmaecer o texto quando desligada: quem
/// esmaece é o que a linha marcar, e a explicação continua legível nos dois temas.
struct RowButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
  }
}

// MARK: - Campos

/// O texto de exemplo de um campo vazio, apagado o bastante para não passar por valor preenchido.
enum SettingsPrompt {
  static func text(_ value: String) -> Text {
    Text(value).foregroundStyle(SettingsStyle.placeholder)
  }
}

extension View {
  /// O campo das pranchas: branco, cantos arredondados e borda clara. Com o teclado, a borda é a
  /// tinta, no lugar do anel azul do sistema.
  func settingsFieldBox(isFocused: Bool) -> some View {
    background(SettingsStyle.field, in: .rect(cornerRadius: SettingsStyle.controlRadius))
      .overlay {
        RoundedRectangle(cornerRadius: SettingsStyle.controlRadius)
          .strokeBorder(
            isFocused ? SettingsStyle.selectionStroke : SettingsStyle.stroke,
            lineWidth: isFocused ? 1.5 : 1
          )
          .allowsHitTesting(false)
      }
      .contrastBorder(radius: SettingsStyle.controlRadius, isWanted: !isFocused)
  }
}

/// Um campo de uma linha. `label` é o nome para o VoiceOver: o nome visível fica acima, no bloco.
struct SettingsTextField: View {
  var label: String
  var prompt: String
  @Binding var text: String
  var isSecure = false
  var onSubmit: () -> Void = {}

  @FocusState private var isFocused: Bool

  var body: some View {
    field
      .textFieldStyle(.plain)
      .labelsHidden()
      .tint(SettingsStyle.ink)
      .focused($isFocused)
      .accessibilityLabel(label)
      .onSubmit(onSubmit)
      .padding(.horizontal, 11)
      .frame(height: SettingsStyle.fieldHeight)
      .settingsFieldBox(isFocused: isFocused)
      .onTapGesture { isFocused = true }
  }

  @ViewBuilder
  private var field: some View {
    if isSecure {
      SecureField(label, text: $text, prompt: SettingsPrompt.text(prompt))
    } else {
      TextField(label, text: $text, prompt: SettingsPrompt.text(prompt))
    }
  }
}

/// Um campo de várias linhas. O exemplo, quando há, aparece enquanto ele está vazio.
struct SettingsTextArea: View {
  var label: String
  var hint: String?
  var prompt: String?
  @Binding var text: String
  var height: CGFloat
  var showsScrollIndicators = true

  @FocusState private var isFocused: Bool

  var body: some View {
    TextEditor(text: $text)
      .lineSpacing(3)
      .scrollContentBackground(.hidden)
      .scrollIndicators(showsScrollIndicators ? .automatic : .never)
      .tint(SettingsStyle.ink)
      .focused($isFocused)
      .overlay(alignment: .topLeading) {
        if let prompt, text.isEmpty {
          // Os 5 pontos na horizontal são a margem que o editor deixa antes do texto.
          SettingsPrompt.text(prompt)
            .padding(.horizontal, 5)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
      .accessibilityLabel(label)
      .accessibilityHint(hint ?? "")
      .padding(.horizontal, 6)
      .padding(.vertical, 10)
      .frame(height: height)
      .settingsFieldBox(isFocused: isFocused)
  }
}

/// Um campo com o nome acima.
struct LabeledField<Content: View>: View {
  var label: String
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label)
        .font(.system(size: 12, weight: .medium))
        // O campo diz o próprio nome ao VoiceOver.
        .accessibilityHidden(true)
      content
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

// MARK: - Interruptor

/// O interruptor das pranchas: o nome e a explicação à esquerda, o botão preto à direita.
/// Desativado (`.disabled`), o nome e o botão esmaecem; a explicação continua legível.
struct SettingsToggle: View {
  var title: String
  var detail: String
  @Binding var isOn: Bool
  @Environment(\.isEnabled) private var isEnabled

  var body: some View {
    HStack(alignment: .center, spacing: 16) {
      VStack(alignment: .leading, spacing: 3) {
        Text(title).font(.system(size: 13, weight: .medium)).opacity(isEnabled ? 1 : 0.4)
        SettingsNote(text: detail)
      }
      // O interruptor diz o nome e a explicação ao VoiceOver.
      .accessibilityHidden(true)
      Toggle(title, isOn: $isOn)
        .labelsHidden()
        .toggleStyle(.switch)
        .tint(SettingsStyle.switchTint)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
    }
  }
}

// MARK: - Escolhas

/// Uma escolha de um só, na linguagem dos cartões de formato: contorno claro; a escolhida tem o
/// contorno de tinta, o fundo cinza e o ✓. À direita, o que a escolha ainda pede (baixar, por
/// exemplo).
struct ChoiceCard<Trailing: View>: View {
  var title: String
  var detail: String
  var isSelected: Bool
  var isSelectable: Bool
  var unavailableHint: String?
  var choose: () -> Void
  @ViewBuilder var trailing: Trailing

  @State private var isHovering = false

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
    HStack(alignment: .center, spacing: 0) {
      Button(action: choose) {
        HStack(alignment: .center, spacing: 12) {
          VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 13, weight: .medium))
            SettingsNote(text: detail)
          }
          Image(systemName: "checkmark")
            .font(.system(size: 12, weight: .semibold))
            .opacity(isSelected ? 1 : 0)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(.rect(cornerRadius: SettingsStyle.choiceRadius))
        .contentShape(.focusEffect, .rect(cornerRadius: SettingsStyle.choiceRadius))
      }
      .buttonStyle(RowButtonStyle())
      .disabled(!isSelectable)
      .accessibilityLabel(title)
      .accessibilityHint(isSelectable ? detail : (unavailableHint ?? detail))
      .accessibilityAddTraits(isSelected ? .isSelected : [])
      trailing.padding(.trailing, Trailing.self == EmptyView.self ? 0 : 14)
    }
    .background(
      isSelected || (isHovering && isSelectable) ? SettingsStyle.selected : SettingsStyle.field,
      in: .rect(cornerRadius: SettingsStyle.choiceRadius)
    )
    .overlay {
      RoundedRectangle(cornerRadius: SettingsStyle.choiceRadius)
        .strokeBorder(
          isSelected ? SettingsStyle.selectionStroke : SettingsStyle.stroke,
          lineWidth: isSelected ? (IncreaseContrast.shared.isOn ? 2.5 : 1.5) : 1
        )
        .allowsHitTesting(false)
    }
    .contrastBorder(radius: SettingsStyle.choiceRadius, isWanted: !isSelected)
    .onHover { isHovering = $0 }
  }
}

/// O controle segmentado das pranchas (prancha 07): um trilho cinza-claro e a opção escolhida num
/// bloco claro. São botões, para o VoiceOver dizer cada opção e qual está escolhida.
struct SettingsSegments<Value: Hashable>: View {
  var label: String
  var options: [(value: Value, title: String)]
  @Binding var selection: Value

  var body: some View {
    HStack(spacing: 2) {
      ForEach(options, id: \.value) { option in
        Segment(title: option.title, isSelected: selection == option.value) {
          selection = option.value
        }
      }
    }
    .padding(3)
    .background(SettingsStyle.track, in: .rect(cornerRadius: SettingsStyle.choiceRadius))
    .contrastBorder(radius: SettingsStyle.choiceRadius)
    .frame(maxWidth: 400)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(label)
  }

  private struct Segment: View {
    var title: String
    var isSelected: Bool
    var action: () -> Void

    @State private var isHovering = false

    var body: some View {
      let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
      Button(action: action) {
        Text(title)
          .font(.system(size: 12.5, weight: .medium))
          .foregroundStyle(
            isSelected || isHovering ? SettingsStyle.ink : SettingsStyle.secondaryText
          )
          .lineLimit(1)
          .frame(maxWidth: .infinity)
          .frame(height: 28)
          .background {
            if isSelected {
              shape.fill(SettingsStyle.thumb).shadow(
                color: .black.opacity(0.1), radius: 1.5, y: 0.5)
            }
          }
          .contrastBorder(radius: 7, isWanted: isSelected)
          .contentShape(shape)
          .contentShape(.focusEffect, shape)
      }
      .buttonStyle(RowButtonStyle())
      .onHover { isHovering = $0 }
      .accessibilityLabel(title)
      .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
  }
}

// MARK: - Cartão de prévia

/// O cartão escuro das pranchas, à direita do formulário: um ícone e um título, uma divisória fina
/// e a prévia. É escuro nos dois temas.
struct PreviewCard<Content: View>: View {
  var symbol: String
  var title: String
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(spacing: 8) {
        Image(systemName: symbol)
          .font(.system(size: 12))
          .accessibilityHidden(true)
        Text(title).font(.system(size: 12, weight: .medium))
      }
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.isHeader)
      SettingsDivider(color: SettingsStyle.cardHairline)
      content
    }
    .foregroundStyle(SettingsStyle.cardText)
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(16)
    // Os controles do sistema dentro do cartão saem na aparência escura.
    .environment(\.colorScheme, .dark)
    .background(SettingsStyle.card, in: .rect(cornerRadius: SettingsStyle.cardRadius))
    .overlay {
      RoundedRectangle(cornerRadius: SettingsStyle.cardRadius)
        .strokeBorder(SettingsStyle.cardStroke)
        .allowsHitTesting(false)
    }
    .padding(.top, 6)
  }
}

// MARK: - Disposição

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
