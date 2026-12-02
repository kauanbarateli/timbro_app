import SwiftUI
import TimbroKit

/// Dispositivo de microfone escolhido no chip **Microfone**. Lembra a escolha entre execuções.
@Observable
final class MicrophoneChoice {
  private static let defaultsKey = "capture.microphoneUID"

  private(set) var devices: [MicrophoneDevice] = []
  /// `nil` é o microfone padrão do sistema.
  var selectedUID: String? {
    didSet { UserDefaults.standard.set(selectedUID, forKey: Self.defaultsKey) }
  }

  init() {
    selectedUID = UserDefaults.standard.string(forKey: Self.defaultsKey)
    refresh()
  }

  /// Relê os dispositivos. Chamada quando o painel abre, para pegar um microfone recém-ligado.
  func refresh() {
    devices = MicrophoneDevices.available()
  }

  /// UID a gravar: o escolhido, se ele ainda está ligado, senão o padrão do sistema.
  var effectiveUID: String? {
    guard let selectedUID, devices.contains(where: { $0.uid == selectedUID }) else { return nil }
    return selectedUID
  }
}

/// Quadro "Controles rápidos" (prancha 02, Figma 6-95), sem a margem da sombra.
struct ControlsScreen: View {
  let actions: ControlsActions
  @Bindable var microphone: MicrophoneChoice
  @Environment(\.isOffscreenRender) private var isOffscreenRender

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("Gravar reunião")
        .font(.system(size: 15.5, weight: .medium))
        .foregroundStyle(.white)
        .accessibilityAddTraits(.isHeader)

      Text("Voz e áudio da chamada")
        .font(.system(size: 11))
        .foregroundStyle(Palette.secondaryText)
        .padding(.top, 5)

      HStack(spacing: 10) {
        microphoneMenu
        SourceChip(symbol: "display", title: "Áudio da reunião", action: actions.chooseMeetingAudio)
      }
      .padding(.top, 8)

      PanelDivider().padding(.top, 13)

      HStack(spacing: 10) {
        Button(action: actions.startRecording) {
          Text("Iniciar gravação")
        }
        .buttonStyle(PrimaryButtonStyle())

        Button(action: actions.openSettings) {
          SlidersGlyph()
            .stroke(.white, style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            .frame(width: 10.8, height: 10.8)
        }
        .buttonStyle(SquareButtonStyle())
        .accessibilityLabel("Ajustes")
      }
      .padding(.top, 22)
    }
    .padding(.horizontal, Metrics.Panel.padding)
    .padding(.top, Metrics.Panel.padding - 1)
    .frame(width: Metrics.Panel.width, height: Metrics.Panel.height, alignment: .topLeading)
  }

  /// O chip abre a lista de microfones, com o escolhido marcado.
  @ViewBuilder
  private var microphoneMenu: some View {
    if isOffscreenRender {
      ControlSurface(isPressed: false, content: SourceChipLabel(symbol: "mic", title: "Microfone"))
    } else {
      microphoneMenuControl
    }
  }

  private var microphoneMenuControl: some View {
    Menu {
      Picker("Microfone", selection: $microphone.selectedUID) {
        Text("Padrão do sistema").tag(String?.none)
        ForEach(microphone.devices) { device in
          Text(device.name).tag(String?.some(device.uid))
        }
      }
      .pickerStyle(.inline)
    } label: {
      ControlSurface(
        isPressed: false, content: SourceChipLabel(symbol: "mic", title: "Microfone"))
    }
    .menuStyle(.button)
    .buttonStyle(.plain)
    .menuIndicator(.hidden)
    .fixedSize()
    .accessibilityLabel("Microfone")
  }
}
