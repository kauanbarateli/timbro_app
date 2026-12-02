import SwiftUI

// Peças comuns das telas do painel: botões, chips e fundos com resposta ao ponteiro.

/// Chip de fonte de áudio, do quadro "Controles rápidos".
struct SourceChipLabel: View {
  let symbol: String
  let title: String

  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: symbol)
        .font(.system(size: 10, weight: .regular))
        .accessibilityHidden(true)
      Text(title)
        .font(.system(size: 10.5))
        .lineLimit(1)
        .truncationMode(.tail)
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 10.5)
    .frame(maxWidth: 170)
    .frame(height: Metrics.Panel.chipHeight)
  }
}

struct SourceChip: View {
  let symbol: String
  let title: String
  let action: Action

  var body: some View {
    Button(action: action) {
      SourceChipLabel(symbol: symbol, title: title)
    }
    .buttonStyle(ControlButtonStyle())
  }
}

/// Fundo cinza dos chips e dos botões quadrados, com resposta ao ponteiro.
struct ControlButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    ControlSurface(isPressed: configuration.isPressed, content: configuration.label)
  }
}

struct ControlSurface<Content: View>: View {
  let isPressed: Bool
  let content: Content
  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.panelStyle) private var style

  var body: some View {
    content
      .background(
        isHovering && isEnabled ? Palette.controlHover : Palette.control,
        in: .rect(cornerRadius: style.controlRadius)
      )
      .contrastBorder(radius: style.controlRadius)
      .contentShape(.rect(cornerRadius: style.controlRadius))
      .opacity(isEnabled ? 1 : 0.4)
      .scaleEffect(isPressed && !reduceMotion ? 0.97 : 1)
      .animation(.easeOut(duration: 0.12), value: isPressed)
      .animation(.easeOut(duration: 0.12), value: isHovering)
      .onHover { isHovering = $0 }
  }
}

/// Botão quadrado ao lado do botão principal: ajustes, pausa, fechar.
struct SquareButtonStyle: ButtonStyle {
  @Environment(\.panelStyle) private var style

  func makeBody(configuration: Configuration) -> some View {
    ControlSurface(
      isPressed: configuration.isPressed,
      content: configuration.label.frame(width: style.controlSide, height: style.controlSide))
  }
}

struct PrimaryButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    PrimarySurface(isPressed: configuration.isPressed, label: configuration.label)
  }
}

private struct PrimarySurface<Label: View>: View {
  let isPressed: Bool
  let label: Label
  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.panelStyle) private var style

  var body: some View {
    label
      .font(.system(size: style.buttonFontSize, weight: .medium))
      .foregroundStyle(Palette.primaryButtonText)
      .frame(maxWidth: .infinity)
      .frame(height: style.buttonHeight)
      .background(
        isHovering ? Palette.primaryButtonHover : Palette.primaryButton,
        in: .rect(cornerRadius: style.controlRadius)
      )
      .contentShape(.rect(cornerRadius: style.controlRadius))
      .scaleEffect(isPressed && !reduceMotion ? 0.98 : 1)
      .animation(.easeOut(duration: 0.12), value: isPressed)
      .animation(.easeOut(duration: 0.12), value: isHovering)
      .onHover { isHovering = $0 }
  }
}

/// Texto de ação discreto, como **Abrir Ajustes**.
struct LinkButtonStyle: ButtonStyle {
  @State private var isHovering = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 11.5, weight: .medium))
      .foregroundStyle(isHovering ? .white : Palette.secondaryText)
      .underline(isHovering)
      .opacity(configuration.isPressed ? 0.7 : 1)
      .contentShape(.rect)
      .animation(.easeOut(duration: 0.12), value: isHovering)
      .onHover { isHovering = $0 }
  }
}

/// Linha entre as fontes e as ações do painel **Gravar reunião**.
struct PanelDivider: View {
  var body: some View {
    Rectangle().fill(Palette.hairline).frame(height: 1)
  }
}

// MARK: - Formas

/// Dois traços arredondados, como o botão de pausa do quadro.
nonisolated struct PauseGlyph: Shape {
  func path(in rect: CGRect) -> Path {
    let barWidth = rect.width * 0.36
    var path = Path()
    for x in [rect.minX, rect.maxX - barWidth] {
      path.addRoundedRect(
        in: CGRect(x: x, y: rect.minY, width: barWidth, height: rect.height),
        cornerSize: CGSize(width: 1.6, height: 1.6))
    }
    return path
  }
}

/// Anel aberto, do indicador de progresso do quadro "Preparando transcrição".
nonisolated struct SpinnerArc: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.addArc(
      center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2,
      startAngle: .degrees(-60), endAngle: .degrees(215), clockwise: false)
    return path
  }
}

/// Indicador de que algo está em andamento. Gira, uma volta por segundo; com Reduzir Movimento,
/// fica parado. É uma animação linear que se repete: o SwiftUI interpola o ângulo sem reavaliar o
/// corpo da view a cada quadro.
struct ProgressSpinner: View {
  var size: CGFloat = 17
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var hasAppeared = false

  /// Falso até o primeiro quadro, para a animação ter de onde partir.
  private var isSpinning: Bool { hasAppeared && !reduceMotion }

  var body: some View {
    SpinnerArc()
      .stroke(.white, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
      .frame(width: size - 1.6, height: size - 1.6)
      // A repetição vale só para o giro: um `.animation` solto repetiria também uma mudança de
      // lugar que viesse na mesma transação.
      .animation(isSpinning ? .linear(duration: 1).repeatForever(autoreverses: false) : nil) {
        $0.rotationEffect(.degrees(isSpinning ? 360 : 0))
      }
      .frame(width: size, height: size)
      .onAppear { hasAppeared = true }
      .accessibilityHidden(true)
  }
}
