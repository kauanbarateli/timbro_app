import FluidAudio
import Foundation
import Synchronization

/// Onde ficam os pesos do Parakeet v3 (469 MB, quatro modelos CoreML e o vocabulário) e o único
/// caminho que os baixa: `install`. Transcrever nunca baixa nada (especificação, seção 7,
/// "Modelos"): sem o modelo, `ParakeetTranscriber` falha com `engineModelMissing` e a sessão
/// transcreve pela Apple.
public struct ParakeetModels: Sendable {
  /// A pasta que contém `parakeet-tdt-0.6b-v3/` com os pesos. A mesma `Modelos` do modelo de vozes.
  public let directory: URL

  public init(directory: URL = DiarizationModels.defaultDirectory) {
    self.directory = directory
  }

  /// A pasta dos pesos, como o FluidAudio a espera.
  var repository: URL {
    directory.appending(path: Repo.parakeetV3.folderName, directoryHint: .isDirectory)
  }

  /// Todos os arquivos de que o Parakeet precisa estão no disco e completos (um download
  /// interrompido não conta).
  public var isInstalled: Bool {
    AsrModels.modelsExist(at: repository, version: .v3)
  }

  /// Tamanho aproximado do download, para o botão dizer o que vai baixar.
  public static let approximateDownloadMegabytes = 469

  /// **A ação explícita**: baixa os pesos para `directory` e os compila para este Mac. É o único
  /// ponto do app que fala com a rede por causa do Parakeet. `progress` recebe a fração de 0 a 1,
  /// sempre crescendo, em qualquer thread.
  @concurrent
  public func install(progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
    guard !isInstalled else {
      progress(1)
      return
    }
    ModelHub.offlineMode = false
    // Quem carrega o modelo depois volta a ver o modo sem rede.
    defer { ModelHub.offlineMode = true }
    let tracker = Mutex(ParakeetInstallProgress())
    do {
      _ = try await AsrModels.download(
        to: repository, version: .v3,
        progressHandler: { raw in
          let overall = tracker.withLock { $0.advance(rawFraction: raw.fractionCompleted) }
          progress(overall)
        })
    } catch {
      throw TranscriptionError.failed(error.localizedDescription)
    }
    guard isInstalled else {
      throw TranscriptionError.failed("o download terminou, mas faltam arquivos do modelo")
    }
    progress(1)
  }
}

/// O FluidAudio baixa o Parakeet em quatro operações seguidas (pré-processador, encoder, decoder
/// e joint), cada uma com a sua fração de 0 a 1: a primeira baixa todos os arquivos (metade da
/// fração) e compila o seu modelo (a outra metade), e as demais já encontram os arquivos e só
/// compilam. Esta conta junta as quatro numa barra só, que nunca recua.
struct ParakeetInstallProgress: Sendable {
  private var operation = 0
  private var lastRaw = 0.0
  private var overall = 0.0

  /// Quanto a fração crua precisa cair para valer como o começo de outra operação.
  private static let restartDrop = 0.25
  private static let operations = 4.0
  /// Parte da barra que o download ocupa. O resto é a compilação dos quatro modelos.
  private static let downloadWeight = 0.4

  mutating func advance(rawFraction: Double) -> Double {
    let raw = min(max(rawFraction.isFinite ? rawFraction : 0, 0), 1)
    if raw < lastRaw - Self.restartDrop, operation < Int(Self.operations) - 1 { operation += 1 }
    lastRaw = raw

    // Em cada operação, 0 a 0,5 é download e 0,5 a 1 é compilação.
    let download = operation == 0 ? min(raw / 0.5, 1) : 1
    let compile = max(raw - 0.5, 0) / 0.5
    let value =
      Self.downloadWeight * download
      + (1 - Self.downloadWeight) * (Double(operation) + compile) / Self.operations
    overall = max(overall, min(value, 1))
    return overall
  }
}
