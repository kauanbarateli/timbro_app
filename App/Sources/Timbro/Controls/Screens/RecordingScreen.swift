import SwiftUI
import TimbroKit

/// Prancha 03 · Gravação em andamento (Figma 6-97).
struct RecordingScreen: View {
  let elapsed: PanelScreen.Elapsed
  let actions: ControlsActions
  @FocusState private var primaryFocused: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 8) {
        Circle().fill(.white).frame(width: 7, height: 7)
        Text("Gravando")
          .font(.system(size: 12.5))
          .foregroundStyle(.white)
      }
      .accessibilityElement(children: .combine)

      HStack(alignment: .center, spacing: 0) {
        ElapsedCounter(elapsed: elapsed)
        Spacer(minLength: 8)
        AudioLinesGlyph(color: Palette.waveformGray)
          .scaleEffect(1.5)
          .frame(width: 30, height: 27)
          .padding(.trailing, 10)
      }
      .padding(.top, 15)

      SourceIndicators()
        .padding(.top, 14)

      LinkRow()
        .padding(.top, 3)

      Spacer(minLength: 0)

      HStack(spacing: PanelStyle.roomy.buttonSpacing) {
        Button(action: actions.stopRecording) {
          Text("Encerrar gravação")
        }
        .buttonStyle(PrimaryButtonStyle())
        .panelKeys(actions.stopRecording)
        .panelPrimaryFocus($primaryFocused)

        Button(action: actions.pauseRecording) {
          PauseGlyph()
            .stroke(.white, style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
            .frame(width: 9, height: 11.5)
        }
        .buttonStyle(SquareButtonStyle())
        .panelKeys(actions.pauseRecording)
        .accessibilityLabel("Pausar gravação")
      }
      .padding(.bottom, 21)
    }
    .padding(.horizontal, Metrics.Status.padding)
    .padding(.top, 19)
    .frame(
      width: Metrics.Status.width, height: Metrics.Status.recordingHeight, alignment: .topLeading
    )
    .environment(\.panelStyle, .roomy)
  }
}

/// O contador `HH:MM:SS`. Corre sozinho a partir do início, ou fica num valor fixo.
struct ElapsedCounter: View {
  let elapsed: PanelScreen.Elapsed
  /// O que o VoiceOver diz antes do tempo. "Gravando" no painel Gravando.
  var spokenState = "Gravando"

  var body: some View {
    Group {
      switch elapsed {
      case .since(let start):
        TimelineView(.periodic(from: start, by: 1)) { context in
          counter(context.date.timeIntervalSince(start))
        }
      case .fixed(let seconds):
        counter(seconds)
      }
    }
  }

  private func counter(_ seconds: TimeInterval) -> some View {
    let text = ElapsedFormat.hoursMinutesSeconds(seconds)
    return Text(text)
      .font(.system(size: 32, weight: .regular, design: .monospaced))
      .foregroundStyle(.white)
      .contentTransition(.identity)
      .accessibilityLabel("\(spokenState), \(Self.spoken(seconds))")
  }

  /// "12 minutos e 48 segundos", para o VoiceOver.
  static func spoken(_ seconds: TimeInterval) -> String {
    let total = max(Int(seconds.isFinite ? seconds : 0), 0)
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let secs = total % 60
    var parts: [String] = []
    if hours > 0 { parts.append("\(hours) \(hours == 1 ? "hora" : "horas")") }
    if minutes > 0 { parts.append("\(minutes) \(minutes == 1 ? "minuto" : "minutos")") }
    if secs > 0 || parts.isEmpty { parts.append("\(secs) \(secs == 1 ? "segundo" : "segundos")") }
    return parts.joined(separator: " e ")
  }
}
