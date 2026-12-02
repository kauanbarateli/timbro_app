import SwiftUI

@Observable
final class FloatingIconModel {
  var isPressed = false
}

/// Ícone Redondo do quadro "Ícone recolhido": círculo grafite com a onda sonora branca.
struct FloatingIconView: View {
  let model: FloatingIconModel

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ZStack {
      Circle().fill(Palette.floatingIcon)
      AudioLinesGlyph()
    }
    .frame(width: Metrics.Icon.diameter, height: Metrics.Icon.diameter)
    .compositingGroup()
    .shadow(color: .black.opacity(0.2), radius: 7, x: 0, y: 3)
    // Pressionar encolhe um pouco o botão. Com Reduzir Movimento, só o brilho muda.
    .scaleEffect(model.isPressed && !reduceMotion ? 0.94 : 1)
    .brightness(model.isPressed && reduceMotion ? 0.08 : 0)
    .animation(.easeOut(duration: 0.12), value: model.isPressed)
    .frame(width: Metrics.Icon.windowSide, height: Metrics.Icon.windowSide)
  }
}
