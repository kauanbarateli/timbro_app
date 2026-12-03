import AppKit
import QuartzCore
import SwiftUI

/// Anel aberto, do indicador de progresso do quadro "Preparando transcrição".
nonisolated struct SpinnerArc: Shape {
  static let lineWidth: CGFloat = 1.6

  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.addArc(
      center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2,
      startAngle: .degrees(-60), endAngle: .degrees(215), clockwise: false)
    return path
  }
}

/// Indicador de que algo está em andamento. Gira, uma volta por segundo; com Reduzir Movimento,
/// fica parado. Quem gira é o Core Animation (`SpinnerRingView`): a rotação roda no servidor de
/// desenho do macOS, sem ocupar a thread principal, onde o `repeatForever` do SwiftUI interpolava o
/// ângulo a cada quadro (acabamento P6 do ticket 19; a medida está na evidência).
struct ProgressSpinner: View {
  var size: CGFloat = 17
  @Environment(\.iconReduceMotion) private var reduceMotion
  @Environment(\.isOffscreenRender) private var isOffscreenRender

  var body: some View {
    Group {
      if isOffscreenRender {
        // O `ImageRenderer` das capturas não desenha vistas do AppKit: o mesmo anel, parado.
        SpinnerArc()
          .stroke(.white, style: StrokeStyle(lineWidth: SpinnerArc.lineWidth, lineCap: .round))
          .frame(width: size - SpinnerArc.lineWidth, height: size - SpinnerArc.lineWidth)
      } else {
        SpinnerRing(side: size, isSpinning: !reduceMotion)
      }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

private struct SpinnerRing: NSViewRepresentable {
  let side: CGFloat
  let isSpinning: Bool

  func makeNSView(context: Context) -> SpinnerRingView {
    let view = SpinnerRingView(frame: CGRect(x: 0, y: 0, width: side, height: side))
    view.isSpinning = isSpinning
    return view
  }

  func updateNSView(_ view: SpinnerRingView, context: Context) {
    view.isSpinning = isSpinning
  }

  func sizeThatFits(
    _ proposal: ProposedViewSize, nsView: SpinnerRingView, context: Context
  ) -> CGSize? {
    CGSize(width: side, height: side)
  }
}

/// O anel numa `CAShapeLayer`, girada por uma `CABasicAnimation` que se repete sem fim.
final class SpinnerRingView: NSView {
  private static let spinKey = "spin"
  private let ring = CAShapeLayer()

  var isSpinning = false {
    didSet { updateSpin() }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    ring.fillColor = nil
    ring.strokeColor = .white
    ring.lineWidth = SpinnerArc.lineWidth
    ring.lineCap = .round
    layer?.addSublayer(ring)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("O spinner não vem de um arquivo de interface") }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func layout() {
    super.layout()
    // Sem a transação, o Core Animation animaria a mudança de lugar da camada.
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    ring.frame = bounds
    ring.path = Self.arc(side: min(bounds.width, bounds.height))
    CATransaction.commit()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    updateScale()
    // Uma vista tirada da janela pode perder a animação: ao voltar, o giro é posto de novo.
    updateSpin()
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    updateScale()
  }

  private func updateScale() {
    ring.contentsScale = window?.backingScaleFactor ?? 2
  }

  private func updateSpin() {
    guard isSpinning else {
      ring.removeAnimation(forKey: Self.spinKey)
      return
    }
    guard ring.animation(forKey: Self.spinKey) == nil else { return }
    let spin = CABasicAnimation(keyPath: "transform.rotation.z")
    spin.fromValue = 0
    // Na camada o y é para cima: o ângulo negativo gira no sentido do relógio.
    spin.toValue = -2 * Double.pi
    spin.duration = 1
    spin.timingFunction = CAMediaTimingFunction(name: .linear)
    spin.repeatCount = .infinity
    spin.isRemovedOnCompletion = false
    ring.add(spin, forKey: Self.spinKey)
  }

  /// O arco de `SpinnerArc`, desenhado com o y para baixo, posto na camada, que tem o y para cima.
  private static func arc(side: CGFloat) -> CGPath {
    // O quadro do anel fica meia espessura para dentro do quadrado, e o SwiftUI arredonda as bordas
    // dele: em 18 pt o raio sai 8 pt, e não 8,2. Com a mesma conta, o anel é o das capturas.
    let low = (SpinnerArc.lineWidth / 2).rounded()
    let high = (side - SpinnerArc.lineWidth / 2).rounded()
    var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: side)
    let path = SpinnerArc().path(in: CGRect(x: low, y: low, width: high - low, height: high - low))
      .cgPath
    return path.copy(using: &flip) ?? path
  }
}

#if DEBUG
  extension SpinnerRingView {
    /// O spinner que há numa árvore de vistas, para o `dump-state`: o giro é do Core Animation e não
    /// aparece nas capturas por `cacheDisplay`, que desenham a camada parada. `angle` é o ângulo, em
    /// graus, que a tela mostra neste instante.
    static func debugInfo(in view: NSView?) -> [String: Any] {
      guard let spinner = find(in: view) else { return [:] }
      let shown = spinner.ring.presentation()?.value(forKeyPath: "transform.rotation.z")
      return [
        "isSpinning": spinner.ring.animation(forKey: spinKey) != nil,
        "angle": ((shown as? Double) ?? 0) * 180 / .pi,
      ]
    }

    private static func find(in view: NSView?) -> SpinnerRingView? {
      guard let view else { return nil }
      if let spinner = view as? SpinnerRingView { return spinner }
      return view.subviews.lazy.compactMap { find(in: $0) }.first
    }
  }
#endif
