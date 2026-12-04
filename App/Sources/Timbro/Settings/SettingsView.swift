import AppKit
import Observation
import SwiftUI
import TimbroKit

/// As seções da janela, na ordem da barra lateral (ticket 35).
enum SettingsPane: String, CaseIterable, Identifiable {
  case general, icon, transcription, files, organization, integrations, about

  var id: String { rawValue }

  var title: String {
    switch self {
    case .general: "Geral"
    case .icon: "Ícone"
    case .transcription: "Transcrição"
    case .files: "Arquivos"
    case .organization: "Organização"
    case .integrations: "Integrações"
    case .about: "Sobre"
    }
  }

  var symbol: String {
    switch self {
    case .general: "gearshape"
    case .icon: "circle.circle"
    case .transcription: "waveform"
    case .files: "folder"
    case .organization: "sparkles"
    case .integrations: "puzzlepiece.extension"
    case .about: "info.circle"
    }
  }
}

/// Qual exemplo de arquivo a seção Arquivos mostra.
enum FilePreviewKind: String, CaseIterable, Identifiable {
  case transcript, organized

  var id: String { rawValue }

  var title: String {
    switch self {
    case .transcript: "Transcrição"
    case .organized: "Organizado"
    }
  }
}

/// Qual seção está aberta e qual exemplo Arquivos mostra. Fica fora das views para o menu, a janela
/// e os ganchos de depuração poderem trocá-los; vale enquanto o app viver.
@MainActor
@Observable
final class SettingsNavigation {
  var pane: SettingsPane = .general {
    didSet { if pane != oldValue { onPaneChange?(pane) } }
  }
  /// `nil` até a pessoa escolher: aí vale o organizado se a organização estiver ligada.
  var filePreview: FilePreviewKind?
  @ObservationIgnored var onPaneChange: ((SettingsPane) -> Void)?

  /// **Ver exemplo do arquivo**, em Organização: Arquivos, já no organizado.
  func showOrganizedExample() {
    filePreview = .organized
    pane = .files
  }
}

/// A barra lateral: a lista das seções, como nos Ajustes do Sistema. Setas trocam de seção.
struct SettingsSidebar: View {
  var navigation: SettingsNavigation

  var body: some View {
    List(
      selection: Binding<SettingsPane?>(
        get: { navigation.pane },
        // Um clique no vazio da lista não deixa a janela sem seção.
        set: { if let pane = $0 { navigation.pane = pane } })
    ) {
      ForEach(SettingsPane.allCases) { pane in
        Label(pane.title, systemImage: pane.symbol).tag(pane)
      }
    }
    .listStyle(.sidebar)
    .accessibilityLabel("Seções dos ajustes")
    .reduceMotionOverride()
  }
}

/// O conteúdo da seção escolhida.
struct SettingsDetail: View {
  var navigation: SettingsNavigation
  var model: SettingsModel
  var integrations: IntegrationsModel
  var preview: AppearancePreview
  var loginItem: LoginItemSetting
  var chooseFolder: () -> Void

  var body: some View {
    content
      // Cada seção começa do alto, e o que se digita numa chave não sobrevive à troca.
      .id(navigation.pane)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      // O fundo das pranchas, também por baixo da barra de título.
      .background { SettingsStyle.page.ignoresSafeArea() }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(navigation.pane.title)
      .reduceMotionOverride()
  }

  @ViewBuilder
  private var content: some View {
    switch navigation.pane {
    case .general: GeneralPane(loginItem: loginItem)
    case .icon: IconPane(model: model, preview: preview)
    case .transcription: TranscriptionPane(model: model)
    case .files: FilesPane(model: model, navigation: navigation, chooseFolder: chooseFolder)
    case .organization: OrganizationPane(model: model, navigation: navigation)
    case .integrations: IntegrationsPane(model: integrations)
    case .about: AboutPane()
    }
  }
}

/// A barra lateral e o conteúdo, lado a lado. É o equivalente AppKit do `NavigationSplitView`: numa
/// janela criada à mão, o do SwiftUI deixa a barra recolher e ignora a largura pedida.
final class SettingsSplitViewController: NSSplitViewController {
  let navigation: SettingsNavigation
  private let sidebarController: NSViewController

  init(
    navigation: SettingsNavigation, model: SettingsModel, integrations: IntegrationsModel,
    preview: AppearancePreview, loginItem: LoginItemSetting, chooseFolder: @escaping () -> Void
  ) {
    self.navigation = navigation
    let sidebar = NSHostingController(rootView: SettingsSidebar(navigation: navigation))
    let content = NSHostingController(
      rootView: SettingsDetail(
        navigation: navigation, model: model, integrations: integrations, preview: preview,
        loginItem: loginItem, chooseFolder: chooseFolder))
    // A janela manda no tamanho, não o que a view pede.
    sidebar.sizingOptions = []
    content.sizingOptions = []
    sidebarController = sidebar
    super.init(nibName: nil, bundle: nil)

    let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
    sidebarItem.minimumThickness = SettingsStyle.sidebarWidth
    sidebarItem.maximumThickness = SettingsStyle.sidebarWidth
    // A barra não some, nem com a janela no mínimo.
    sidebarItem.canCollapse = false
    sidebarItem.canCollapseFromWindowResize = false
    let contentItem = NSSplitViewItem(viewController: content)
    contentItem.minimumThickness = SettingsStyle.minimumSize.width - SettingsStyle.sidebarWidth
    addSplitViewItem(sidebarItem)
    addSplitViewItem(contentItem)
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    // Os limites valem também quando outra coisa que não o arrasto muda o tamanho.
    NSLayoutConstraint.activate([
      view.heightAnchor.constraint(greaterThanOrEqualToConstant: SettingsStyle.minimumSize.height),
      view.widthAnchor.constraint(lessThanOrEqualToConstant: SettingsStyle.maximumWidth),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) não é usado") }

  /// A lista da barra lateral, quando o SwiftUI já a montou.
  var sidebarList: NSOutlineView? { sidebarController.view.firstDescendant(of: NSOutlineView.self) }

  func isInSidebar(_ responder: NSResponder?) -> Bool {
    (responder as? NSView)?.isDescendant(of: sidebarController.view) ?? false
  }

  /// Põe o teclado na barra lateral, para as setas trocarem de seção.
  func focusSidebar() {
    guard let window = view.window, let list = sidebarList else { return }
    window.makeFirstResponder(list)
  }
}

extension NSView {
  /// O primeiro descendente (ou a própria vista) do tipo pedido.
  func firstDescendant<T: NSView>(of type: T.Type) -> T? {
    if let match = self as? T { return match }
    for subview in subviews {
      if let match = subview.firstDescendant(of: type) { return match }
    }
    return nil
  }
}
