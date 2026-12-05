import SwiftUI
import TimbroKit

/// A escolha do motor de **Transcrever de novo…** (ticket 43), no lugar do arquivo salvo. Não está
/// nas pranchas: segue o layout da prancha 03.
struct RetranscriptionChoiceScreen: View {
  let options: [RetranscriptionOption]
  let choose: @MainActor (RetranscriptionChoice) -> Void
  let back: Action
  @FocusState private var primaryFocused: Bool

  static let explanation =
    "O texto novo vira a próxima versão do arquivo. Os nomes e as falas movidas continuam."

  private static let rowHeight: CGFloat = 44
  private static let rowSpacing: CGFloat = 6

  static func height(options: Int) -> CGFloat {
    143 + CGFloat(options) * rowHeight + CGFloat(max(options - 1, 0)) * rowSpacing
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 13) {
        Image(systemName: "waveform")
          .font(.system(size: 15.5, weight: .regular))
          .foregroundStyle(.white)
          .frame(width: 18)
          .accessibilityHidden(true)
        Text("Transcrever de novo")
          .font(.system(size: 17.5))
          .foregroundStyle(.white)
          .accessibilityAddTraits(.isHeader)
      }

      Text(Self.explanation)
        .font(.system(size: 11.5))
        .foregroundStyle(Palette.secondaryText)
        .lineSpacing(2)
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 12)

      VStack(spacing: Self.rowSpacing) {
        ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
          row(option, isFirst: index == 0)
        }
      }
      .padding(.top, 14)

      Spacer(minLength: 0)

      Button(action: back) {
        HStack(spacing: 4) {
          Image(systemName: "chevron.left").font(.system(size: 8, weight: .semibold))
            .accessibilityHidden(true)
          Text("Voltar")
        }
      }
      .buttonStyle(LinkButtonStyle())
      .panelKeys(ringRadius: 4, back)
      .padding(.bottom, 18)
    }
    .padding(.horizontal, Metrics.Status.padding)
    .padding(.top, 18)
    .frame(
      width: Metrics.Status.width, height: Self.height(options: options.count),
      alignment: .topLeading
    )
    .environment(\.panelStyle, .roomy)
  }

  @ViewBuilder
  private func row(_ option: RetranscriptionOption, isFirst: Bool) -> some View {
    let action: Action = { choose(option.choice) }
    let button = Button(action: action) { RetranscriptionOptionLabel(option: option) }
      .buttonStyle(ControlButtonStyle())
      .panelKeys(action)
      .accessibilityLabel(option.accessibilityLabel)
    if isFirst { button.panelPrimaryFocus($primaryFocused) } else { button }
  }
}

/// Uma linha da escolha do motor: o nome e quanto deve demorar. Serve ao painel e à revisão.
struct RetranscriptionOptionLabel: View {
  let option: RetranscriptionOption

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(option.name)
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
      Text(option.detail)
        .font(.system(size: 11))
        .foregroundStyle(Palette.secondaryText)
    }
    .lineLimit(1)
    .padding(.horizontal, 12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .frame(height: 44)
  }
}
