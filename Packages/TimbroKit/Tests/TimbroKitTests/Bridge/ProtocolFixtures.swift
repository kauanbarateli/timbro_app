import Foundation

/// As fixtures compartilhadas de `Protocol/`, na raiz do repositório. São a fonte única dos
/// testes de contrato em Swift e em TypeScript, então este alvo só lê, nunca copia.
enum ProtocolFixtures {
  /// `Packages/TimbroKit/Tests/TimbroKitTests/Bridge/ProtocolFixtures.swift` → raiz do repositório.
  static let repositoryRoot: URL = {
    var url = URL(filePath: #filePath)
    for _ in 0..<6 { url.deleteLastPathComponent() }
    return url
  }()

  static let protocolFolder = repositoryRoot.appending(
    path: "Protocol", directoryHint: .isDirectory)
  static let messages = protocolFolder.appending(
    path: "fixtures/messages", directoryHint: .isDirectory)

  static func data(_ relativePath: String, in folder: URL = messages) throws -> Data {
    try Data(contentsOf: folder.appending(path: relativePath))
  }

  static func decode<Value: Decodable>(
    _ type: Value.Type, _ relativePath: String, in folder: URL = messages
  )
    throws -> Value
  {
    try JSONDecoder().decode(type, from: data(relativePath, in: folder))
  }
}
