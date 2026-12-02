import SwiftUI
import TimbroKit

/// O desenho do ícone, uma função dos números que `IconMotion` calcula. Cada forma desenha num
/// `Canvas` do tamanho do seu espaço, sem estado: o mesmo quadro sai igual no ícone, na prévia e
/// nos PNGs de evidência.
enum IconPainter {
  /// Barras da onda: 2 pt de largura e 3,6 pt de passo, medidas na prancha 04.
  static let barWidth: CGFloat = 2
  static let barPitch: CGFloat = 3.6
  /// A onda ocupa 20 pt de largura: cinco passos e uma barra.
  static let waveWidth: CGFloat = barPitch * 5 + barWidth
  /// Altura do espaço da onda, com folga para a barra mais alta.
  static let waveHeight: CGFloat = 32

  /// O que o espaço do glifo mede em cada forma.
  static func glyphSize(for style: IconStyle) -> CGSize {
    switch style {
    case .round, .pill, .square: CGSize(width: waveWidth, height: waveHeight)
    case .timbro: style.bodySize
    // O orbe cresce com o áudio e tem sombra: o espaço dele passa do corpo, e o excesso cabe na
    // margem da janela, sem cortar a sombra.
    case .orb:
      CGSize(
        width: style.bodySize.width + 2 * Metrics.Icon.shadowInset,
        height: style.bodySize.height + 2 * Metrics.Icon.shadowInset)
    }
  }

  // MARK: Onda (Redondo, Pílula, Quadrado)

  static func drawWave(
    _ context: inout GraphicsContext, size: CGSize, bars: IconBars, color: Color
  ) {
    let left = (size.width - waveWidth) / 2
    for (index, height) in bars.heights.enumerated() {
      let rect = CGRect(
        x: left + CGFloat(index) * barPitch, y: (size.height - height) / 2, width: barWidth,
        height: height)
      context.fill(
        Path(roundedRect: rect, cornerRadius: barWidth / 2),
        with: .color(color.opacity(bars.opacity)))
    }
  }

  // MARK: Timbro

  /// Os centros das duas barras da marca e a inclinação delas, no desenho de 100 × 100 do SVG
  /// (`Timbro - Documentação visual/assets/marca`): cada barra é um retângulo de 10 de largura,
  /// girado 12° ao redor do canto, o que põe o centro um pouco à direita e abaixo do canto.
  private static let timbroCenters = [CGPoint(x: 33.6, y: 47.8), CGPoint(x: 53.56, y: 45.69)]

  static func drawTimbroBars(_ context: inout GraphicsContext, size: CGSize, bars: IconBars) {
    let scale = size.width / 100
    for (index, height) in bars.heights.enumerated() {
      let center = timbroCenters[index]
      var layer = context
      layer.translateBy(x: center.x * scale, y: center.y * scale)
      layer.rotate(by: .degrees(12))
      let rect = CGRect(
        x: -5 * scale, y: -height / 2 * scale, width: 10 * scale, height: height * scale)
      layer.fill(
        Path(roundedRect: rect, cornerRadius: 5 * scale),
        with: .color(.white.opacity(bars.opacity)))
    }
  }

  // MARK: Orbe

  /// O raio do orbe em repouso: 38 pt de diâmetro, como no quadro "Ícone recolhido" do Orbe. Ao
  /// gravar ele cresce até 44 pt, dentro dos 46 pt do espaço do ícone.
  static let orbRestRadius: CGFloat = 19

  /// Uma pincelada ao longo de uma curva de Bézier, de `tail` a `head` de raio: a união de discos
  /// que crescem pelo caminho.
  private static func swoosh(
    from start: CGPoint, control1: CGPoint, control2: CGPoint, to end: CGPoint, tail: CGFloat,
    head: CGFloat
  ) -> Path {
    var path = Path()
    let steps = 72
    for step in 0...steps {
      let t = CGFloat(step) / CGFloat(steps)
      let u = 1 - t
      let x =
        u * u * u * start.x + 3 * u * u * t * control1.x + 3 * u * t * t * control2.x
        + t * t * t * end.x
      let y =
        u * u * u * start.y + 3 * u * u * t * control1.y + 3 * u * t * t * control2.y
        + t * t * t * end.y
      let radius = tail + (head - tail) * pow(t, 1.6)
      path.addEllipse(
        in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
    }
    return path
  }

  static func drawOrb(_ context: inout GraphicsContext, size: CGSize, orb: IconOrb) {
    let center = CGPoint(x: size.width / 2, y: size.height / 2)
    let radius = orbRestRadius * orb.radiusScale
    var layer = context
    layer.opacity = orb.opacity

    func disc(_ r: CGFloat, at point: CGPoint = center) -> Path {
      Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: 2 * r, height: 2 * r))
    }

    // Sombra suave, mais baixa que o orbe.
    let shadowCenter = CGPoint(x: center.x, y: center.y + 2)
    layer.fill(
      disc(radius + 5, at: shadowCenter),
      with: .radialGradient(
        Gradient(stops: [
          .init(color: .black.opacity(0.32), location: radius / (radius + 5) * 0.9),
          .init(color: .clear, location: 1),
        ]), center: shadowCenter, startRadius: 0, endRadius: radius + 5))

    // Aro: um fio claro em cima, escuro embaixo.
    layer.fill(
      disc(radius),
      with: .linearGradient(
        Gradient(colors: [Color(white: 0.8), Color(white: 0.16)]),
        startPoint: CGPoint(x: center.x - radius, y: center.y - radius),
        endPoint: CGPoint(x: center.x + radius, y: center.y + radius)))

    // A esfera.
    let body = radius - 1.5
    let lit = CGPoint(x: center.x - body * 0.3, y: center.y - body * 0.35)
    layer.fill(
      disc(body),
      with: .radialGradient(
        Gradient(stops: [
          .init(color: Color(white: 0.7), location: 0),
          .init(color: Color(white: 0.46), location: 0.55),
          .init(color: Color(white: 0.2), location: 1),
        ]), center: lit, startRadius: 0, endRadius: body * 1.4))

    // A fita: uma pincelada que afina de uma ponta à outra, escura no meio e com um fio claro
    // ao lado, como na prancha 10. Gira dentro da esfera.
    var inner = layer
    inner.clip(to: disc(body))
    inner.translateBy(x: center.x, y: center.y)
    inner.rotate(by: .radians(orb.spin))
    let half = body
    inner.translateBy(x: -0.1 * half, y: -0.14 * half)
    let swoosh = Self.swoosh(
      from: CGPoint(x: 0.5 * half, y: -0.8 * half),
      control1: CGPoint(x: 0.62 * half, y: -0.1 * half),
      control2: CGPoint(x: 0.3 * half, y: 0.5 * half), to: CGPoint(x: -0.2 * half, y: 0.46 * half),
      tail: 0.09 * half, head: 0.3 * half)
    inner.fill(swoosh, with: .color(.black.opacity(0.62 * orb.ribbon)))
    var glint = inner
    glint.translateBy(x: 0.14 * half, y: 0.1 * half)
    glint.clip(to: disc(body * 0.96, at: CGPoint(x: -0.14 * half, y: -0.1 * half)))
    glint.fill(
      Self.swoosh(
        from: CGPoint(x: 0.5 * half, y: -0.8 * half),
        control1: CGPoint(x: 0.62 * half, y: -0.1 * half),
        control2: CGPoint(x: 0.3 * half, y: 0.5 * half),
        to: CGPoint(x: -0.2 * half, y: 0.46 * half),
        tail: 0.04 * half, head: 0.12 * half),
      with: .linearGradient(
        Gradient(colors: [
          Color.white.opacity(0.25 * orb.ribbon), Color.white.opacity(0.9 * orb.ribbon),
        ]), startPoint: CGPoint(x: 0.4 * half, y: -0.8 * half),
        endPoint: CGPoint(x: 0, y: 0.5 * half)))

    // Brilho no alto à esquerda e sombra de volume embaixo à direita.
    var shine = layer
    shine.clip(to: disc(body))
    shine.fill(
      Path(
        ellipseIn: CGRect(
          x: center.x - body * 0.7, y: center.y - body * 0.85, width: body * 0.95,
          height: body * 0.55)),
      with: .radialGradient(
        Gradient(colors: [.white.opacity(0.32), .clear]),
        center: CGPoint(x: center.x - body * 0.22, y: center.y - body * 0.58), startRadius: 0,
        endRadius: body * 0.55))
    shine.fill(
      disc(body),
      with: .radialGradient(
        Gradient(colors: [.clear, .black.opacity(0.38)]),
        center: CGPoint(x: center.x - body * 0.2, y: center.y - body * 0.25),
        startRadius: body * 0.5, endRadius: body * 1.5))
  }
}

/// O balão da marca, do SVG `timbro-icone-escuro.svg`, no quadrado de 46 pt.
nonisolated struct BubbleShape: Shape {
  func path(in rect: CGRect) -> Path {
    let scale = min(rect.width, rect.height) / 100
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
      CGPoint(x: rect.minX + x * scale, y: rect.minY + y * scale)
    }
    var path = Path()
    path.move(to: point(31, 10))
    path.addLine(to: point(67, 10))
    path.addCurve(to: point(92, 35), control1: point(82, 10), control2: point(92, 20))
    path.addLine(to: point(92, 54))
    path.addCurve(to: point(71, 80), control1: point(92, 68), control2: point(84, 78))
    path.addLine(to: point(58, 92))
    path.addCurve(to: point(50.5, 89), control1: point(55.2, 94.6), control2: point(50.5, 92.8))
    path.addLine(to: point(50.5, 81))
    path.addLine(to: point(31, 81))
    path.addCurve(to: point(8, 57), control1: point(16.2, 81), control2: point(8, 71.4))
    path.addLine(to: point(8, 34))
    path.addCurve(to: point(31, 10), control1: point(8, 19.4), control2: point(16.6, 10))
    path.closeSubpath()
    return path
  }
}
