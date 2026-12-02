#if DEBUG
  import AppKit
  import SwiftUI
  import TimbroKit

  /// `Timbro --render-icons <pasta> [escala]`: desenha os cinco formatos em cada pose, com e sem
  /// Reduzir Movimento, e uma folha de contato da amplitude simulada por formato, em PNGs fora da
  /// tela. Sem permissão de gravação de tela: é a evidência visual do ticket 17.
  @MainActor
  enum IconDebugRender {
    static let poses: [(pose: IconPose, label: String)] = [
      (.idle, "Repouso"), (.recording, "Gravando"), (.paused, "Pausado"),
      (.processing, "Processando"), (.writing, "Escrevendo"), (.done, "Salvo"), (.failed, "Falha"),
    ]

    static func run(into directory: String, scale: Double) {
      let folder = URL(fileURLWithPath: directory, isDirectory: true)
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      write(
        PoseGrid(reduceMotion: false), to: folder.appending(path: "01-estilos-e-poses.png"), scale)
      write(
        PoseGrid(reduceMotion: true), to: folder.appending(path: "02-reduzir-movimento.png"), scale)
      for (offset, style) in IconStyle.allCases.enumerated() {
        let name = String(format: "%02d-amplitude-%@.png", 3 + offset, style.rawValue)
        write(AmplitudeSheet(style: style), to: folder.appending(path: name), scale)
      }
      Log.ui.info("Ícones desenhados em arquivos")
    }

    /// Os números de um quadro de cada pose, escolhidos à mão para o PNG.
    static func input(for pose: IconPose, reduceMotion: Bool) -> IconMotionInput {
      switch pose {
      case .recording:
        IconMotionInput(
          pose: pose, time: 0.4, level: 0.72, trail: [0.72, 0.5, 0.86, 0.38, 0.62, 0.3],
          reduceMotion: reduceMotion)
      default:
        IconMotionInput(pose: pose, time: 0.35, reduceMotion: reduceMotion)
      }
    }

    /// O medidor andando a 30 Hz sobre a fala simulada, lido nos instantes de `times`.
    static func simulatedFrames(at times: [Double]) -> [(
      time: Double, level: Float, trail: [Float]
    )] {
      var meter = IconAmplitudeMeter()
      var clock = 0.0
      var frames: [(Double, Float, [Float])] = []
      for time in times {
        while clock < time {
          meter.advance(to: clock, target: SimulatedAmplitude.level(at: clock))
          clock += 1.0 / 30
        }
        meter.advance(to: time, target: SimulatedAmplitude.level(at: time))
        clock = max(clock, time + 1.0 / 30)
        frames.append((time, meter.level, meter.trail))
      }
      return frames
    }

    static func write(_ view: some View, to url: URL, _ scale: Double) {
      let renderer = ImageRenderer(content: view)
      renderer.scale = scale
      guard
        let image = renderer.cgImage,
        let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
      else {
        Log.ui.error("Não consegui desenhar os ícones")
        return
      }
      try? data.write(to: url)
    }
  }

  /// Uma linha por formato, uma coluna por pose.
  private struct PoseGrid: View {
    var reduceMotion: Bool

    var body: some View {
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 0) {
          Color.clear.frame(width: 84, height: 14)
          ForEach(IconDebugRender.poses, id: \.label) { entry in
            Text(entry.label)
              .font(.system(size: 11, weight: .medium))
              .foregroundStyle(.black.opacity(0.6))
              .frame(width: 100)
          }
        }
        ForEach(IconStyle.allCases) { style in
          HStack(spacing: 0) {
            Text(style.title)
              .font(.system(size: 12, weight: .semibold))
              .foregroundStyle(.black.opacity(0.75))
              .frame(width: 84, alignment: .leading)
            ForEach(IconDebugRender.poses, id: \.label) { entry in
              IconComposite(style: style, pose: entry.pose) {
                StaticGlyph(
                  style: style,
                  input: IconDebugRender.input(for: entry.pose, reduceMotion: reduceMotion))
              }
              .frame(width: 100, height: 64)
            }
          }
        }
        Text(reduceMotion ? "Reduzir Movimento: poses fixas" : "Quadros de uma pose de cada vez")
          .font(.system(size: 10))
          .foregroundStyle(.black.opacity(0.45))
          .padding(.top, 4)
      }
      .padding(20)
      .background(Color(hex: 0xD9D9D9))
    }
  }

  /// Dezesseis quadros da gravação com a fala simulada: uma frase e a pausa depois dela.
  private struct AmplitudeSheet: View {
    var style: IconStyle

    private let times = (1...16).map { Double($0) * 0.2 }

    var body: some View {
      let frames = IconDebugRender.simulatedFrames(at: times)
      VStack(alignment: .leading, spacing: 10) {
        Text("\(style.title) · gravando com amplitude simulada (um quadro a cada 0,2 s)")
          .font(.system(size: 11, weight: .medium))
          .foregroundStyle(.black.opacity(0.65))
        ForEach(0..<2, id: \.self) { row in
          HStack(spacing: 0) {
            ForEach(0..<8, id: \.self) { column in
              let frame = frames[row * 8 + column]
              VStack(spacing: 2) {
                IconComposite(style: style, pose: .recording) {
                  StaticGlyph(
                    style: style,
                    input: IconMotionInput(
                      pose: .recording, time: frame.time, level: frame.level, trail: frame.trail))
                }
                .frame(width: 100, height: 64)
                Text(String(format: "%.1f s · %.0f%%", frame.time, frame.level * 100))
                  .font(.system(size: 9).monospacedDigit())
                  .foregroundStyle(.black.opacity(0.5))
              }
            }
          }
        }
      }
      .padding(20)
      .background(Color(hex: 0xD9D9D9))
    }
  }
#endif
