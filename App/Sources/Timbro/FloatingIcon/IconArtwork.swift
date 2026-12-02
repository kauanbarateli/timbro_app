import SwiftUI
import TimbroKit

/// O ícone inteiro em três camadas, para a amplitude redesenhar só a do meio:
///
/// 1. **Corpo**: a forma, a cor e a sombra, que só mudam com o formato e a pose.
/// 2. **Glifo**: a onda, o balão ou o orbe, que se mexem. É o único conteúdo que `glyph` desenha
///    quadro a quadro.
/// 3. **Selo**: o ✓ de "salvo" e o ! de "atenção", parados.
///
/// `glyph` recebe o tamanho do espaço do glifo. No ícone vivo é um `LiveGlyph` (com relógio); nos
/// PNGs de evidência, um `StaticGlyph` com os números escolhidos.
struct IconComposite<Glyph: View>: View {
  var style: IconStyle
  var pose: IconPose
  @ViewBuilder var glyph: Glyph

  var body: some View {
    ZStack {
      IconBody(style: style, pose: pose, glyph: glyph)
      IconBadge(style: style, pose: pose)
    }
    .frame(width: style.bodySize.width, height: style.bodySize.height)
  }
}

/// A forma, a cor e a sombra, com o glifo dentro. Nenhuma propriedade aqui muda com a amplitude.
private struct IconBody<Glyph: View>: View {
  var style: IconStyle
  var pose: IconPose
  var glyph: Glyph

  /// Gravando, as formas clássicas viram brancas com a onda grafite (prancha 03).
  private var inverted: Bool { pose == .recording && !style.isAnimated }
  private var fill: Color { inverted ? Palette.recordingIcon : Palette.floatingIcon }
  private var ink: Color { inverted ? Palette.floatingIcon : .white }

  var body: some View {
    ZStack {
      switch style {
      case .round:
        shape(Circle())
        glyph
        recordingDot(offset: CGSize(width: 15, height: -16))
      case .square:
        shape(RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous))
        glyph
        recordingDot(offset: CGSize(width: 15, height: -16))
      case .pill:
        shape(Capsule())
        HStack(spacing: 6) {
          glyph
          Text("Timbro")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(ink)
            .fixedSize()
        }
        recordingDot(offset: CGSize(width: 27, height: -13))
      case .timbro:
        BubbleShape()
          .fill(Palette.bubble)
          .overlay { BubbleShape().stroke(.white.opacity(0.14), lineWidth: 0.5) }
          .shadow(color: .black.opacity(0.2), radius: 7, x: 0, y: 3)
        glyph
      case .orb:
        // O orbe se desenha inteiro no glifo, porque o tamanho dele muda com o áudio.
        glyph
      }
    }
    .animation(.easeOut(duration: 0.2), value: inverted)
  }

  private func shape<S: Shape>(_ shape: S) -> some View {
    shape
      .fill(fill)
      .shadow(color: .black.opacity(0.2), radius: 7, x: 0, y: 3)
  }

  /// O ponto que marca a gravação: grafite sobre o branco.
  @ViewBuilder
  private func recordingDot(offset: CGSize) -> some View {
    if pose == .recording {
      Circle()
        .fill(Palette.floatingIcon)
        .frame(width: 6, height: 6)
        .offset(offset)
        .transition(.opacity)
    }
  }
}

/// ✓ de arquivo salvo e ! de atenção, no canto de baixo à direita (prancha 10). O Timbro volta ao
/// repouso ao concluir, sem selo, como na prancha.
private struct IconBadge: View {
  var style: IconStyle
  var pose: IconPose

  private var symbol: String? {
    switch pose {
    case .done: style == .timbro ? nil : "checkmark"
    case .failed: "exclamationmark"
    default: nil
    }
  }

  var body: some View {
    if let symbol {
      ZStack {
        Circle().fill(Palette.panel)
        Circle().strokeBorder(.white.opacity(0.4), lineWidth: 1)
        Image(systemName: symbol)
          .font(.system(size: 7.5, weight: .heavy))
          .foregroundStyle(.white)
      }
      .frame(width: 15, height: 15)
      .offset(
        x: style.bodySize.width / 2 - 5, y: style.bodySize.height / 2 - 5
      )
      .transition(.opacity)
      .accessibilityHidden(true)
    }
  }
}

// MARK: Glifo

extension IconStyle {
  /// Quanto do ícone o glifo ocupa. O orbe e o balão pedem o espaço todo.
  fileprivate var glyphSize: CGSize { IconPainter.glyphSize(for: self) }
}

/// Os números de um quadro, escolhidos à mão. Serve aos PNGs de evidência e às miniaturas.
struct StaticGlyph: View {
  var style: IconStyle
  var input: IconMotionInput

  var body: some View {
    GlyphCanvas(style: style, input: input)
  }
}

/// O `Canvas` do glifo. Não guarda nada: desenha o que `IconMotion` calcula para o quadro.
struct GlyphCanvas: View {
  var style: IconStyle
  var input: IconMotionInput

  var body: some View {
    let inverted = input.pose == .recording && !style.isAnimated
    let ink: Color = inverted ? Palette.floatingIcon : .white
    Canvas { context, size in
      switch style {
      case .round, .pill, .square:
        IconPainter.drawWave(
          &context, size: size, bars: IconMotion.classicBars(input), color: ink)
      case .timbro:
        IconPainter.drawTimbroBars(&context, size: size, bars: IconMotion.timbroBars(input))
      case .orb:
        IconPainter.drawOrb(&context, size: size, orb: IconMotion.orb(input))
      }
    }
    .frame(width: style.glyphSize.width, height: style.glyphSize.height)
    .accessibilityHidden(true)
  }
}

/// O glifo com relógio. Só pede quadros quando a pose se mexe (`IconMotion.frameRate`): parado, o
/// ícone é uma imagem e não custa CPU. A cada quadro, lê o nível de `source`, anda o medidor e
/// desenha; nada disto passa por `@Observable`, então o resto do ícone não é reavaliado.
struct LiveGlyph: View {
  var style: IconStyle
  var pose: IconPose
  var reduceMotion: Bool
  var source: AmplitudeSource
  /// Falso quando a vista está fora de vista: o relógio para.
  var isVisible = true
  /// Marca os quadros desta vista no contador de depuração.
  var countsAsPreview = false

  var body: some View {
    let rate = IconMotion.frameRate(style: style, pose: pose, reduceMotion: reduceMotion)
    TimelineView(
      .animation(minimumInterval: 1 / (rate ?? 1), paused: rate == nil || !isVisible)
    ) { context in
      let frame = source.frame(at: context.date, advancing: pose.reactsToAudio && !reduceMotion)
      #if DEBUG
        let _ = countFrame()
      #endif
      GlyphCanvas(
        style: style,
        input: IconMotionInput(
          pose: pose, time: frame.time, level: frame.level, trail: frame.trail,
          reduceMotion: reduceMotion))
    }
  }

  #if DEBUG
    private func countFrame() {
      if countsAsPreview { IconFrameCounter.previews += 1 } else { IconFrameCounter.floating += 1 }
    }
  #endif
}
