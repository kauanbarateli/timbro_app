import Foundation
import Observation
import TimbroKit

/// A origem do áudio da reunião, escolhida no chip **Áudio da reunião**, e o que a gravação em
/// andamento mostra dela. Lembra a escolha entre execuções.
@Observable
final class MeetingAudioChoice {
  private static let defaultsKey = "capture.meetingAudioApp"

  /// Apps com áudio aberto agora, para a lista do chip.
  private(set) var listings: [AudioAppListing] = []
  /// O app escolhido. `nil` grava só o microfone.
  var selected: SourceApp? {
    didSet { if persists { Self.store(selected) } }
  }
  /// O app de que a gravação em andamento captura o áudio, e o aviso de faixa muda dela.
  var activeApp: SourceApp?
  var warning: SourceWarning?

  @ObservationIgnored private let persists: Bool

  init() {
    persists = true
    selected = Self.stored()
    refresh()
  }

  /// Sem ler nem gravar as preferências, e sem consultar o Core Audio: para as telas desenhadas
  /// fora da tela e para o modo de depuração.
  init(
    selected: SourceApp?, listings: [AudioAppListing] = [], activeApp: SourceApp? = nil,
    warning: SourceWarning? = nil
  ) {
    persists = false
    self.selected = selected
    self.listings = listings
    self.activeApp = activeApp
    self.warning = warning
  }

  /// Relê os apps com áudio. Chamada quando o painel abre, para pegar uma chamada que começou
  /// depois.
  func refresh() {
    guard persists else { return }
    listings = AudioAppCatalog.current()
  }

  /// Os apps da lista do chip: os que têm áudio agora e, se não for um deles, o escolhido, para a
  /// escolha não sumir só porque o app ainda não tocou nada.
  var menuApps: [SourceApp] {
    var apps = listings.map(\.app)
    if let selected, !apps.contains(selected) { apps.append(selected) }
    return apps
  }

  var scope: CaptureScope? { selected.map { CaptureScope(app: $0) } }

  /// O título do chip: o nome do app escolhido, ou o nome da fonte.
  var chipTitle: String { selected?.name ?? "Áudio da reunião" }

  // MARK: Preferências

  private static func stored() -> SourceApp? {
    guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return nil }
    return try? JSONDecoder().decode(SourceApp.self, from: data)
  }

  private static func store(_ app: SourceApp?) {
    if let app, let data = try? JSONEncoder().encode(app) {
      UserDefaults.standard.set(data, forKey: defaultsKey)
    } else {
      UserDefaults.standard.removeObject(forKey: defaultsKey)
    }
  }
}
