import Foundation
import Testing

@testable import TimbroKit

/// O transporte stdio: uma mensagem por linha, e na saída nada além de respostas. A entrada e a
/// saída são arquivos, para a leitura vir em pedaços como num cano.
@Suite("Servidor MCP: stdio")
struct MCPStdioTests {
  private func serve(_ input: String) throws -> (status: Int32, lines: [String]) {
    let bench = try MCPBench()
    let inputFile = bench.root.appending(path: "entrada")
    let outputFile = bench.root.appending(path: "saida")
    try Data(input.utf8).write(to: inputFile)
    try Data().write(to: outputFile)
    let reading = try FileHandle(forReadingFrom: inputFile)
    let writing = try FileHandle(forWritingTo: outputFile)
    defer {
      try? reading.close()
      try? writing.close()
    }
    let status = bench.server().serve(
      input: reading.fileDescriptor, output: writing.fileDescriptor)
    let output = try String(contentsOf: outputFile, encoding: .utf8)
    #expect(output.isEmpty || output.hasSuffix("\n"))
    return (status, output.split(separator: "\n").map(String.init))
  }

  private func id(_ line: String) throws -> Int? {
    let object = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
    return object?["id"] as? Int
  }

  @Test("responde uma linha por pedido, na ordem, e termina quando a entrada fecha")
  func conversation() throws {
    let result = try serve(
      #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{}}}"#
        + "\r\n" + #"{"jsonrpc":"2.0","method":"notifications/initialized"}"# + "\n\n"
        + #"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"# + "\n"
        // A última linha pode chegar sem a quebra.
        + #"{"jsonrpc":"2.0","id":3,"method":"ping"}"#)
    #expect(result.status == 0)
    #expect(try result.lines.map(id) == [1, 2, 3])
  }

  @Test("uma linha enorme ganha um erro só, e a conversa continua")
  func survivesAGiantLine() throws {
    let result = try serve(
      String(repeating: "x", count: 3_000_000) + "\n"
        + #"{"jsonrpc":"2.0","id":2,"method":"ping"}"# + "\n")
    #expect(result.lines.count == 2)
    #expect(result.lines.first?.contains("-32600") == true)
    #expect(try result.lines.last.map(id) == 2)
  }

  @Test("sem entrada, não escreve nada")
  func emptyInput() throws {
    let result = try serve("")
    #expect(result.status == 0)
    #expect(result.lines.isEmpty)
  }
}
