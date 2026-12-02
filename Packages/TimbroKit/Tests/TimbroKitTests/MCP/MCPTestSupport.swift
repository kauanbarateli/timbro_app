import Foundation
import Testing

@testable import TimbroKit

/// Uma pasta de destino de teste e um servidor MCP que a lê. As reuniões são os arquivos-ouro
/// (escritos à mão a partir da seção 11 da especificação) ou o que o `MarkdownRenderer` gera:
/// nada de reunião de verdade.
final class MCPBench {
  let root: URL
  let destination: URL

  init(createDestination: Bool = true) throws {
    root = FileManager.default.temporaryDirectory
      .appending(path: "timbro-mcp-\(UUID().uuidString)", directoryHint: .isDirectory)
    destination = root.appending(path: "Reuniões", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(
      at: createDestination ? destination : root, withIntermediateDirectories: true)
  }

  deinit {
    try? FileManager.default.removeItem(at: root)
  }

  func write(_ text: String, as name: String, in folder: URL? = nil) throws {
    let folder = folder ?? destination
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(text.utf8).write(to: folder.appending(path: name))
  }

  func addGolden(_ golden: String, as name: String) throws {
    try write(try TimbroKitTests.golden(golden), as: name)
  }

  func server(pageCharacters: Int = 60_000) -> MCPServer {
    let destination = self.destination
    return MCPServer(version: "0.1.0", pageCharacters: pageCharacters) { destination }
  }
}

/// A resposta do servidor a uma linha, já lida como JSON.
struct MCPReply {
  let object: [String: Any]
  let raw: String

  var result: [String: Any]? { object["result"] as? [String: Any] }
  var errorCode: Int? { (object["error"] as? [String: Any])?["code"] as? Int }

  /// Os textos do conteúdo de uma resposta de `tools/call`.
  var texts: [String] {
    (result?["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String } ?? []
  }

  var isToolError: Bool { result?["isError"] as? Bool ?? false }

  /// O primeiro texto lido como objeto JSON (`list_meetings` e `search_meetings`).
  func jsonText() throws -> [String: Any] {
    let text = try #require(texts.first)
    return try #require(
      try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
  }
}

extension MCPServer {
  /// Manda uma linha e devolve a resposta, se houver.
  func send(_ line: String) throws -> MCPReply? {
    guard let data = handle(Data(line.utf8)) else { return nil }
    let text = try #require(String(data: data, encoding: .utf8))
    #expect(!text.contains("\n"), "a resposta precisa caber numa linha")
    let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(object["jsonrpc"] as? String == "2.0")
    return MCPReply(object: object, raw: text)
  }

  func request(_ method: String, _ params: [String: Any]? = nil, id: Int = 7) throws -> MCPReply {
    var message: [String: Any] = ["jsonrpc": "2.0", "id": id, "method": method]
    if let params { message["params"] = params }
    let data = try JSONSerialization.data(withJSONObject: message)
    return try #require(try send(String(decoding: data, as: UTF8.self)))
  }

  func call(_ tool: String, _ arguments: [String: Any] = [:]) throws -> MCPReply {
    try request("tools/call", ["name": tool, "arguments": arguments])
  }
}
