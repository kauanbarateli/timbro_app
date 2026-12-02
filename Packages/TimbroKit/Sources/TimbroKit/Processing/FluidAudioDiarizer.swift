import FluidAudio
import Foundation

/// Onde ficam os pesos da separação de vozes (21 MB, três modelos CoreML do FluidAudio) e o único
/// caminho que os baixa: `install`. O processamento nunca baixa nada (especificação, seção 7,
/// "Modelos"): sem o modelo, `FluidAudioDiarizer` falha com `modelMissing` e a sessão segue sem
/// separar as vozes.
public struct DiarizationModels: Sendable {
  /// A pasta que contém `speaker-diarization/` com os pesos.
  public let directory: URL

  public init(directory: URL = DiarizationModels.defaultDirectory) {
    self.directory = directory
  }

  /// `~/Library/Application Support/Timbro/Modelos`, a pasta do app (especificação, seção 12).
  public static var defaultDirectory: URL {
    URL.applicationSupportDirectory.appending(path: "Timbro", directoryHint: .isDirectory)
      .appending(path: "Modelos", directoryHint: .isDirectory)
  }

  /// Os pesos do FluidAudio, na pasta do modelo de diarização.
  private var repository: URL {
    directory.appending(path: Repo.diarizer.folderName, directoryHint: .isDirectory)
  }

  /// Todos os arquivos de que a diarização offline precisa estão no disco.
  public var isInstalled: Bool {
    ModelNames.OfflineDiarizer.requiredModels.allSatisfy {
      FileManager.default.fileExists(atPath: repository.appending(path: $0).path)
    }
  }

  /// Tamanho aproximado do download, para o botão dizer o que vai baixar.
  public static let approximateDownloadMegabytes = 21

  /// **A ação explícita**: baixa os pesos para `directory`. É o único ponto do app que fala com a
  /// rede por causa da diarização. `progress` recebe a fração de 0 a 1, em qualquer thread.
  @concurrent
  public func install(progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
    guard !isInstalled else {
      progress(1)
      return
    }
    ModelHub.offlineMode = false
    // Quem carrega o modelo depois volta a ver o modo sem rede.
    defer { ModelHub.offlineMode = true }
    do {
      try await ModelHub.download(
        .diarizer, to: directory, variant: "offline",
        progressHandler: { progress($0.fractionCompleted) })
    } catch {
      throw DiarizationError.failed(error.localizedDescription)
    }
    guard isInstalled else {
      throw DiarizationError.failed("o download terminou, mas faltam arquivos do modelo")
    }
    progress(1)
  }
}

/// A separação de vozes do app (ticket 09): FluidAudio 0.18.5, diarização offline (segmentação
/// Pyannote Community-1, embeddings WeSpeaker, agrupamento VBx), toda no Mac, só na faixa remota.
/// Mediu, com 3 vozes sintéticas, 3 grupos e 89,8% da fala no grupo certo, a cerca de 0,005 do
/// tempo real e com pico de 673 a 863 MB de memória (`docs/provas/RESULTADOS-A2.md`).
///
/// Nunca baixa o modelo: sem ele, falha com `DiarizationError.modelMissing`.
public struct FluidAudioDiarizer: Diarizer {
  public let models: DiarizationModels

  public init(models: DiarizationModels = DiarizationModels()) {
    self.models = models
  }

  @concurrent
  public func diarize(track: URL) async throws -> [VoiceTurn] {
    guard models.isInstalled else { throw DiarizationError.modelMissing }
    // Nem o conserto automático de um modelo corrompido pode abrir a rede aqui. Com o modo sem
    // rede, o FluidAudio descarta a pasta que não carrega e a falha vira `modelMissing`: o painel
    // volta a oferecer **Baixar**, em vez de dizer "instalado" e falhar a cada sessão.
    ModelHub.offlineMode = true

    // Um gerenciador por faixa: os modelos (e o pico de memória) saem junto com ele.
    let manager = OfflineDiarizerManager(config: .default)
    do {
      try await manager.prepareModels(directory: models.directory)
      let result = try await manager.process(track)
      return result.segments
        .map {
          VoiceTurn(
            group: $0.speakerId, start: Double($0.startTimeSeconds),
            end: Double($0.endTimeSeconds))
        }
        .filter { $0.end > $0.start }
        .sorted { ($0.start, $0.group) < ($1.start, $1.group) }
    } catch OfflineDiarizationError.noSpeechDetected {
      // Faixa muda ou curta demais: não há vozes a separar, e isso não é uma falha.
      return []
    } catch let error as DownloadError {
      switch error {
      case .modelMissing, .networkDisabled: throw DiarizationError.modelMissing
      default: throw DiarizationError.failed(error.localizedDescription)
      }
    } catch {
      throw DiarizationError.failed(error.localizedDescription)
    }
  }
}
