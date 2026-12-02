import SwiftUI
import TimbroKit

/// Os indicadores das fontes do painel **Gravando** (prancha 03): "Microfone e áudio da reunião
/// ativos", ou o aviso de que a reunião está muda. Fica numa view própria, separada do vínculo com
/// a reunião, que outra parte do painel mostra.
struct SourceIndicators: View {
  @Environment(MeetingAudioChoice.self) private var meetingAudio

  var body: some View {
    let summary = RecordingSourcesSummary(
      sourceApp: meetingAudio.activeApp, warning: meetingAudio.warning)
    HStack(spacing: 6) {
      Text(summary.subtitle)
        .font(.system(size: 11))
        .foregroundStyle(Palette.secondaryText)
      if let alert = summary.alert {
        Image(systemName: "exclamationmark.circle")
          .font(.system(size: 10.5))
          .foregroundStyle(.white)
          .accessibilityHidden(true)
        Text(alert)
          .font(.system(size: 11))
          .foregroundStyle(.white)
      }
    }
    .lineLimit(1)
    .help(summary.help ?? "")
    .accessibilityElement(children: .combine)
  }
}
