import FluidAudio
import Foundation

/// Os pesos dos preparos da cópia que vai ao motor: o detector de voz Silero (ticket 39) e o
/// cancelador de eco LocalVQE (ticket 41). Ficam na pasta `Modelos` do app e só saem da rede pelos
/// `install…`, ações explícitas; sem eles, o passo é pulado e o processamento nunca baixa nada
/// (especificação, seção 7, "Modelos").
public struct PreparationModels: Sendable {
  /// A pasta que contém as pastas dos pesos: a mesma `Modelos` dos outros modelos.
  public let directory: URL

  public init(directory: URL = DiarizationModels.defaultDirectory) {
    self.directory = directory
  }

  /// O detector de voz, em `silero-vad/`.
  public var voiceDetector: URL {
    directory.appending(path: Repo.vad.folderName, directoryHint: .isDirectory)
      .appending(path: ModelNames.VAD.sileroVadFile, directoryHint: .isDirectory)
  }

  public var hasVoiceDetector: Bool { Self.isComplete(voiceDetector) }

  /// O tamanho do download do detector, pela soma dos arquivos (ver `docs/evidencias/39`).
  public static let voiceDetectorDownloadBytes = 1_063_427

  private static func isComplete(_ model: URL) -> Bool {
    ["coremldata.bin", "model.mil", "weights/weight.bin"].allSatisfy {
      FileManager.default.fileExists(atPath: model.appending(path: $0).path)
    }
  }

  /// A pasta do cancelador de eco, `localvqe/`.
  public var echoCanceller: URL {
    directory.appending(path: Repo.localVqe.folderName, directoryHint: .isDirectory)
  }

  public var hasEchoCanceller: Bool {
    Self.isComplete(
      echoCanceller.appending(
        path: ModelNames.LocalVQE.modelFile(variant: .v13, chunk: .batch256ms),
        directoryHint: .isDirectory))
  }

  /// O tamanho do download do cancelador, pela soma dos arquivos (ver `docs/evidencias/41`).
  public static let echoCancellerDownloadBytes = 19_635_331

  /// **A ação explícita**: baixa o cancelador de eco, só a versão medida.
  @concurrent
  public func installEchoCanceller(
    progress: @escaping @Sendable (Double) -> Void = { _ in }
  ) async throws {
    guard !hasEchoCanceller else {
      progress(1)
      return
    }
    try await download(
      .localVqe, variant: ModelNames.LocalVQE.variantKey(variant: .v13, chunk: .batch256ms),
      progress: progress)
    guard hasEchoCanceller else { throw PreparationModelsError.incomplete }
    progress(1)
  }

  /// **A ação explícita**: baixa o detector de voz. `progress` vai de 0 a 1, em qualquer thread.
  @concurrent
  public func installVoiceDetector(
    progress: @escaping @Sendable (Double) -> Void = { _ in }
  ) async throws {
    guard !hasVoiceDetector else {
      progress(1)
      return
    }
    try await download(.vad, variant: nil, progress: progress)
    guard hasVoiceDetector else { throw PreparationModelsError.incomplete }
    progress(1)
  }

  private func download(
    _ repository: Repo, variant: String?, progress: @escaping @Sendable (Double) -> Void
  ) async throws {
    ModelHub.offlineMode = false
    // Quem carrega o modelo depois volta a ver o modo sem rede.
    defer { ModelHub.offlineMode = true }
    try await ModelHub.download(
      repository, to: directory, variant: variant,
      progressHandler: { progress($0.fractionCompleted) })
  }
}

public enum PreparationModelsError: Error, LocalizedError {
  case incomplete

  public var errorDescription: String? {
    "o download terminou, mas faltam arquivos do modelo"
  }
}
