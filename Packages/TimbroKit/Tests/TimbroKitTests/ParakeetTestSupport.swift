import Foundation
import Synchronization

@testable import TimbroKit

/// O disco e a rede do Parakeet nos testes: cada pasta de modelo "existe" se tem o arquivo
/// `pronto`, o download o escreve e a carga pode ser mandada falhar. Nada sai do Mac.
final class FakeParakeetRepositories: Sendable {
  let root: URL
  private struct State {
    var failsDownload = false
    var failsLoad = false
    var downloads: [ParakeetModels.Part] = []
    var loads = 0
  }
  private let state = Mutex(State())

  private let sessions: URL?

  /// `sessions` põe a pasta das sessões fora da raiz do teste, para olhar as de uma `Session`.
  init(sessions: URL? = nil) throws {
    self.sessions = sessions
    root = FileManager.default.temporaryDirectory.appending(
      path: "timbro-parakeet-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: modelsFolder, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: sessionsFolder, withIntermediateDirectories: true)
  }

  var modelsFolder: URL { root.appending(path: "Modelos", directoryHint: .isDirectory) }
  var sessionsFolder: URL {
    sessions ?? root.appending(path: "Sessoes", directoryHint: .isDirectory)
  }

  var failsDownload: Bool {
    get { state.withLock { $0.failsDownload } }
    set { state.withLock { $0.failsDownload = newValue } }
  }
  var failsLoad: Bool {
    get { state.withLock { $0.failsLoad } }
    set { state.withLock { $0.failsLoad = newValue } }
  }
  var downloads: [ParakeetModels.Part] { state.withLock { $0.downloads } }
  var loads: Int { state.withLock { $0.loads } }

  var models: ParakeetModels {
    ParakeetModels(
      directory: modelsFolder, sessions: sessionsFolder,
      backend: ParakeetModels.Backend(
        isPresent: { _, folder in
          FileManager.default.fileExists(atPath: folder.appending(path: "pronto").path)
        },
        download: { [self] part, folder, progress in
          state.withLock { $0.downloads.append(part) }
          progress(0.4)
          if failsDownload { throw URLError(.notConnectedToInternet) }
          try Self.write(at: folder)
          progress(1)
        },
        load: { [self] _, _ in
          state.withLock { $0.loads += 1 }
          if failsLoad { throw URLError(.cannotDecodeContentData) }
        }))
  }

  /// Põe uma parte no disco, como se já tivesse sido baixada.
  func put(_ part: ParakeetModels.Part) throws {
    try Self.write(at: models.folder(of: part))
  }

  func has(_ part: ParakeetModels.Part) -> Bool {
    FileManager.default.fileExists(atPath: models.folder(of: part).path)
  }

  private static func write(at folder: URL) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data("pronto".utf8).write(to: folder.appending(path: "pronto"))
  }

  /// Uma pasta de sessão com o manifesto no estado pedido e as instruções congeladas.
  @discardableResult
  func putSession(
    state: String, engine: TranscriptionEngine, model: ParakeetVersion?, failure: String? = nil
  ) throws -> URL {
    let id = UUID()
    let folder = sessionsFolder.appending(
      path: id.uuidString.lowercased(), directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var instructions = LocalInstructions(engine: engine)
    instructions.parakeetModel = model
    var manifest = SessionManifest(
      id: id, state: state, startedAt: Date(timeIntervalSince1970: 0), tracks: [:],
      updatedAt: Date(timeIntervalSince1970: 0))
    manifest.instructions = instructions
    manifest.failure = failure
    try manifest.write(to: folder.appending(path: "manifesto.json"))
    return folder
  }

  func cleanUp() {
    try? FileManager.default.removeItem(at: root)
  }
}
