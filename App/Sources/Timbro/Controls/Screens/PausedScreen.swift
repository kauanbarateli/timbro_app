import SwiftUI
import TimbroKit

/// Prancha 03 · Gravação pausada (Figma 6-99). Mesma estrutura do painel Gravando: o contador fica
/// parado onde a pausa começou, o botão de pausa vira **Continuar**, e o texto de baixo diz de
/// quais fontes é a pausa e, quando veio do repouso do Mac, por quê.
struct PausedScreen: View {
  let elapsed: TimeInterval
  let reason: PauseReason
  let actions: ControlsActions

  @Environment(MeetingAudioChoice.self) private var meetingAudio
  @FocusState private var primaryFocused: Bool

  var body: some View {
    let summary = PauseSummary(sourceApp: meetingAudio.activeApp, reason: reason)
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 8) {
        // O ponto cheio de "Gravando" vira um anel: a gravação está parada.
        Circle().strokeBorder(.white, lineWidth: 1).frame(width: 7, height: 7)
        Text("Gravação pausada")
          .font(.system(size: 12.5))
          .foregroundStyle(.white)
      }
      .accessibilityElement(children: .combine)

      HStack(alignment: .center, spacing: 0) {
        ElapsedCounter(elapsed: .fixed(elapsed), spokenState: summary.spokenState)
          .opacity(0.72)
        Spacer(minLength: 8)
        AudioLinesGlyph(color: Palette.waveformGray.opacity(0.5))
          .scaleEffect(1.5)
          .frame(width: 30, height: 27)
          .padding(.trailing, 10)
      }
      .padding(.top, 15)

      Text(summary.subtitle)
        .font(.system(size: 11))
        .foregroundStyle(Palette.secondaryText)
        .lineLimit(1)
        .padding(.top, 14)

      // Pausa vinda do repouso: o motivo ocupa a linha do vínculo, que volta quando a pessoa pausa.
      // No mesmo cinza da linha de cima: a explicação não pode pesar mais que o estado.
      if let detail = summary.detail {
        Text(detail)
          .font(.system(size: 11))
          .foregroundStyle(Palette.secondaryText)
          .lineLimit(1)
          .padding(.top, 3)
      } else {
        LinkRow()
          .padding(.top, 3)
      }

      Spacer(minLength: 0)

      HStack(spacing: PanelStyle.roomy.buttonSpacing) {
        Button(action: actions.stopRecording) {
          Text("Encerrar gravação")
        }
        .buttonStyle(PrimaryButtonStyle())
        .panelKeys(actions.stopRecording)
        .panelPrimaryFocus($primaryFocused)

        Button(action: actions.resumeRecording) {
          PlayGlyph()
            .fill(.white)
            .frame(width: 10, height: 11.5)
        }
        .buttonStyle(SquareButtonStyle())
        .panelKeys(actions.resumeRecording)
        .accessibilityLabel("Continuar gravação")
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

/// O triângulo de **Continuar**, com os cantos arredondados do traço do botão de pausa.
nonisolated struct PlayGlyph: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    let radius: CGFloat = 1.6
    let top = CGPoint(x: rect.minX, y: rect.minY)
    let bottom = CGPoint(x: rect.minX, y: rect.maxY)
    let tip = CGPoint(x: rect.maxX, y: rect.midY)
    path.move(to: CGPoint(x: top.x, y: top.y + radius))
    path.addArc(tangent1End: top, tangent2End: tip, radius: radius)
    path.addArc(tangent1End: tip, tangent2End: bottom, radius: radius)
    path.addArc(tangent1End: bottom, tangent2End: top, radius: radius)
    path.closeSubpath()
    return path
  }
}
