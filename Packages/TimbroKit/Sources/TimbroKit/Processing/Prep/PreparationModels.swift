import FluidAudio
import Foundation

/// Os pesos dos preparos da cópia que vai ao motor: o detector de voz Silero (ticket 39). Ficam na
/// pasta `Modelos` do app e só saem da rede por `install`, uma ação explícita; sem eles, o passo é
/// pulado e o processamento nunca baixa nada (especificação, seção 7, "Modelos").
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
