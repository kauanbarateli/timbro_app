import Foundation
import Testing

@testable import TimbroKit

/// O protocolo como a especificação oficial do MCP o descreve (revisão 2025-11-25, ciclo de vida
/// com `initialize`), sobre uma linha de JSON-RPC por mensagem.
@Suite("Servidor MCP: protocolo")
struct MCPProtocolTests {
  @Test("initialize aceita a versão pedida e anuncia só ferramentas")
  func initializeEchoesASupportedVersion() throws {
    let bench = try MCPBench()
    let reply = try bench.server().request(
      "initialize",
      [
        "protocolVersion": "2025-06-18", "capabilities": [String: Any](),
        "clientInfo": ["name": "teste", "version": "1"],
      ], id: 1)

    #expect(reply.object["id"] as? Int == 1)
    let result = try #require(reply.result)
    #expect(result["protocolVersion"] as? String == "2025-06-18")
    let capabilities = try #require(result["capabilities"] as? [String: Any])
    #expect(Array(capabilities.keys) == ["tools"])
    let info = try #require(result["serverInfo"] as? [String: Any])
    #expect(info["name"] as? String == "timbro")
    #expect(info["version"] as? String == "0.1.0")
    let instructions = try #require(result["instructions"] as? String)
    #expect(instructions.contains("só de leitura"))
  }

  @Test("uma versão que o servidor não conhece recebe a mais nova que ele fala")
  func initializeAnswersWithTheLatestVersion() throws {
    let bench = try MCPBench()
    let reply = try bench.server().request(
      "initialize", ["protocolVersion": "1999-01-01", "capabilities": [String: Any]()])
    #expect(reply.result?["protocolVersion"] as? String == "2025-11-25")
  }

  @Test("notificações e respostas não ganham resposta; ping ganha um objeto vazio")
  func silentMessagesAndPing() throws {
    let bench = try MCPBench()
    let server = bench.server()

    #expect(try server.send(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
    #expect(
      try server.send(#"{"jsonrpc":"2.0","method":"notifications/cancelled","params":{}}"#) == nil)
    #expect(try server.send(#"{"jsonrpc":"2.0","id":3,"result":{}}"#) == nil)
    #expect(try server.send("   ") == nil)
    let ping = try server.request("ping", id: 9)
    #expect(ping.object["id"] as? Int == 9)
    #expect(try #require(ping.result).isEmpty)
  }

  @Test("o id volta como veio, texto ou número")
  func echoesTheRequestID() throws {
    let bench = try MCPBench()
    let reply = try #require(
      try bench.server().send(#"{"jsonrpc":"2.0","id":"abc-1","method":"ping"}"#))
    #expect(reply.object["id"] as? String == "abc-1")
  }

  @Test(
    "mensagem quebrada, lote, método desconhecido e a sonda da revisão nova recebem o código certo",
    arguments: [
      (#"{"jsonrpc":"2.0","id":1,"#, -32700),
      (#"[{"jsonrpc":"2.0","id":1,"method":"ping"}]"#, -32600),
      (#""ping""#, -32600),
      (#"{"jsonrpc":"2.0","id":1}"#, -32600),
      (#"{"jsonrpc":"1.0","id":1,"method":"ping"}"#, -32600),
      (#"{"jsonrpc":"2.0","id":true,"method":"ping"}"#, -32600),
      (#"{"jsonrpc":"2.0","id":1,"method":"resources/list"}"#, -32601),
      // Um cliente das duas eras sonda assim e, com um erro que não é dos modernos, volta ao
      // `initialize` (revisão 2026-07-28, "backward compatibility").
      (#"{"jsonrpc":"2.0","id":1,"method":"server/discover"}"#, -32601),
    ])
  func errors(line: String, code: Int) throws {
    let bench = try MCPBench()
    let reply = try #require(try bench.server().send(line))
    #expect(reply.errorCode == code)
  }

  @Test("uma linha grande demais é recusada sem ser interpretada")
  func oversizedLine() throws {
    let bench = try MCPBench()
    let line =
      #"{"jsonrpc":"2.0","id":1,"method":"ping","params":{"x":""#
      + String(repeating: "a", count: 1_100_000) + #""}}"#
    let reply = try #require(try bench.server().send(line))
    #expect(reply.errorCode == -32600)
    #expect(reply.object["id"] is NSNull)
  }

  @Test("tools/list anuncia três ferramentas, todas só de leitura e sem mundo aberto")
  func toolList() throws {
    let bench = try MCPBench()
    let reply = try bench.server().request("tools/list")
    let tools = try #require(reply.result?["tools"] as? [[String: Any]])
    #expect(
      tools.compactMap { $0["name"] as? String }
        == ["list_meetings", "read_meeting", "search_meetings"])
    for tool in tools {
      let annotations = try #require(tool["annotations"] as? [String: Any])
      #expect(annotations["readOnlyHint"] as? Bool == true)
      #expect(annotations["destructiveHint"] as? Bool == false)
      #expect(annotations["openWorldHint"] as? Bool == false)
      let schema = try #require(tool["inputSchema"] as? [String: Any])
      #expect(schema["type"] as? String == "object")
      #expect((tool["description"] as? String)?.isEmpty == false)
    }
    let read = try #require(tools[1]["inputSchema"] as? [String: Any])
    #expect(read["required"] as? [String] == ["id"])
  }

  @Test("tools/list com cursor que o servidor nunca deu é um parâmetro inválido")
  func unknownCursor() throws {
    let bench = try MCPBench()
    #expect(try bench.server().request("tools/list", ["cursor": "x"]).errorCode == -32602)
  }

  @Test("ferramenta desconhecida e chamada sem nome são parâmetros inválidos")
  func unknownTool() throws {
    let bench = try MCPBench()
    let server = bench.server()
    #expect(try server.call("delete_meeting").errorCode == -32602)
    #expect(try server.request("tools/call", [:]).errorCode == -32602)
  }
}
