import SwiftUI

/// Se o painel **Gravar reunião** foi aberto pela pessoa, o teclado vem para ele (o painel vira a
/// janela-chave sem ativar o app, então o Firefox continua sendo o app da frente) e o botão
/// principal de cada tela recebe o foco. Um painel que abre sozinho (arquivo salvo, falha,
/// permissão) não toma o teclado: uma tecla digitada em outro app não pode apertar um botão.
struct PanelKeyboard: Equatable {
  /// O painel foi aberto pela pessoa e tem o teclado.
  var isActive = false
  /// Sobe a cada abertura pela pessoa, para o foco voltar ao botão principal mesmo com o painel já
  /// montado.
  var request = 0
}

extension EnvironmentValues {
  @Entry var panelKeyboard = PanelKeyboard()
}

private struct PanelPrimaryFocus: ViewModifier {
  var focus: FocusState<Bool>.Binding
  @Environment(\.panelKeyboard) private var keyboard

  func body(content: Content) -> some View {
    content
      .focused(focus)
      .onAppear { if keyboard.isActive { focus.wrappedValue = true } }
      .onChange(of: keyboard.request) { if keyboard.isActive { focus.wrappedValue = true } }
  }
}

extension View {
  /// O botão principal da tela: abre com o foco do teclado quando a pessoa abriu o painel.
  func panelPrimaryFocus(_ focus: FocusState<Bool>.Binding) -> some View {
    modifier(PanelPrimaryFocus(focus: focus))
  }
}

extension View {
  /// Torna o botão alcançável pelo Tab, mesmo sem a Navegação por teclado completa do macOS, e
  /// ativável por Espaço e Return. O botão do SwiftUI só entra no ciclo do Tab com essa opção
  /// ligada; no painel, que não ativa o app, todo botão precisa ser alcançável de qualquer jeito.
  /// Também desenha o anel de foco, com o raio do controle (`ringRadius`, o do painel por padrão).
  func panelKeys(ringRadius: CGFloat? = nil, _ action: @escaping @MainActor () -> Void)
    -> some View
  {
    modifier(PanelKeys(ringRadius: ringRadius, action: action))
  }
}

private struct PanelKeys: ViewModifier {
  var ringRadius: CGFloat?
  var action: @MainActor () -> Void
  @Environment(\.panelStyle) private var style
  /// O foco deste botão. Vem de um `FocusState` próprio porque `isFocused` não chega ao botão:
  /// ele fica falso mesmo com o foco ali, dentro ou fora do `Button`.
  @FocusState private var hasFocus: Bool

  func body(content: Content) -> some View {
    content
      .panelFocusRing(radius: ringRadius ?? style.controlRadius, isFocused: hasFocus)
      .focusable()
      // Com a Navegação por teclado completa o macOS também desenharia o anel dele: só o do painel.
      .focusEffectDisabled()
      .focused($hasFocus)
      .onKeyPress(.return) {
        action()
        return .handled
      }
      .onKeyPress(.space) {
        action()
        return .handled
      }
  }
}

/// O anel de foco do teclado: um traço branco fora do controle, com um vão do fundo entre os dois,
/// como o anel do macOS mas na linguagem do painel. Só aparece com o foco, sem animar: quem navega
/// pelo teclado quer ver o foco na hora.
struct PanelFocusRing: ViewModifier {
  var radius: CGFloat
  /// Se o controle tem o foco. Vem de um `FocusState` de quem usa: `isFocused` do SwiftUI não chega
  /// ao estilo do botão nem ao campo de texto.
  var isFocused: Bool

  func body(content: Content) -> some View {
    content.overlay {
      if isFocused {
        RoundedRectangle(cornerRadius: radius + Self.gap, style: .continuous)
          .strokeBorder(Palette.focusRing, lineWidth: 1.5)
          .padding(-Self.gap)
          .allowsHitTesting(false)
      }
    }
  }

  static let gap: CGFloat = 3.5
}

extension View {
  func panelFocusRing(radius: CGFloat, isFocused: Bool) -> some View {
    modifier(PanelFocusRing(radius: radius, isFocused: isFocused))
  }
}
