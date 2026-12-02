import Foundation

/// Grava em disco o que o host recebe. Cada linha é fechada e descarregada na hora: um encerramento à força não perde sinais.
public struct Recorder: Sendable {
  public let baseDirectory: URL

  public init(baseDirectory: URL) {
    self.baseDirectory = baseDirectory
  }

  /// `<base>/<cenário>/sinais.jsonl`: só mensagens recebidas, cada uma com `receivedAt`. É o que a pontuação lê.
  public func appendReceived(scenario: String, receivedAt: Int64, message: Data) {
    var line = Data(#"{"receivedAt":\#(receivedAt),"message":"#.utf8)
    line.append(Self.singleLine(message))
    line.append(Data("}\n".utf8))
    append(line, to: file(scenario, "sinais.jsonl"))
  }

  /// Mensagem recebida que não é JSON. Fica registrada em base64 para diagnóstico.
  public func appendUnparseable(scenario: String, receivedAt: Int64, bytes: Data) {
    let line = #"{"receivedAt":\#(receivedAt),"unparseable":"\#(bytes.prefix(2048).base64EncodedString())","bytes":\#(bytes.count)}"# + "\n"
    append(Data(line.utf8), to: file(scenario, "sinais.jsonl"))
  }

  /// `<base>/<cenário>/host.jsonl`: ciclo de vida do processo e respostas enviadas.
  public func appendHostEvent(scenario: String, at: Int64, event: String, detail: [String: Any] = [:]) {
    var object = detail
    object["at"] = at
    object["event"] = event
    guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return }
    append(data + Data("\n".utf8), to: file(scenario, "host.jsonl"))
  }

  /// Arquivos grandes (amostra de DOM, traço de mutações) vão para uma subpasta do cenário.
  @discardableResult
  public func writeArtifact(scenario: String, subdirectory: String, name: String, data: Data) -> URL? {
    let directory = baseDirectory.appendingPathComponent(scenario).appendingPathComponent(subdirectory)
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      let url = directory.appendingPathComponent(name)
      try data.write(to: url, options: .atomic)
      return url
    } catch {
      return nil
    }
  }

  func file(_ scenario: String, _ name: String) -> URL {
    baseDirectory.appendingPathComponent(scenario).appendingPathComponent(name)
  }

  func append(_ data: Data, to url: URL) {
    let manager = FileManager.default
    do {
      try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      if !manager.fileExists(atPath: url.path) { manager.createFile(atPath: url.path, contents: nil) }
      let handle = try FileHandle(forWritingTo: url)
      defer { try? handle.close() }
      try handle.seekToEnd()
      try handle.write(contentsOf: data)
    } catch {
      FileHandle.standardError.write(Data("timbro-spike-host: falha ao gravar \(url.lastPathComponent): \(error)\n".utf8))
    }
  }

  /// JSON.stringify do navegador não gera quebra de linha, mas o jsonl exige uma linha por registro.
  static func singleLine(_ json: Data) -> Data {
    guard json.contains(0x0A) || json.contains(0x0D),
      let object = try? JSONSerialization.jsonObject(with: json),
      let compact = try? JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes])
    else { return json }
    return compact
  }
}
