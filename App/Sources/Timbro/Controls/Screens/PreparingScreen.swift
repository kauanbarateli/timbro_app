import SwiftUI
import TimbroKit

/// Prancha 03 · Preparando Markdown (Figma 6-101), com o progresso real da transcrição.
struct PreparingScreen: View {
  let step: ProcessingStep
  let progress: Double

  private var overall: Double { PanelScreen.overallProgress(step: step, progress: progress) }

  private var detail: String {
    switch step {
    case .transcribingInCloud: "Enviando o áudio e transcrevendo na nuvem."
    case .transcribing: "Transcrevendo a sua voz no Mac."
    case .separatingVoices: "Separando as vozes dos participantes."
    case .writingMarkdown: "Salvando a reunião como Markdown."
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 13) {
        ProgressSpinner(size: 18)
        Text("Preparando transcrição")
          .font(.system(size: 17.5))
          .foregroundStyle(.white)
          .accessibilityAddTraits(.isHeader)
      }

      Text(detail)
        .font(.system(size: 13.5))
        .foregroundStyle(Palette.secondaryText)
        .padding(.top, 25)

      ProgressBar(fraction: overall)
        .padding(.top, 34)
        .accessibilityElement()
        .accessibilityLabel("Progresso da transcrição")
        .accessibilityValue("\(Int((overall * 100).rounded())) por cento")
    }
    .padding(.horizontal, Metrics.Status.padding)
    .padding(.top, 18)
    .frame(width: Metrics.Status.width, height: 153, alignment: .topLeading)
  }
}

private struct ProgressBar: View {
  let fraction: Double
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        Capsule().fill(Palette.progressTrack)
        Capsule().fill(.white)
          .frame(width: max(4, geometry.size.width * min(max(fraction, 0), 1)))
      }
    }
    .frame(height: 4)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: fraction)
  }
}
