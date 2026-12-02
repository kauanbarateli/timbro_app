import Foundation

/// Como o `timbro-mcp` descobre a pasta de destino: nas preferências do app, relidas a cada
/// pedido. Quem muda **Configurações › Arquivos** muda o que o conector lê.
public enum ConnectorPreferences {
  /// O domínio das preferências do app instalado.
  static let appDomain = "com.kauanbarateli.timbro"
  /// Para testes: outro conjunto de preferências no lugar do do app.
  public static let suiteVariable = "TIMBRO_PREFERENCES_SUITE"

  static func suite(environment: [String: String]) -> String {
    guard let suite = environment[suiteVariable], !suite.isEmpty else { return appDomain }
    return suite
  }

  public static func destination(
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) -> URL {
    let name = suite(environment: environment)
    // O `UserDefaults` recusa o próprio identificador do processo como nome de conjunto.
    let defaults =
      name == Bundle.main.bundleIdentifier ? .standard : UserDefaults(suiteName: name) ?? .standard
    return Preferences(defaults: defaults).effectiveDestination
  }
}
