import Foundation

/// `limpeza.json`, na pasta da sessão: o andamento da limpeza no Mac, fala por fala. É o que faz
/// um app que caiu no meio continuá-la ao reabrir. Tem texto da reunião, como o `documento.json`,
/// e some com a pasta.
struct CleanupRecord: Codable, Equatable {
  static let fileName = "limpeza.json"

  enum Stage: String, Codable {
    case pending, failed, done
  }

  var schema = 1
  var stage = Stage.pending
  var failure: CleanupFailure?
  /// O que já saiu de cada fala, pelo identificador dela.
  var utterances: [String: UtteranceCleanup] = [:]
  /// A pessoa já fechou a sessão: resolvida a limpeza, vale a retenção.
  var isClosed = false

  static func read(in folder: URL) -> CleanupRecord? {
    guard let data = try? Data(contentsOf: folder.appending(path: fileName)) else { return nil }
    return try? JSONDecoder().decode(CleanupRecord.self, from: data)
  }

  func write(in folder: URL) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    do {
      try encoder.encode(self).write(to: folder.appending(path: Self.fileName), options: .atomic)
    } catch {
      Log.session.error(
        "\(Self.fileName, privacy: .public): \(error.localizedDescription, privacy: .private)")
    }
  }

  static func remove(in folder: URL) {
    try? FileManager.default.removeItem(at: folder.appending(path: fileName))
  }
}
