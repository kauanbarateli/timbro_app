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
  /// As linhas que aparecem com um app de reunião escolhido (ticket 09).
  var extras: ControlsExtras = .none
  @Environment(MeetingAudioChoice.self) private var meetingAudio
  @Environment(VoiceSeparation.self) private var voices
  @Environment(\.isOffscreenRender) private var isOffscreenRender
  @FocusState private var primaryFocused: Bool
  @FocusState private var nameFocused: Bool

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
        meetingAudioMenu
      }
      .padding(.top, 8)

      if extras.showsName {
        otherPersonField.padding(.top, ControlsExtras.rowSpacing)
      }
      if let model = extras.model {
        modelRow(model).padding(.top, ControlsExtras.rowSpacing)
      }

      PanelDivider().padding(.top, 13)

      HStack(spacing: 10) {
        Button(action: actions.startRecording) {
          Text("Iniciar gravação")
        }
        .buttonStyle(PrimaryButtonStyle())
        .panelKeys(actions.startRecording)
        .panelPrimaryFocus($primaryFocused)

        Button(action: actions.openSettings) {
          SlidersGlyph()
            .stroke(.white, style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            .frame(width: 10.8, height: 10.8)
        }
        .buttonStyle(SquareButtonStyle())
        .panelKeys(actions.openSettings)
        .accessibilityLabel("Ajustes")
        .accessibilityHint("Abre os ajustes do Timbro")
      }
      .padding(.top, 22)
    }
    .padding(.horizontal, Metrics.Panel.padding)
    .padding(.top, Metrics.Panel.padding - 1)
    .frame(width: Metrics.Panel.width, height: extras.panelHeight, alignment: .topLeading)
  }

  // MARK: Separação de vozes (ticket 09)

  /// **Nome da outra pessoa**, para a chamada individual: com uma só voz remota, o nome vale para
  /// todas as falas dela. Com várias vozes, não faz nada. Vale só para a próxima gravação.
  @ViewBuilder
  private var otherPersonField: some View {
    if isOffscreenRender {
      // O `ImageRenderer` não desenha o campo do AppKit: a imagem usa um texto do mesmo tamanho.
      OtherPersonFieldSurface {
        let name = voices.otherPersonName
        Text(name.isEmpty ? Self.namePlaceholder : name)
          .foregroundStyle(name.isEmpty ? Palette.secondaryText : .white)
      }
    } else {
      OtherPersonFieldSurface {
        TextField(
          "", text: Bindable(voices).otherPersonName,
          prompt: Text(Self.namePlaceholder).foregroundStyle(Palette.secondaryText)
        )
        .textFieldStyle(.plain)
        .foregroundStyle(.white)
        .focused($nameFocused)
        .accessibilityLabel("Nome da outra pessoa")
        .accessibilityHint("Só para chamada individual. Vale para a próxima gravação.")
      }
      .focusRing(nameFocused)
    }
  }

  private static let namePlaceholder = "Nome da outra pessoa (chamada individual)"

  /// A linha do modelo: enquanto ele falta, a gravação sai com um só participante, e baixar o
  /// modelo é uma ação da pessoa. Nada é baixado sem este botão.
  private func modelRow(_ model: ControlsExtras.ModelRow) -> some View {
    HStack(spacing: 8) {
      switch model {
      case .missing:
        Text("Modelo de vozes não baixado")
        Spacer(minLength: 4)
        Button("Baixar (\(DiarizationModels.approximateDownloadMegabytes) MB)") { voices.install() }
          .buttonStyle(LinkButtonStyle())
          .panelKeys(ringRadius: 4) { voices.install() }
          .accessibilityHint("Baixa o modelo uma vez. Depois funciona sem rede.")
      case .installing(let progress):
        Text("Baixando o modelo… \(Int((progress * 100).rounded()))%")
        Spacer(minLength: 4)
      case .failed:
        Text("Falha ao baixar o modelo")
        Spacer(minLength: 4)
        Button("Tentar de novo") { voices.install() }
          .buttonStyle(LinkButtonStyle())
          .panelKeys(ringRadius: 4) { voices.install() }
      }
    }
    .font(.system(size: 11))
    .foregroundStyle(Palette.secondaryText)
    .lineLimit(1)
    .frame(height: ControlsExtras.modelHeight)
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

  /// O chip abre a lista de apps com áudio, com o escolhido marcado, e diz o escopo real da
  /// captura.
  @ViewBuilder
  private var meetingAudioMenu: some View {
    if isOffscreenRender {
      ControlSurface(
        isPressed: false,
        content: SourceChipLabel(symbol: "display", title: meetingAudio.chipTitle))
    } else {
      meetingAudioMenuControl
    }
  }

  private var meetingAudioMenuControl: some View {
    let choice = Bindable(meetingAudio)
    return Menu {
      Picker("Áudio da reunião", selection: choice.selected) {
        Text("Só o microfone").tag(SourceApp?.none)
        ForEach(meetingAudio.menuApps) { app in
          Text(app.name).tag(SourceApp?.some(app))
        }
      }
      .pickerStyle(.inline)
      if meetingAudio.listings.isEmpty {
        Text("Nenhum app com áudio agora")
      }
      if let scope = meetingAudio.scope {
        Divider()
        Text(scope.summary)
      }
    } label: {
      ControlSurface(
        isPressed: false,
        content: SourceChipLabel(symbol: "display", title: meetingAudio.chipTitle))
    }
    .menuStyle(.button)
    .buttonStyle(.plain)
    .menuIndicator(.hidden)
    .fixedSize()
    .help(meetingAudio.scope?.summary ?? "Escolha o app cujo áudio entra na gravação")
    .accessibilityLabel("Áudio da reunião")
    .accessibilityValue(meetingAudio.scope?.summary ?? "Só o microfone")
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
    .accessibilityValue(selectedMicrophoneName)
  }

  /// O microfone que a gravação vai usar, para o VoiceOver ler com o chip: o escolhido, se ele
  /// ainda está ligado, senão o padrão do sistema.
  private var selectedMicrophoneName: String {
    guard let uid = microphone.effectiveUID,
      let device = microphone.devices.first(where: { $0.uid == uid })
    else { return "Padrão do sistema" }
    return device.name
  }
}

/// O fundo cinza do campo do nome, com o ícone e o tamanho dos chips.
private struct OtherPersonFieldSurface<Content: View>: View {
  @ViewBuilder let content: Content
  @Environment(\.panelStyle) private var style

  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: "person")
        .font(.system(size: 10, weight: .regular))
        .foregroundStyle(.white)
        .accessibilityHidden(true)
      content
        .font(.system(size: 10.5))
        .lineLimit(1)
        .truncationMode(.tail)
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 10.5)
    .frame(maxWidth: .infinity)
    .frame(height: ControlsExtras.nameHeight)
    .background(Palette.control, in: .rect(cornerRadius: style.controlRadius))
  }
}

extension View {
  /// O anel de foco de um campo de texto. O SwiftUI não passa `isFocused` para o que está fora do
  /// campo, então quem tem o `@FocusState` diz se ele está em foco.
  fileprivate func focusRing(_ isFocused: Bool) -> some View {
    modifier(NameFieldRing(isFocused: isFocused))
  }
}

private struct NameFieldRing: ViewModifier {
  var isFocused: Bool
  @Environment(\.panelStyle) private var style

  func body(content: Content) -> some View {
    content.panelFocusRing(radius: style.controlRadius, isFocused: isFocused)
  }
}
