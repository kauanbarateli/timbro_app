import Foundation

/// O pacote `.mcpb` do conector, para o Claude Desktop: um zip com o `manifest.json` na raiz e o
/// executável dentro, em `server/`. O Claude Desktop o copia para a pasta dele, então atualizar o
/// Timbro não muda o conector instalado: é preciso instalar de novo.
public enum ConnectorBundle {
  /// O nome e o autor no manifesto. Juntos, reconhecem o conector entre as extensões instaladas.
  static let name = "timbro"
  static let author = "Timbro"
  static let executablePath = "server/\(ClaudeConnector.executableName)"

  public enum BundleError: Error, Equatable {
    case packingFailed(status: Int32)
  }

  static func manifest(version: String) -> [String: Any] {
    [
      "manifest_version": "0.3",
      "name": name,
      "display_name": "Timbro",
      "version": version,
      "description": "Lê as reuniões salvas pelo Timbro neste Mac. Só leitura: lista, lê e "
        + "busca. Por aqui, o texto de uma reunião só vai para o Claude quando um pedido seu o "
        + "lê.",
      "author": ["name": author],
      "server": [
        "type": "binary",
        "entry_point": executablePath,
        "mcp_config": [
          "command": "${__dirname}/\(executablePath)", "args": [String](),
          "env": [String: String](),
        ],
      ],
      "tools": MeetingTools.definitions.map {
        ["name": $0["name"] ?? "", "description": $0["title"] ?? ""]
      },
      "compatibility": ["platforms": ["darwin"]],
    ]
  }

  /// Grava o pacote em `destination`, trocando o anterior de uma vez.
  public static func write(executable: URL, version: String, to destination: URL) throws {
    let files = FileManager.default
    let folder = destination.deletingLastPathComponent()
    try files.createDirectory(at: folder, withIntermediateDirectories: true)
    let staging = folder.appending(path: ".\(UUID().uuidString)", directoryHint: .isDirectory)
    let package = folder.appending(path: ".\(UUID().uuidString).mcpb")
    defer {
      try? files.removeItem(at: staging)
      try? files.removeItem(at: package)
    }

    let server = staging.appending(path: executablePath)
    try files.createDirectory(
      at: server.deletingLastPathComponent(), withIntermediateDirectories: true)
    try files.copyItem(at: executable, to: server)
    try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: server.path)
    try JSONSerialization.data(
      withJSONObject: manifest(version: version),
      options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    ).write(to: staging.appending(path: "manifest.json"))

    let ditto = Process()
    ditto.executableURL = URL(filePath: "/usr/bin/ditto")
    ditto.arguments = [
      "-c", "-k", "--norsrc", "--noextattr", "--noqtn", staging.path, package.path,
    ]
    try ditto.run()
    ditto.waitUntilExit()
    guard ditto.terminationStatus == 0 else {
      throw BundleError.packingFailed(status: ditto.terminationStatus)
    }
    guard rename(package.path, destination.path) == 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
  }
}
