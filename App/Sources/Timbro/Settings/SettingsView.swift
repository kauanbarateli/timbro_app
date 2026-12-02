import Observation
import SwiftUI
import TimbroKit

/// As abas da janela: **Geral**, que as pranchas não têm, e as quatro das pranchas 04 a 07, na
/// ordem delas.
enum SettingsTab: String, CaseIterable, Identifiable {
  case general, appearance, files, integrations, instructions

  var id: String { rawValue }

  var title: String {
    switch self {
    case .general: "Geral"
    case .appearance: "Aparência"
    case .files: "Arquivos"
    case .integrations: "Integrações"
    case .instructions: "Instruções"
    }
  }

  var symbol: String {
    switch self {
    case .general: "gearshape"
    case .appearance: "paintbrush"
    case .files: "folder"
    case .integrations: "puzzlepiece.extension"
    case .instructions: "text.alignleft"
    }
  }
}

/// Qual aba está aberta. Fica fora da view para o menu e os ganchos de depuração poderem trocá-la.
@MainActor
@Observable
final class SettingsNavigation {
  var tab: SettingsTab = .files
}

struct SettingsView: View {
  var navigation: SettingsNavigation
  var model: SettingsModel
  var integrations: IntegrationsModel
  var preview: AppearancePreview
  var loginItem: LoginItemSetting
  var chooseFolder: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      SettingsTabStrip(selection: Bindable(navigation).tab)
        .frame(height: SettingsStyle.tabStripHeight)
        .background(SettingsStyle.header)
        .settingsDarkSurface()
      Rectangle().fill(SettingsStyle.hairline).frame(height: 1)
      // Rola só se o conteúdo passar da janela, por exemplo com um caminho longo na ponte.
      ScrollView {
        content
          .padding(SettingsStyle.contentPadding)
          .frame(maxWidth: .infinity, alignment: .topLeading)
      }
      .scrollIndicators(.hidden)
      .frame(maxHeight: .infinity)
    }
    // A janela tem o tamanho fixo de `SettingsStyle.windowSize`; a view enche o que ela der.
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(SettingsStyle.background)
    .reduceMotionOverride()
    // A faixa de abas ocupa também a barra de título.
    .ignoresSafeArea()
  }

  @ViewBuilder
  private var content: some View {
    switch navigation.tab {
    case .general: GeneralTab(loginItem: loginItem)
    case .appearance: AppearanceTab(model: model, preview: preview)
    case .files: FilesTab(model: model, chooseFolder: chooseFolder)
    case .integrations:
      IntegrationsTab(model: integrations, destinationLabel: model.destinationLabel)
    case .instructions: InstructionsTab(model: model)
    }
  }
}

/// A faixa de abas no alto da janela, abaixo dos botões do semáforo. Escura nos dois temas, com a
/// aba marcada em branco, como nas pranchas 04 a 07.
private struct SettingsTabStrip: View {
  @Binding var selection: SettingsTab

  var body: some View {
    HStack(spacing: 4) {
      ForEach(SettingsTab.allCases) { tab in
        SettingsTabButton(tab: tab, isSelected: selection == tab) { selection = tab }
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.top, SettingsStyle.tabStripTopInset)
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Seções dos ajustes")
  }
}

private struct SettingsTabButton: View {
  var tab: SettingsTab
  var isSelected: Bool
  var action: () -> Void

  @State private var isHovering = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: tab.symbol).font(.system(size: 12))
        Text(tab.title).font(.system(size: 12.5, weight: .medium))
      }
      .foregroundStyle(isSelected ? Palette.primaryButtonText : Palette.secondaryText)
      .padding(.horizontal, 14)
      .frame(height: 30)
      .background(
        isSelected ? Palette.primaryButton : (isHovering ? Palette.control : Color.clear),
        in: .rect(cornerRadius: Metrics.Panel.controlRadius)
      )
      // Sem escolha, a aba é só o texto: com **Aumentar Contraste** o botão ganha o limite.
      .contrastBorder(radius: Metrics.Panel.controlRadius, isWanted: !isSelected)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .onHover { isHovering = $0 }
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}
