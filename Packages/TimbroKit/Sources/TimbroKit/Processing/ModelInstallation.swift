import Foundation
import Observation

/// O estado de um modelo que só sai da rede por ação explícita (o Parakeet, ticket 23, no padrão do
/// modelo de vozes do ticket 09): falta, baixando com progresso, falhou ou instalado. O modelo só
/// é baixado por `install()`, que é o clique em **Baixar**; transcrever nunca baixa nada.
@MainActor
@Observable
public final class ModelInstallation {
  public enum State: Equatable, Sendable {
    case missing
    case installing(progress: Double)
    case failed(String)
    case installed
  }

  public private(set) var state: State

  @ObservationIgnored private let isInstalled: @Sendable () -> Bool
  @ObservationIgnored private let installer:
    @Sendable (_ progress: @escaping @Sendable (Double) -> Void) async throws -> Void

  public init(
    isInstalled: @escaping @Sendable () -> Bool,
    installer:
      @escaping @Sendable (_ progress: @escaping @Sendable (Double) -> Void) async throws -> Void
  ) {
    self.isInstalled = isInstalled
    self.installer = installer
    state = isInstalled() ? .installed : .missing
  }

  /// O Parakeet de verdade, na pasta do app.
  public static func parakeet(models: ParakeetModels = ParakeetModels()) -> ModelInstallation {
    ModelInstallation(
      isInstalled: { models.isInstalled },
      installer: { progress in try await models.install(progress: progress) })
  }

  /// O modelo está no disco e pronto para uso.
  public var isReady: Bool { state == .installed }

  /// Confere o disco de novo. Chamada quando a janela abre. Não interrompe um download.
  public func refresh() {
    if case .installing = state { return }
    state = isInstalled() ? .installed : .missing
  }

  /// **Baixar**: a ação explícita. Devolve a tarefa, que termina quando o download acaba, ou `nil`
  /// se não há o que baixar agora (já instalado ou já baixando).
  @discardableResult
  public func install() -> Task<Void, Never>? {
    switch state {
    case .missing, .failed: break
    case .installing, .installed: return nil
    }
    state = .installing(progress: 0)
    let installer = installer
    return Task {
      do {
        try await installer { fraction in
          Task { @MainActor in self.advance(to: fraction) }
        }
        state = isInstalled() ? .installed : .failed("O download terminou, mas faltam arquivos.")
      } catch {
        Log.session.error("Download do modelo: \(error.localizedDescription, privacy: .private)")
        state = .failed("O download falhou. Confira a conexão e tente de novo.")
      }
    }
  }

  private func advance(to fraction: Double) {
    guard case .installing(let current) = state, fraction > current else { return }
    state = .installing(progress: min(fraction, 1))
  }
}
