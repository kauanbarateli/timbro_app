import SwiftUI
import TimbroKit

/// O que o ícone flutuante mostra. `style` e `pose` mudam poucas vezes; o nível de áudio mora em
/// `amplitude`, fora da observação, e só o `Canvas` do glifo o lê.
@MainActor
@Observable
final class FloatingIconModel {
  var isPressed = false
  var style: IconStyle = .round
  var pose: IconPose = .idle {
    didSet {
      if oldValue.reactsToAudio, !pose.reactsToAudio { amplitude.reset() }
      if pose == .done, oldValue != .done { completions += 1 }
    }
  }
  /// Quantas vezes o ícone concluiu: dispara o pulo curto de "salvo".
  private(set) var completions = 0
  @ObservationIgnored let amplitude = AmplitudeSource()
}

/// O ícone flutuante, no formato escolhido em Aparência: Redondo, Pílula, Quadrado, Orbe ou
/// Timbro (pranchas 04, 05 e 10), com a amplitude real da captura.
struct FloatingIconView: View {
  let model: FloatingIconModel

  @Environment(\.iconReduceMotion) private var reduceMotion

  var body: some View {
    let style = model.style
    let pose = model.pose
    let reduceMotion = reduceMotion
    IconComposite(style: style, pose: pose) {
      LiveGlyph(
        style: style, pose: pose, reduceMotion: reduceMotion, source: model.amplitude)
    }
    // Concluir dá um pulo curto; com Reduzir Movimento, o selo basta.
    .keyframeAnimator(initialValue: 1.0, trigger: model.completions) { content, scale in
      content.scaleEffect(reduceMotion ? 1 : scale)
    } keyframes: { _ in
      CubicKeyframe(1.12, duration: 0.14)
      SpringKeyframe(1.0, duration: 0.4, spring: .bouncy)
    }
    // Pressionar encolhe um pouco o botão (0,96, no meio da faixa de 0,95 a 0,98 de um botão
    // que ouve o toque). Com Reduzir Movimento, só o brilho muda.
    .scaleEffect(model.isPressed && !reduceMotion ? 0.96 : 1)
    .brightness(model.isPressed && reduceMotion ? 0.08 : 0)
    .animation(.easeOut(duration: 0.12), value: model.isPressed)
    // A troca de pose é um fio de opacidade e cor, que ajuda a entender o que mudou: fica também
    // com Reduzir Movimento. O que se mexe (pulo, escala, barras) é que sai.
    .animation(.easeOut(duration: 0.2), value: pose)
    // Quem fala pelo ícone é a vista de AppKit em volta (`FloatingIconContainerView`), que recebe o
    // clique e o `AXPress`: o desenho não é um segundo elemento para o VoiceOver.
    .accessibilityHidden(true)
    .frame(width: windowSize(style).width, height: windowSize(style).height)
  }

  private func windowSize(_ style: IconStyle) -> CGSize {
    FloatingIconController.windowSize(for: style)
  }
}
