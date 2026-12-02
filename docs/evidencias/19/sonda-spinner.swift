// Compara, fora do app, três jeitos de girar o spinner de **Preparando** (acabamento P6): o
// `TimelineView` a 30 quadros por segundo de antes, o `repeatForever` aplicado e, como referência,
// uma `CABasicAnimation` num `CAShapeLayer`. Mostra uma janelinha de 60 pt no canto da tela.
//
//   swiftc -O -parse-as-library docs/evidencias/19/sonda-spinner.swift -o /tmp/sonda
//   /tmp/sonda timeline 22     # ou repeat, ou coreanimation; o número é a duração em segundos
//
// Durante a execução, meça por fora o tempo de CPU (`ps -o time= -p <pid>`) e amostre a thread
// principal (`sample <pid> 7`). Ao sair, diz quantas vezes o corpo do spinner foi avaliado.
import AppKit
import SwiftUI

struct Arc: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.addArc(
      center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2,
      startAngle: .degrees(-60), endAngle: .degrees(215), clockwise: false)
    return path
  }
}

@MainActor var bodyCount = 0

private let size: CGFloat = 18
private let stroke = StrokeStyle(lineWidth: 1.6, lineCap: .round)

struct TimelineSpinner: View {
  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 30)) { context in
      let _ = (bodyCount += 1)
      let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
      Arc().stroke(.white, style: stroke)
        .frame(width: size - 1.6, height: size - 1.6)
        .rotationEffect(.degrees(turn * 360))
        .frame(width: size, height: size)
    }
  }
}

struct RepeatSpinner: View {
  @State private var isSpinning = false

  var body: some View {
    let _ = (bodyCount += 1)
    Arc().stroke(.white, style: stroke)
      .frame(width: size - 1.6, height: size - 1.6)
      .animation(isSpinning ? .linear(duration: 1).repeatForever(autoreverses: false) : nil) {
        $0.rotationEffect(.degrees(isSpinning ? 360 : 0))
      }
      .frame(width: size, height: size)
      .onAppear { isSpinning = true }
  }
}

final class RingView: NSView {
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    let ring = CAShapeLayer()
    ring.frame = CGRect(x: 0, y: 0, width: size, height: size)
    let path = CGMutablePath()
    path.addArc(
      center: CGPoint(x: size / 2, y: size / 2), radius: (size - 1.6) / 2,
      startAngle: -.pi / 3, endAngle: .pi * 215 / 180, clockwise: false)
    ring.path = path
    ring.fillColor = nil
    ring.strokeColor = NSColor.white.cgColor
    ring.lineWidth = 1.6
    ring.lineCap = .round
    layer?.addSublayer(ring)
    let spin = CABasicAnimation(keyPath: "transform.rotation.z")
    spin.fromValue = 0
    spin.toValue = -2 * Double.pi
    spin.duration = 1
    spin.repeatCount = .infinity
    ring.add(spin, forKey: "spin")
  }

  required init?(coder: NSCoder) { fatalError() }
}

struct CoreAnimationSpinner: NSViewRepresentable {
  func makeNSView(context: Context) -> RingView { RingView(frame: .zero) }
  func updateNSView(_ view: RingView, context: Context) {}
}

struct Root: View {
  let kind: String

  var body: some View {
    ZStack {
      Color(white: 0.08)
      switch kind {
      case "timeline": TimelineSpinner()
      case "repeat": RepeatSpinner()
      case "coreanimation": CoreAnimationSpinner().frame(width: size, height: size)
      default: EmptyView()
      }
    }
    .frame(width: 60, height: 60)
  }
}

@main
struct Probe {
  static func main() {
    let kind = CommandLine.arguments.dropFirst().first ?? "repeat"
    let seconds = CommandLine.arguments.dropFirst(2).first.flatMap(Double.init) ?? 20
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let screen = NSScreen.main!.visibleFrame
    let window = NSPanel(
      contentRect: CGRect(x: screen.minX + 10, y: screen.minY + 10, width: 60, height: 60),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    window.level = .floating
    window.contentView = NSHostingView(rootView: Root(kind: kind))
    window.orderFrontRegardless()
    // Conta só depois de a janela assentar.
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
      MainActor.assumeIsolated { bodyCount = 0 }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
      MainActor.assumeIsolated {
        print("\(kind): corpo avaliado \(bodyCount) vezes em \(seconds - 1.5) s")
        exit(0)
      }
    }
    app.run()
  }
}
