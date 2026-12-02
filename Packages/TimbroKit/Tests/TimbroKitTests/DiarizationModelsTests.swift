import Foundation
import Testing

@testable import TimbroKit

/// O modelo de vozes só sai da rede por `install`, uma ação explícita. Estes testes não baixam nada
/// e não usam pesos de verdade: só a pasta e os nomes dos arquivos.
@Suite("Modelo de separação de vozes: pasta e download explícito")
struct DiarizationModelsTests {
  private static let weights = [
    "Segmentation.mlmodelc", "FBank.mlmodelc", "Embedding.mlmodelc", "PldaRho.mlmodelc",
  ]

  private func folder() -> URL {
    FileManager.default.temporaryDirectory.appending(
      path: "timbro-modelos-\(UUID().uuidString)", directoryHint: .isDirectory)
  }

  /// Uma pasta com todos os arquivos do modelo, vazios: o suficiente para `isInstalled`.
  private func installed(skipping skipped: String? = nil) throws -> URL {
    let directory = folder()
    let repository = directory.appending(path: "speaker-diarization", directoryHint: .isDirectory)
    for name in Self.weights where name != skipped {
      try FileManager.default.createDirectory(
        at: repository.appending(path: name), withIntermediateDirectories: true)
    }
    if skipped != "plda-parameters.json" {
      try Data("{}".utf8).write(to: repository.appending(path: "plda-parameters.json"))
    }
    return directory
  }

  @Test("sem a pasta, o modelo não está instalado")
  func missingFolderIsNotInstalled() {
    #expect(!DiarizationModels(directory: folder()).isInstalled)
  }

  @Test("com todos os arquivos, está instalado")
  func completeFolderIsInstalled() throws {
    let directory = try installed()
    defer { try? FileManager.default.removeItem(at: directory) }
    #expect(DiarizationModels(directory: directory).isInstalled)
  }

  @Test("falta um arquivo qualquer: não está instalado")
  func anyMissingFileMeansNotInstalled() throws {
    for name in Self.weights + ["plda-parameters.json"] {
      let directory = try installed(skipping: name)
      defer { try? FileManager.default.removeItem(at: directory) }
      #expect(!DiarizationModels(directory: directory).isInstalled, "sem \(name)")
    }
  }

  @Test("a pasta padrão fica dentro da pasta do app")
  func defaultFolderIsInsideTheAppFolder() {
    let path = DiarizationModels.defaultDirectory.path
    #expect(path.hasSuffix("/Library/Application Support/Timbro/Modelos"))
  }

  @Test("com o modelo já instalado, install não faz nada e não precisa de rede")
  func installIsANoOpWhenInstalled() async throws {
    let directory = try installed()
    defer { try? FileManager.default.removeItem(at: directory) }
    let progress = ProgressLog()

    try await DiarizationModels(directory: directory).install { progress.append($0) }

    #expect(progress.values == [1])
  }

  @Test("diarizar sem o modelo falha com modelMissing e não cria a pasta")
  func diarizeWithoutModelFailsAndTouchesNothing() async {
    let directory = folder()
    let diarizer = FluidAudioDiarizer(models: DiarizationModels(directory: directory))

    await #expect(throws: DiarizationError.modelMissing) {
      try await diarizer.diarize(track: directory.appending(path: "remota.caf"))
    }
    #expect(!FileManager.default.fileExists(atPath: directory.path))
  }

  @Test("pasta incompleta ou corrompida não dispara download: vira modelMissing e a pasta é limpa")
  func brokenFolderDoesNotDownload() async throws {
    // Todos os arquivos existem, mas vazios. O FluidAudio, com a rede permitida, descartaria a pasta
    // e baixaria de novo. Aqui o modo sem rede transforma isso em `modelMissing`: nenhum download.
    let directory = try installed()
    defer { try? FileManager.default.removeItem(at: directory) }
    let models = DiarizationModels(directory: directory)
    let diarizer = FluidAudioDiarizer(models: models)

    await #expect(throws: DiarizationError.modelMissing) {
      try await diarizer.diarize(track: directory.appending(path: "remota.caf"))
    }
    // O FluidAudio descarta o que não carrega. Com a pasta limpa, o painel volta a oferecer
    // **Baixar**, em vez de dizer que o modelo está instalado e falhar a cada sessão.
    #expect(!models.isInstalled)
  }
}

private final class ProgressLog: @unchecked Sendable {
  private let lock = NSLock()
  private var stored: [Double] = []
  func append(_ value: Double) {
    lock.lock()
    stored.append(value)
    lock.unlock()
  }
  var values: [Double] {
    lock.lock()
    defer { lock.unlock() }
    return stored
  }
}
