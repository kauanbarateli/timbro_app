import FluidAudio
import Foundation
import Synchronization

/// Onde ficam os pesos do Parakeet e o único caminho que os baixa: `install`. Transcrever nunca
/// baixa nada (especificação, seção 7, "Modelos"): sem o modelo, `ParakeetTranscriber` falha com
/// `engineModelMissing` e a sessão transcreve pela Apple.
///
/// O que se baixa é o **Parakeet Ultra** e o modelo CTC que reforça os nomes e termos preferidos
/// (ticket 31). Quem baixou o v3 antes continua com ele até o Ultra chegar e carregar; aí a pasta
/// do v3, que é cache do app, é apagada, a não ser que uma gravação que começou com ele ainda não
/// tenha virado texto.
public struct ParakeetModels: Sendable {
  /// As pastas de pesos que o app conhece.
  public enum Part: Sendable, Equatable {
    case v3
    case ultra
    /// O codificador CTC de 110M, que o reforço de vocabulário ouve junto com o Ultra.
    case vocabulary
  }

  /// O disco e a rede, trocáveis nos testes e no modo falso.
  public struct Backend: Sendable {
    /// Os arquivos da parte estão completos na pasta.
    var isPresent: @Sendable (_ part: Part, _ folder: URL) -> Bool
    /// Baixa a parte para a pasta. `progress` vai de 0 a 1 dentro da parte.
    var download:
      @Sendable (_ part: Part, _ folder: URL, _ progress: @escaping @Sendable (Double) -> Void)
        async throws -> Void
    /// Carrega o Ultra e o CTC do disco, para saber se eles funcionam neste Mac.
    var load: @Sendable (_ ultra: URL, _ vocabulary: URL) async throws -> Void

    public init(
      isPresent: @escaping @Sendable (_ part: Part, _ folder: URL) -> Bool,
      download:
        @escaping @Sendable (
          _ part: Part, _ folder: URL, _ progress: @escaping @Sendable (Double) -> Void
        ) async throws -> Void,
      load: @escaping @Sendable (_ ultra: URL, _ vocabulary: URL) async throws -> Void
    ) {
      self.isPresent = isPresent
      self.download = download
      self.load = load
    }
  }

  /// O download do repositório `FluidInference/parakeet-ultra-coreml`, só os arquivos que o app
  /// baixa, pela soma da API de arquivos do Hugging Face (4/12/2026, ver `docs/evidencias/31`).
  public static let ultraDownloadBytes = 632_314_500
  /// O mesmo para o `FluidInference/parakeet-ctc-110m-coreml`.
  public static let vocabularyDownloadBytes = 102_803_869
  /// O que o botão diz que vai baixar, em MB de 1.000.000 bytes, como o Finder.
  public static let downloadMegabytes =
    Int((Double(ultraDownloadBytes + vocabularyDownloadBytes) / 1_000_000).rounded())

  /// A pasta que contém as pastas dos pesos. A mesma `Modelos` do modelo de vozes.
  public let directory: URL
  /// A pasta das sessões: uma gravação com o v3 ainda por transcrever segura a pasta dele.
  public let sessions: URL
  private let backend: Backend

  public init(
    directory: URL = DiarizationModels.defaultDirectory, sessions: URL? = nil,
    backend: Backend = .live
  ) {
    self.directory = directory
    self.sessions =
      sessions
      ?? directory.deletingLastPathComponent().appending(
        path: "Sessoes", directoryHint: .isDirectory)
    self.backend = backend
  }

  /// A pasta de uma parte, como o FluidAudio a espera.
  public func folder(of part: Part) -> URL {
    let repo: Repo =
      switch part {
      case .v3: .parakeetV3
      case .ultra: .parakeetUltra
      case .vocabulary: .parakeetCtc110m
      }
    return directory.appending(path: repo.folderName, directoryHint: .isDirectory)
  }

  private func isPresent(_ part: Part) -> Bool { backend.isPresent(part, folder(of: part)) }

  /// Todos os arquivos de que o modelo precisa estão no disco e completos (um download
  /// interrompido não conta). O Ultra só vale com o CTC, que o mesmo botão baixa.
  func has(_ version: ParakeetVersion) -> Bool {
    switch version {
    case .v3: isPresent(.v3)
    case .ultra: isPresent(.ultra) && isPresent(.vocabulary)
    }
  }

  /// O modelo em uso: o Ultra, quando está no disco e já carregou (ou não há outro); senão o v3,
  /// se está no disco.
  public var currentVersion: ParakeetVersion? {
    let v3 = has(.v3)
    if has(.ultra), !v3 || ultraHasLoaded { return .ultra }
    return v3 ? .v3 : nil
  }

  /// Há um Parakeet para usar.
  public var isInstalled: Bool { currentVersion != nil }

  /// O que uma gravação que começa agora congela. Sem modelo nenhum, o Ultra: se ele chegar antes
  /// de a gravação virar texto, é ele que a transcreve.
  public var versionForNewRecording: ParakeetVersion { currentVersion ?? .ultra }

  /// O modelo que transcreve uma faixa: o congelado no manifesto da sessão em que ela está (ou o da
  /// nova transcrição pedida, ticket 43), ou o em uso, para uma faixa solta. `nil` quando esse modelo não está no disco. Um manifesto de antes
  /// do ticket 31 não diz o modelo: era o v3.
  public func version(forTrack track: URL) -> ParakeetVersion? {
    let manifest = try? SessionManifest.read(
      from: track.deletingLastPathComponent().appending(path: "manifesto.json"))
    guard let instructions = manifest?.processingInstructions, instructions.engine == .parakeet
    else { return currentVersion }
    let frozen = instructions.parakeetModel ?? .v3
    return has(frozen) ? frozen : nil
  }

  // MARK: Download e migração

  /// A marca de que o Ultra já carregou neste Mac. Fica na pasta dele: some junto se os pesos
  /// forem apagados.
  private var loadedMarker: URL { folder(of: .ultra).appending(path: "timbro-carregado") }
  private var ultraHasLoaded: Bool {
    FileManager.default.fileExists(atPath: loadedMarker.path)
  }

  /// Onde a barra está quando o Ultra termina, e quando o CTC termina. O resto é a conferência.
  private static let ultraShare = 0.84
  private static let vocabularyShare = 0.13

  /// **A ação explícita**: baixa o que falta do Ultra e do CTC para `directory`, confere que
  /// carregam neste Mac e apaga o v3, se nada mais precisa dele. É o único ponto do app que fala
  /// com a rede por causa do Parakeet. `progress` recebe a fração de 0 a 1, sempre crescendo, em
  /// qualquer thread.
  @concurrent
  public func install(progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
    do {
      if !isPresent(.ultra) {
        try await backend.download(.ultra, folder(of: .ultra)) { fraction in
          progress(fraction * Self.ultraShare)
        }
      }
      progress(Self.ultraShare)
      if !isPresent(.vocabulary) {
        try await backend.download(.vocabulary, folder(of: .vocabulary)) { fraction in
          progress(Self.ultraShare + fraction * Self.vocabularyShare)
        }
      }
      progress(Self.ultraShare + Self.vocabularyShare)
    } catch {
      throw TranscriptionError.failed(error.localizedDescription)
    }
    guard has(.ultra) else {
      throw TranscriptionError.failed("o download terminou, mas faltam arquivos do modelo")
    }
    do {
      try await backend.load(folder(of: .ultra), folder(of: .vocabulary))
    } catch {
      throw TranscriptionError.failed("o Parakeet Ultra baixou, mas não carrega")
    }
    guard FileManager.default.createFile(atPath: loadedMarker.path, contents: Data()) else {
      throw TranscriptionError.failed("não deu para gravar na pasta do modelo")
    }
    removeV3IfUnused()
    progress(1)
  }

  /// Apaga a pasta do v3 quando o Ultra já carregou e nenhuma gravação que começou com o v3 está
  /// por transcrever. Chamada depois do download, quando Configurações confere o disco e quando o
  /// app abre.
  public func removeV3IfUnused() {
    let folder = folder(of: .v3)
    guard ultraHasLoaded, has(.ultra), FileManager.default.fileExists(atPath: folder.path),
      !aRecordingStillNeedsV3
    else { return }
    do {
      try FileManager.default.removeItem(at: folder)
      Log.session.notice("Parakeet: o v3 foi apagado depois que o Ultra carregou")
    } catch {
      Log.session.error("Parakeet v3: \(error.localizedDescription, privacy: .private)")
    }
  }

  private var aRecordingStillNeedsV3: Bool {
    SessionStore(root: sessions).sessions().contains { stored in
      guard stored.fate == .interrupted, let instructions = stored.manifest?.processingInstructions,
        instructions.engine == .parakeet
      else { return false }
      return (instructions.parakeetModel ?? .v3) == .v3
    }
  }
}

extension ParakeetModels.Backend {
  /// O disco de verdade e o Hugging Face, pelo FluidAudio.
  public static let live = ParakeetModels.Backend(
    isPresent: { part, folder in
      switch part {
      case .v3: AsrModels.modelsExist(at: folder, version: .v3)
      case .ultra: AsrModels.modelsExist(at: folder, version: .ultra)
      // O reforço lê o `tokenizer.json`, que `modelsExist` não confere.
      case .vocabulary:
        CtcModels.modelsExist(at: folder)
          && FileManager.default.fileExists(atPath: folder.appending(path: "tokenizer.json").path)
      }
    },
    download: { part, folder, progress in
      ModelHub.offlineMode = false
      // Quem carrega o modelo depois volta a ver o modo sem rede.
      defer { ModelHub.offlineMode = true }
      switch part {
      case .v3:
        throw TranscriptionError.failed("o app não baixa mais o Parakeet v3")
      case .ultra:
        let tracker = Mutex(ParakeetInstallProgress())
        _ = try await AsrModels.download(
          to: folder, version: .ultra,
          progressHandler: { raw in
            progress(tracker.withLock { $0.advance(rawFraction: raw.fractionCompleted) })
          })
      case .vocabulary:
        let highest = Mutex(0.0)
        _ = try await CtcModels.download(
          to: folder, variant: .ctc110m,
          progressHandler: { raw in
            let fraction = min(
              max(raw.fractionCompleted.isFinite ? raw.fractionCompleted : 0, 0), 1)
            progress(
              highest.withLock { value in
                value = max(value, fraction)
                return value
              })
          })
      }
    },
    load: { ultra, vocabulary in
      ModelHub.offlineMode = true
      _ = try AsrModels.loadLocal(from: ultra, version: .ultra)
      _ = try await CtcModels.loadDirect(from: vocabulary)
    })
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
