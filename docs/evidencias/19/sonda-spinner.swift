// Compara, fora do app, jeitos de girar o spinner de **Preparando** (acabamento P6): o
// `TimelineView` a 30 quadros por segundo, o `repeatForever` que veio depois e uma
// `CABasicAnimation` num `CAShapeLayer`. Mostra uma janelinha de 60 pt no canto da tela, sem tomar o
// teclado.
//
//   swiftc -O -parse-as-library docs/evidencias/19/sonda-spinner.swift -o /tmp/sonda
//   /tmp/sonda timeline 22     # ou repeat, ou coreanimation; o número é a duração em segundos
//
// Compilada junto do código do app, ganha o `ProgressSpinner` de verdade: `app` (na mesma janela
// dos outros), `app-painel` (com a sombra, a escala e a opacidade do painel), `app-parado` (com
// `TIMBRO_REDUCE_MOTION=1`) e `compare <pasta>`, que desenha o anel parado do SwiftUI e o do Core
// Animation e conta os pixels diferentes.
//
//   swiftc -O -parse-as-library -swift-version 6 -default-isolation MainActor -D SONDA_APP -D DEBUG \
//     App/Sources/Timbro/Controls/ProgressSpinner.swift App/Sources/Timbro/Controls/PanelStyle.swift \
//     App/Sources/Timbro/FloatingIcon/ReduceMotionOverride.swift docs/evidencias/19/sonda-spinner.swift \
//     -o /tmp/sonda
//
// Durante a execução, meça por fora o tempo de CPU (`ps -o time= -p <pid>`) e amostre a thread
// principal (`sample <pid> 7`). Ao sair, diz quantas vezes o corpo do spinner foi avaliado (os do
// app não contam) e, nos do app, o ângulo que a tela mostrava a cada quarto de segundo.
import AppKit
import SwiftUI

nonisolated struct Arc: Shape {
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
      #if SONDA_APP
        case "app", "app-parado": ProgressSpinner(size: size)
        case "app-painel":
          ProgressSpinner(size: size)
            .padding(8)
            .background(Color(white: 0.08), in: .rect(cornerRadius: 9))
            .compositingGroup()
            .shadow(color: .black.opacity(0.2), radius: 12, x: 0, y: 8)
            .scaleEffect(1)
            .opacity(1)
      #endif
      default: EmptyView()
      }
    }
    .frame(width: 60, height: 60)
    #if SONDA_APP
      .reduceMotionOverride()
    #endif
  }
}

#if SONDA_APP
  /// Desenha o anel parado do SwiftUI (o das capturas) e o do Core Animation, os dois a 2x sobre o
  /// painel, grava os PNGs e conta os pixels que diferem em mais de 32 níveis.
  @MainActor
  func compare(into folder: URL) {
    let background = Color(.sRGB, red: 0x15 / 255.0, green: 0x15 / 255.0, blue: 0x15 / 255.0)
    let renderer = ImageRenderer(
      content: ZStack {
        background
        SpinnerArc()
          .stroke(.white, style: StrokeStyle(lineWidth: SpinnerArc.lineWidth, lineCap: .round))
          .frame(width: size - SpinnerArc.lineWidth, height: size - SpinnerArc.lineWidth)
      }
      .frame(width: size, height: size))
    renderer.scale = 2
    let swiftUI = renderer.cgImage!

    let window = NSWindow(
      contentRect: CGRect(x: -3000, y: -3000, width: size, height: size),
      styleMask: [.borderless], backing: .buffered, defer: false)
    let view = SpinnerRingView(frame: CGRect(x: 0, y: 0, width: size, height: size))
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    let side = Int(size * 2)
    let context = CGContext(
      data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(srgbRed: 0x15 / 255.0, green: 0x15 / 255.0, blue: 0x15 / 255.0, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: side, height: side))
    context.scaleBy(x: 2, y: 2)
    view.layer!.render(in: context)
    let coreAnimation = context.makeImage()!

    func bytes(_ image: CGImage) -> [UInt8] {
      var buffer = [UInt8](repeating: 0, count: side * side * 4)
      let target = CGContext(
        data: &buffer, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      target.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
      return buffer
    }
    let a = bytes(swiftUI)
    let b = bytes(coreAnimation)
    var different = 0
    var biggest = 0
    var ink = 0
    for pixel in 0..<(side * side) {
      let delta = (0..<3).map { abs(Int(a[pixel * 4 + $0]) - Int(b[pixel * 4 + $0])) }.max()!
      biggest = max(biggest, delta)
      if delta > 32 { different += 1 }
      if a[pixel * 4] > 64 { ink += 1 }
    }
    for (name, image) in [("spinner-swiftui", swiftUI), ("spinner-coreanimation", coreAnimation)] {
      let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
      try? data.write(to: folder.appending(path: "\(name).png"))
    }
    print("compare: \(side)×\(side) px, anel com \(ink) pixels; diferentes (> 32 níveis): \(different); maior diferença: \(biggest)")
  }
#endif

@main
struct Probe {
  static func main() {
    let kind = CommandLine.arguments.dropFirst().first ?? "repeat"
    let seconds = CommandLine.arguments.dropFirst(2).first.flatMap(Double.init) ?? 20
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    #if SONDA_APP
      if kind == "compare" {
        compare(into: URL(filePath: CommandLine.arguments[2]))
        exit(0)
      }
    #endif
    let screen = NSScreen.main!.visibleFrame
    let window = NSPanel(
      contentRect: CGRect(x: screen.minX + 10, y: screen.minY + 10, width: 60, height: 60),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    window.level = .floating
    window.ignoresMouseEvents = true
    window.contentView = NSHostingView(rootView: Root(kind: kind))
    window.orderFrontRegardless()
    // Conta só depois de a janela assentar.
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
      MainActor.assumeIsolated { bodyCount = 0 }
    }
    #if SONDA_APP
      if kind.hasPrefix("app") {
        // Quatro leituras, um quarto de segundo entre elas: girando, o ângulo anda 90° por vez.
        for step in 0..<4 {
          DispatchQueue.main.asyncAfter(deadline: .now() + 1.5 + Double(step) * 0.25) {
            MainActor.assumeIsolated {
              let info = SpinnerRingView.debugInfo(in: window.contentView)
              let angle = info["angle"] as? Double ?? .nan
              print("\(kind): giro posto=\(info["isSpinning"] ?? "?"), ângulo \(Int(angle.rounded()))°")
            }
          }
        }
      }
    #endif
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
      MainActor.assumeIsolated {
        print("\(kind): corpo avaliado \(bodyCount) vezes em \(seconds - 1.5) s")
        exit(0)
      }
    }
    app.run()
  }
}
