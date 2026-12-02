import Foundation
import Observation
import TimbroKit

/// O que o painel sabe da separação de vozes (ticket 09): se o modelo está baixado, o botão que o
/// baixa, e o nome da outra pessoa numa chamada individual. O modelo só sai da rede por
/// `install()`, que é a ação explícita da pessoa; gravar e processar nunca baixam nada.
@Observable
final class VoiceSeparation {
  enum ModelState: Equatable {
    case missing
    case installing(progress: Double)
    case failed(String)
    case installed
  }

  /// A instância do app. O modo de depuração a troca por uma com modelo falso, antes de a sessão
  /// ser montada.
  static var shared = VoiceSeparation.live()

  private(set) var modelState: ModelState
  /// O texto do campo **Nome da outra pessoa**. Vale só para a próxima gravação.
  var otherPersonName = ""

  @ObservationIgnored let models: DiarizationModels
  @ObservationIgnored private let isInstalled: @Sendable () -> Bool
  @ObservationIgnored private let installer:
    @Sendable (_ progress: @escaping @Sendable (Double) -> Void) async throws -> Void

  init(
    models: DiarizationModels,
    isInstalled: @escaping @Sendable () -> Bool,
    installer:
      @escaping @Sendable (_ progress: @escaping @Sendable (Double) -> Void) async throws
      -> Void
  ) {
    self.models = models
    self.isInstalled = isInstalled
    self.installer = installer
    modelState = isInstalled() ? .installed : .missing
  }

  /// O modelo de verdade, na pasta do app.
  static func live() -> VoiceSeparation {
    let models = DiarizationModels()
    return VoiceSeparation(
      models: models, isInstalled: { models.isInstalled },
      installer: { progress in try await models.install(progress: progress) })
  }

  /// Sem tocar no disco nem na rede: para as telas desenhadas fora da tela e para o modo falso.
  static func standIn(
    isInstalled: @escaping @Sendable () -> Bool,
    installer:
      @escaping @Sendable (_ progress: @escaping @Sendable (Double) -> Void) async throws
      -> Void
  ) -> VoiceSeparation {
    VoiceSeparation(models: DiarizationModels(), isInstalled: isInstalled, installer: installer)
  }

  /// Confere o disco de novo. Chamada quando o painel abre.
  func refresh() {
    if case .installing = modelState { return }
    modelState = isInstalled() ? .installed : .missing
  }

  /// **Baixar modelo**: a ação explícita. É o único caminho do app até a rede por causa da
  /// separação de vozes.
  func install() {
    switch modelState {
    case .missing, .failed: break
    default: return
    }
    modelState = .installing(progress: 0)
    let installer = installer
    Task {
      do {
        try await installer { fraction in
          Task { @MainActor in self.advanceInstall(to: fraction) }
        }
        modelState =
          isInstalled() ? .installed : .failed("O download terminou, mas faltam arquivos.")
      } catch {
        Log.ui.error("Download do modelo: \(error.localizedDescription, privacy: .private)")
        modelState = .failed("Sem conexão ou servidor indisponível.")
      }
    }
  }

  private func advanceInstall(to fraction: Double) {
    guard case .installing(let current) = modelState, fraction > current else { return }
    modelState = .installing(progress: min(fraction, 1))
  }

  /// O nome a usar na sessão: sem espaços nas pontas, ou `nil` se o campo está vazio.
  var nameForSession: String? {
    let trimmed = otherPersonName.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  /// O que o painel mostra a mais, conforme a origem escolhida e o estado do modelo.
  func controlsExtras(hasMeetingAudio: Bool) -> ControlsExtras {
    guard hasMeetingAudio else { return .none }
    let model: ControlsExtras.ModelRow? =
      switch modelState {
      case .installed: nil
      case .missing: .missing
      case .installing(let progress): .installing(progress)
      case .failed(let reason): .failed(reason)
      }
    return ControlsExtras(showsName: true, model: model)
  }
}
