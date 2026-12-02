import SwiftUI

@Observable
final class ControlsPresentation {
  /// Verdadeiro enquanto o painel está aberto. A animação de entrada e de saída parte dele.
  var isPresented = false
  /// Canto de onde o painel cresce: o mais perto do ícone.
  var anchor: UnitPoint = .topTrailing
}

/// Ações do painel. Cada uma por enquanto só registra no log.
struct ControlsActions {
  var chooseMicrophone: Action = {}
  var chooseMeetingAudio: Action = {}
  var startRecording: Action = {}
  var openSettings: Action = {}
}

/// Quadro "Controles rápidos" (prancha 02, Figma 6-95), sem a margem da sombra.
struct ControlsPanelContent: View {
  let actions: ControlsActions

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("Gravar reunião")
        .font(.system(size: 15.5, weight: .medium))
        .foregroundStyle(.white)
        .accessibilityAddTraits(.isHeader)

      Text("Voz e áudio da chamada")
        .font(.system(size: 11))
        .foregroundStyle(Palette.secondaryText)
        .padding(.top, 5)

      HStack(spacing: 10) {
        SourceChip(symbol: "mic", title: "Microfone", action: actions.chooseMicrophone)
        SourceChip(symbol: "display", title: "Áudio da reunião", action: actions.chooseMeetingAudio)
      }
      .padding(.top, 8)

      Rectangle()
        .fill(Palette.hairline)
        .frame(height: 1)
        .padding(.top, 13)

      HStack(spacing: 10) {
        Button(action: actions.startRecording) {
          Text("Iniciar gravação")
        }
        .buttonStyle(PrimaryButtonStyle())

        Button(action: actions.openSettings) {
          SlidersGlyph()
            .stroke(.white, style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            .frame(width: 10.8, height: 10.8)
        }
        .buttonStyle(SecondaryButtonStyle())
        .accessibilityLabel("Ajustes")
      }
      .padding(.top, 22)
    }
    .padding(.horizontal, Metrics.Panel.padding)
    .padding(.top, Metrics.Panel.padding - 1)
    .frame(
      width: Metrics.Panel.width, height: Metrics.Panel.height, alignment: .topLeading
    )
    .background(Palette.panel, in: .rect(cornerRadius: Metrics.Panel.cornerRadius))
  }
}

/// Painel com a sombra e a animação de abrir e fechar, como a janela o mostra.
struct ControlsPanelView: View {
  let presentation: ControlsPresentation
  let actions: ControlsActions

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ControlsPanelContent(actions: actions)
      // Sem o grupo, o SwiftUI projeta uma sombra para cada elemento de dentro do painel.
      .compositingGroup()
      .shadow(color: .black.opacity(0.2), radius: 12, x: 0, y: 8)
      // O painel cresce a partir do canto do ícone, e some mais rápido do que aparece.
      // Com Reduzir Movimento, só a opacidade muda.
      .scaleEffect(presentation.isPresented || reduceMotion ? 1 : 0.96, anchor: presentation.anchor)
      .opacity(presentation.isPresented ? 1 : 0)
      .animation(
        presentation.isPresented
          ? .easeOut(duration: 0.16)
          : .easeIn(duration: 0.1),
        value: presentation.isPresented
      )
      .frame(
        width: Metrics.Panel.width + Metrics.Panel.shadowInset * 2,
        height: Metrics.Panel.height + Metrics.Panel.shadowInset * 2
      )
  }
}

// MARK: - Componentes

private struct SourceChip: View {
  let symbol: String
  let title: String
  let action: Action

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: symbol)
          .font(.system(size: 10, weight: .regular))
          .accessibilityHidden(true)
        Text(title)
          .font(.system(size: 10.5))
      }
      .foregroundStyle(.white)
      .padding(.horizontal, 10.5)
      .frame(height: Metrics.Panel.chipHeight)
    }
    .buttonStyle(ControlButtonStyle())
  }
}

/// Fundo cinza dos chips e do botão de ajustes, com resposta ao ponteiro.
private struct ControlButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    ControlSurface(isPressed: configuration.isPressed, content: configuration.label)
  }
}

private struct ControlSurface<Content: View>: View {
  let isPressed: Bool
  let content: Content
  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    content
      .background(
        isHovering ? Palette.controlHover : Palette.control,
        in: .rect(cornerRadius: Metrics.Panel.controlRadius)
      )
      .contentShape(.rect(cornerRadius: Metrics.Panel.controlRadius))
      .scaleEffect(isPressed && !reduceMotion ? 0.97 : 1)
      .animation(.easeOut(duration: 0.12), value: isPressed)
      .animation(.easeOut(duration: 0.12), value: isHovering)
      .onHover { isHovering = $0 }
  }
}

private struct SecondaryButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    ControlSurface(
      isPressed: configuration.isPressed,
      content: configuration.label
        .frame(width: Metrics.Panel.buttonHeight, height: Metrics.Panel.buttonHeight)
    )
  }
}

private struct PrimaryButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    PrimarySurface(isPressed: configuration.isPressed, label: configuration.label)
  }
}

private struct PrimarySurface<Label: View>: View {
  let isPressed: Bool
  let label: Label
  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    label
      .font(.system(size: 12, weight: .medium))
      .foregroundStyle(Palette.primaryButtonText)
      .frame(maxWidth: .infinity)
      .frame(height: Metrics.Panel.buttonHeight)
      .background(
        isHovering ? Palette.primaryButtonHover : Palette.primaryButton,
        in: .rect(cornerRadius: Metrics.Panel.controlRadius)
      )
      .contentShape(.rect(cornerRadius: Metrics.Panel.controlRadius))
      .scaleEffect(isPressed && !reduceMotion ? 0.98 : 1)
      .animation(.easeOut(duration: 0.12), value: isPressed)
      .animation(.easeOut(duration: 0.12), value: isHovering)
      .onHover { isHovering = $0 }
  }
}
