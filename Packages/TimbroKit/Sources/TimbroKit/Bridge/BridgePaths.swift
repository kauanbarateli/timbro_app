import Foundation

/// Onde a ponte mora no disco (especificação, 8.1 e 8.7).
public enum BridgePaths {
  /// Nome do host de Native Messaging, o mesmo que a extensão abre com `connectNative`.
  public static let hostName = "com.kauanbarateli.timbro"
  /// ID Gecko fixo da extensão: o único que o manifesto aceita.
  public static let extensionID = "timbro@kauanbarateli"
  /// Variável de ambiente que troca o caminho do socket. Serve aos testes e ao e2e, para não
  /// disputar o socket com um Timbro de verdade aberto.
  public static let socketOverrideVariable = "TIMBRO_BRIDGE_SOCKET"

  /// `~/Library/Application Support/Timbro`.
  public static var supportDirectory: URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appending(path: "Library/Application Support/Timbro", directoryHint: .isDirectory)
  }

  /// `~/Library/Application Support/Timbro/ponte.sock`, ou o que a variável de ambiente indicar.
  public static func socketURL(environment: [String: String] = ProcessInfo.processInfo.environment)
    -> URL
  {
    if let path = environment[socketOverrideVariable], !path.isEmpty {
      return URL(filePath: path)
    }
    return supportDirectory.appending(path: "ponte.sock", directoryHint: .notDirectory)
  }
}
