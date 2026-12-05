import SwiftUI
import TimbroKit

/// Prancha 03 · Preparando Markdown (Figma 6-101), com o progresso real da transcrição. Numa
/// **Transcrever de novo** (ticket 43), diz o motor e ganha **Cancelar**.
struct PreparingScreen: View {
  let step: ProcessingStep
  let progress: Double
  var retranscribingWith: String? = nil
  var cancel: Action = {}

  static func height(retranscribing: Bool) -> CGFloat { retranscribing ? 181 : 153 }

  private var overall: Double { PanelScreen.overallProgress(step: step, progress: progress) }

  private var title: String {
    retranscribingWith == nil ? "Preparando transcrição" : "Transcrevendo de novo"
  }

  private var detail: String {
    switch step {
    case .transcribingInCloud: "Enviando o áudio e transcrevendo na nuvem."
    case .transcribing:
      retranscribingWith.map { "Ouvindo a reunião outra vez: \($0)." }
        ?? "Transcrevendo a sua voz no Mac."
    case .separatingVoices: "Separando as vozes dos participantes."
    case .writingMarkdown:
      retranscribingWith == nil ? "Salvando a reunião como Markdown." : "Salvando a nova versão."
    }
  }

  /// Com o arquivo sendo gravado, não há mais o que cancelar.
  private var canCancel: Bool { step != .writingMarkdown }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 13) {
        ProgressSpinner(size: 18)
        Text(title)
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

      if retranscribingWith != nil {
        Button(action: cancel) { Text("Cancelar") }
          .buttonStyle(LinkButtonStyle())
          .panelKeys(ringRadius: 4, cancel)
          .accessibilityLabel("Cancelar a nova transcrição")
          .accessibilityHint("A transcrição anterior continua salva")
          .padding(.top, 14)
          .disabled(!canCancel)
          .opacity(canCancel ? 1 : 0)
          .accessibilityHidden(!canCancel)
      }
    }
    .padding(.horizontal, Metrics.Status.padding)
    .padding(.top, 18)
    .frame(
      width: Metrics.Status.width, height: Self.height(retranscribing: retranscribingWith != nil),
      alignment: .topLeading
    )
    .environment(\.panelStyle, .roomy)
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
