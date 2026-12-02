import Foundation
import Testing

@testable import TimbroKit

/// Roda um programa do sistema e devolve o que ele escreveu.
@discardableResult
func run(_ program: String, _ arguments: [String]) throws -> String {
  let process = Process()
  process.executableURL = URL(filePath: program)
  process.arguments = arguments
  let pipe = Pipe()
  process.standardOutput = pipe
  process.standardError = pipe
  try process.run()
  let output = try pipe.fileHandleForReading.readToEnd() ?? Data()
  process.waitUntilExit()
  #expect(process.terminationStatus == 0)
  return String(decoding: output, as: UTF8.self)
}

@Suite("Pacote .mcpb do conector")
struct ConnectorBundleTests {
  @Test("o pacote tem o manifesto na raiz e o executável, com a permissão de execução")
  func buildsAPackage() throws {
    let bench = try MCPBench()
    let executable = bench.root.appending(path: "timbro-mcp")
    try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
    let package = bench.root.appending(path: "Conector/Timbro.mcpb")

    try ConnectorBundle.write(executable: executable, version: "0.1.0", to: package)

    // `zipinfo` lê os atributos do zip, que é o que o Claude Desktop usa para pôr o bit de
    // execução ao extrair.
    let listing = try run("/usr/bin/zipinfo", [package.path])
    let server = try #require(
      listing.split(separator: "\n").first { $0.hasSuffix("server/timbro-mcp") })
    #expect(server.hasPrefix("-rwxr-xr-x"))
    #expect(!listing.contains("__MACOSX"))

    let extracted = bench.root.appending(path: "extraido", directoryHint: .isDirectory)
    try run("/usr/bin/ditto", ["-x", "-k", package.path, extracted.path])
    #expect(
      try Data(contentsOf: extracted.appending(path: "server/timbro-mcp"))
        == Data(contentsOf: executable))

    let manifest = try #require(
      try JSONSerialization.jsonObject(
        with: Data(contentsOf: extracted.appending(path: "manifest.json"))) as? [String: Any])
    #expect(manifest["manifest_version"] as? String == "0.3")
    #expect(manifest["name"] as? String == "timbro")
    #expect(manifest["display_name"] as? String == "Timbro")
    #expect(manifest["version"] as? String == "0.1.0")
    #expect((manifest["author"] as? [String: Any])?["name"] as? String == "Timbro")
    #expect((manifest["description"] as? String)?.isEmpty == false)
    let packaged = try #require(manifest["server"] as? [String: Any])
    #expect(packaged["type"] as? String == "binary")
    #expect(packaged["entry_point"] as? String == "server/timbro-mcp")
    let config = try #require(packaged["mcp_config"] as? [String: Any])
    #expect(config["command"] as? String == "${__dirname}/server/timbro-mcp")
    #expect((config["args"] as? [String])?.isEmpty == true)
    let tools = try #require(manifest["tools"] as? [[String: Any]])
    #expect(
      tools.compactMap { $0["name"] as? String }
        == ["list_meetings", "read_meeting", "search_meetings"])
    #expect((manifest["compatibility"] as? [String: Any])?["platforms"] as? [String] == ["darwin"])
  }

  @Test("gravar de novo substitui o pacote anterior")
  func replacesAPreviousPackage() throws {
    let bench = try MCPBench()
    let executable = bench.root.appending(path: "timbro-mcp")
    let package = bench.root.appending(path: "Timbro.mcpb")
    try Data("um".utf8).write(to: executable)
    try ConnectorBundle.write(executable: executable, version: "0.1.0", to: package)
    try Data("dois".utf8).write(to: executable)
    try ConnectorBundle.write(executable: executable, version: "0.2.0", to: package)

    let extracted = bench.root.appending(path: "extraido", directoryHint: .isDirectory)
    try run("/usr/bin/ditto", ["-x", "-k", package.path, extracted.path])
    #expect(
      try String(contentsOf: extracted.appending(path: "server/timbro-mcp"), encoding: .utf8)
        == "dois")
    // Nenhum arquivo ou pasta temporária fica para trás.
    #expect(
      try FileManager.default.contentsOfDirectory(atPath: bench.root.path).sorted()
        == ["Reuniões", "Timbro.mcpb", "extraido", "timbro-mcp"])
  }

  @Test("sem o executável, não nasce pacote nenhum")
  func requiresTheExecutable() throws {
    let bench = try MCPBench()
    let package = bench.root.appending(path: "Timbro.mcpb")
    #expect(throws: (any Error).self) {
      try ConnectorBundle.write(
        executable: bench.root.appending(path: "nada"), version: "0.1.0", to: package)
    }
    #expect(!FileManager.default.fileExists(atPath: package.path))
  }
}

@Suite("Preferências lidas pelo conector")
struct ConnectorPreferencesTests {
  @Test("a pasta de destino é a que o app guardou em Configurações › Arquivos")
  func readsTheAppDestination() throws {
    let store = TestDefaults()
    defer { store.cleanUp() }
    let environment = [ConnectorPreferences.suiteVariable: store.name]
    #expect(
      ConnectorPreferences.destination(environment: environment) == Preferences.defaultDestination)

    let chosen = URL(filePath: "/Volumes/Trabalho/Atas", directoryHint: .isDirectory)
    Preferences(defaults: store.defaults).destinationFolder = chosen
    #expect(ConnectorPreferences.destination(environment: environment) == chosen)
  }

  @Test("sem a variável de teste, o domínio é o do app")
  func defaultsToTheAppDomain() {
    #expect(ConnectorPreferences.suite(environment: [:]) == "com.kauanbarateli.timbro")
    #expect(
      ConnectorPreferences.suite(environment: [ConnectorPreferences.suiteVariable: ""])
        == "com.kauanbarateli.timbro")
  }
}
