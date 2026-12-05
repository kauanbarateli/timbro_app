import Foundation

/// `transcricao-na-nuvem.json`, na pasta da sessão: o que já foi enviado e pedido de cada faixa, para
/// a recuperação depois de uma queda consultar o mesmo pedido sem subir o áudio de novo (ticket 34).
/// Some quando o documento sai.
struct CloudRecord: Codable, Equatable, Sendable {
  static let fileName = "transcricao-na-nuvem.json"
  static let currentSchema = 1

  struct Track: Codable, Equatable, Sendable {
    /// A referência do áudio enviado, que o pedido usa.
    var upload: String?
    /// O identificador do pedido de transcrição.
    var request: String?
    /// Onde cada instante do áudio enviado está na faixa, quando houve corte (ticket 39).
    var map: TimeMap?
    /// O resultado, já baixado: gravado aqui antes de a transcrição ser apagada no serviço.
    var transcript: CloudTranscript?
  }

  var schema = currentSchema
  var settings: CloudSettings
  /// Pela chave do manifesto (`microphone`, `remote`).
  var tracks: [String: Track] = [:]

  /// O registro da pasta, ou um vazio se não há, não abre ou é de outra escolha.
  static func read(in folder: URL, settings: CloudSettings) -> CloudRecord {
    guard let record = read(in: folder), record.settings == settings else {
      return CloudRecord(settings: settings)
    }
    return record
  }

  static func read(in folder: URL) -> CloudRecord? {
    guard let data = try? Data(contentsOf: folder.appending(path: fileName)),
      let record = try? JSONDecoder().decode(CloudRecord.self, from: data),
      record.schema == currentSchema
    else { return nil }
    return record
  }

  func write(in folder: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    try encoder.encode(self).write(to: folder.appending(path: Self.fileName), options: .atomic)
  }

  static func remove(in folder: URL) {
    let url = folder.appending(path: fileName)
    guard FileManager.default.fileExists(atPath: url.path) else { return }
    do {
      try FileManager.default.removeItem(at: url)
    } catch {
      Log.session.error("Registro da nuvem: \(error.localizedDescription, privacy: .private)")
    }
  }
}
