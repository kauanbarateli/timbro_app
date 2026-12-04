import Foundation
import Observation

/// O estado de um modelo que só sai da rede por ação explícita (o Parakeet, ticket 23, no padrão do
/// modelo de vozes do ticket 09): falta, baixando com progresso, falhou ou instalado. O modelo só
/// é baixado por `install()`, que é o clique em **Baixar**; transcrever nunca baixa nada.
///
/// Um modelo anterior no disco (`usesPrevious`, ticket 31: o Parakeet v3 enquanto o Ultra não
/// chega) continua em uso enquanto o novo falta, baixa ou falha.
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
  /// O modelo novo falta, mas o anterior está no disco e segue em uso.
  public private(set) var usesPrevious: Bool

  @ObservationIgnored private let isInstalled: @Sendable () -> Bool
  @ObservationIgnored private let hasPrevious: @Sendable () -> Bool
  @ObservationIgnored private let housekeeping: @Sendable () -> Void
  @ObservationIgnored private let installer:
    @Sendable (_ progress: @escaping @Sendable (Double) -> Void) async throws -> Void

  public init(
    isInstalled: @escaping @Sendable () -> Bool,
    installer:
      @escaping @Sendable (_ progress: @escaping @Sendable (Double) -> Void) async throws -> Void,
    hasPrevious: @escaping @Sendable () -> Bool = { false },
    housekeeping: @escaping @Sendable () -> Void = {}
  ) {
    self.isInstalled = isInstalled
    self.installer = installer
    self.hasPrevious = hasPrevious
    self.housekeeping = housekeeping
    let installed = isInstalled()
    state = installed ? .installed : .missing
    usesPrevious = !installed && hasPrevious()
  }

  /// O Parakeet de verdade, na pasta do app: o Ultra, com o v3 em uso enquanto ele não chega.
  public static func parakeet(models: ParakeetModels = ParakeetModels()) -> ModelInstallation {
    ModelInstallation(
      isInstalled: { models.currentVersion == .ultra },
      installer: { progress in try await models.install(progress: progress) },
      hasPrevious: { models.currentVersion == .v3 },
      housekeeping: { models.removeV3IfUnused() })
  }

  /// Há um modelo no disco pronto para uso: o novo ou o anterior.
  public var isReady: Bool { state == .installed || usesPrevious }

  /// Confere o disco de novo. Chamada quando a janela abre. Não interrompe um download.
  public func refresh() {
    housekeeping()
    if case .installing = state { return }
    state = isInstalled() ? .installed : .missing
    usesPrevious = state != .installed && hasPrevious()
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
      usesPrevious = state != .installed && hasPrevious()
      housekeeping()
    }
  }

  private func advance(to fraction: Double) {
    guard case .installing(let current) = state, fraction > current else { return }
    state = .installing(progress: min(fraction, 1))
  }
}
