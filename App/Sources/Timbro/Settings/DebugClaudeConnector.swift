#if DEBUG
  import Foundation
  import TimbroKit

  /// O conector do modo falso (`--fake-session`, `--preferences-suite`): tudo numa pasta pessoal
  /// descartável, e nada é aberto no Claude Desktop de verdade.
  ///
  /// A pasta é `TIMBRO_CONNECTOR_HOME`, para um teste prepará-la, ou uma temporária. O Claude
  /// Desktop "existe" se há `Applications/Claude.app` dentro dela, e o `claude` só é procurado em
  /// `.local/bin/claude` dentro dela. Nunca a pasta pessoal de verdade.
  @MainActor
  enum DebugClaudeConnector {
    static let homeVariable = "TIMBRO_CONNECTOR_HOME"
    /// Os pacotes que o app teria aberto no Claude Desktop.
    private(set) static var opened: [URL] = []

    /// A pasta pessoal do usuário segundo o sistema, que `HOME` e `CFFIXED_USER_HOME` não mudam.
    static var realHome: URL {
      URL(
        filePath: getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? "/",
        directoryHint: .isDirectory)
    }

    static func isThrowaway(_ home: URL) -> Bool {
      home.standardizedFileURL.resolvingSymlinksInPath().path
        != realHome.standardizedFileURL.resolvingSymlinksInPath().path
    }

    static var home: URL {
      if let path = ProcessInfo.processInfo.environment[homeVariable], !path.isEmpty {
        let chosen = URL(filePath: path, directoryHint: .isDirectory)
        if isThrowaway(chosen) { return chosen }
      }
      return FileManager.default.temporaryDirectory.appending(
        path: "TimbroConnector-\(ProcessInfo.processInfo.processIdentifier)",
        directoryHint: .isDirectory)
    }

    static func model(home: URL = home, bundle: URL = Bundle.main.bundleURL)
      -> ClaudeConnectorModel
    {
      let version = ClaudeConnectorModel.appVersion
      return ClaudeConnectorModel(
        makeConnector: {
          let desktop = home.appending(path: "Applications/Claude.app")
          return ClaudeConnector(
            locations: ClaudeConnector.Locations(
              home: home,
              bundledExecutable: bundle.appending(
                path: "Contents/Helpers/\(ClaudeConnector.executableName)"),
              appBundle: bundle,
              desktopApp: FileManager.default.fileExists(atPath: desktop.path) ? desktop : nil,
              claude: ClaudeLocator(
                candidates: [home.appending(path: ".local/bin/claude")], loginShell: nil)),
            version: version)
        },
        openPackage: { package, _ in
          opened.append(package)
          return true
        })
    }
  }
#endif
