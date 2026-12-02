import Foundation

/// `manifesto.json`: o que a pasta da sessão precisa dizer para ser retomada. É regravado a cada
/// transição de estado.
struct SessionManifest: Codable, Equatable {
  var schema = 1
  var id: UUID
  /// O `kind` do estado: recording, processing, saved ou failed.
  var state: String
  var step: String?
  var startedAt: Date
  var endedAt: Date?
  /// Segundos de linha do tempo, sem pausas.
  var duration: TimeInterval?
  /// Papel da faixa para o nome do arquivo na pasta da sessão.
  var tracks: [String: String]
  var microphoneUID: String?
  /// Nome do `.md` exportado, sem a pasta.
  var exportedFile: String?
  var version: Int?
  /// Qual etapa falhou: capture, storage, transcription ou export.
  var failure: String?
  var updatedAt: Date

  static func read(from url: URL) throws -> SessionManifest {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try decoder.decode(SessionManifest.self, from: Data(contentsOf: url))
  }

  func write(to url: URL) throws {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(self).write(to: url, options: .atomic)
  }
}
