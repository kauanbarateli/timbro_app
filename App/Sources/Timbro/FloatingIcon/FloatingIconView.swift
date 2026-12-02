import SwiftUI

@Observable
final class FloatingIconModel {
  var isPressed = false
  /// Durante a gravação o ícone fica branco, com um ponto, como na prancha 03.
  var isRecording = false
}

/// Ícone Redondo do quadro "Ícone recolhido": círculo grafite com a onda sonora branca.
struct FloatingIconView: View {
  let model: FloatingIconModel

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ZStack {
      Circle().fill(model.isRecording ? Palette.recordingIcon : Palette.floatingIcon)
      AudioLinesGlyph(color: model.isRecording ? Palette.floatingIcon : .white)
      if model.isRecording {
        Circle()
          .fill(Palette.floatingIcon)
          .frame(width: 6, height: 6)
          .offset(x: 15, y: -16)
          .transition(.opacity)
      }
    }
    .frame(width: Metrics.Icon.diameter, height: Metrics.Icon.diameter)
    .compositingGroup()
    .shadow(color: .black.opacity(0.2), radius: 7, x: 0, y: 3)
    // Pressionar encolhe um pouco o botão. Com Reduzir Movimento, só o brilho muda.
    .scaleEffect(model.isPressed && !reduceMotion ? 0.94 : 1)
    .brightness(model.isPressed && reduceMotion ? 0.08 : 0)
    .animation(.easeOut(duration: 0.12), value: model.isPressed)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: model.isRecording)
    .accessibilityElement()
    .accessibilityLabel(model.isRecording ? "Timbro, gravando" : "Timbro")
    .frame(width: Metrics.Icon.windowSide, height: Metrics.Icon.windowSide)
  }
}
