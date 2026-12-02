import Foundation

/// Acha o `claude` do Mac, para a organização das reuniões (ticket 24) e para o conector
/// (ticket 22). Um app aberto pelo Finder não herda o `PATH` do Terminal: primeiro os lugares em
/// que os instaladores o põem, depois um shell de login.
public struct ClaudeLocator: Equatable, Sendable {
  public var candidates: [URL]
  /// O shell a consultar se nenhum candidato existir. `nil` não consulta shell nenhum.
  public var loginShell: URL?
  private static let shellTimeout: Duration = .seconds(8)

  public init(
    candidates: [URL] = ClaudeLocator.knownPlaces(),
    loginShell: URL? = ClaudeLocator.userShell()
  ) {
    self.candidates = candidates
    self.loginShell = loginShell
  }

  /// O instalador nativo, o antigo, o Homebrew e os gerenciadores de pacotes do Node.
  public static func knownPlaces(
    home: URL = FileManager.default.homeDirectoryForCurrentUser
  ) -> [URL] {
    [
      home.appending(path: ".local/bin/claude"),
      home.appending(path: ".claude/local/claude"),
      URL(filePath: "/opt/homebrew/bin/claude"),
      URL(filePath: "/usr/local/bin/claude"),
      home.appending(path: ".npm-global/bin/claude"),
      home.appending(path: ".bun/bin/claude"),
      home.appending(path: ".volta/bin/claude"),
      home.appending(path: "Library/pnpm/claude"),
    ]
  }

  public static func userShell(
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) -> URL {
    URL(filePath: environment["SHELL"].flatMap { $0.hasPrefix("/") ? $0 : nil } ?? "/bin/zsh")
  }

  @concurrent
  public func locate() async -> URL? {
    if let found = candidates.first(where: Self.isExecutableFile) { return found }
    guard let loginShell else { return nil }
    // `-l` lê o perfil de login; `-i` também o `.zshrc`, onde muita gente acrescenta o PATH.
    for flags in ["-lc", "-ilc"] {
      let output = try? await Subprocess.run(
        Subprocess.Command(
          executable: loginShell, arguments: [flags, "command -v claude"],
          environment: ProcessInfo.processInfo.environment,
          directory: FileManager.default.temporaryDirectory, timeout: Self.shellTimeout))
      guard let output, !output.timedOut else { continue }
      // O perfil pode escrever o que quiser antes: vale o último caminho absoluto.
      let found = String(decoding: output.data, as: UTF8.self)
        .split(whereSeparator: \.isNewline)
        .reversed()
        .map { URL(filePath: $0.trimmingCharacters(in: .whitespaces)) }
        .first { $0.lastPathComponent == "claude" && Self.isExecutableFile($0) }
      if let found { return found }
    }
    return nil
  }

  private static func isExecutableFile(_ url: URL) -> Bool {
    var isDirectory: ObjCBool = false
    return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
      && !isDirectory.boolValue && FileManager.default.isExecutableFile(atPath: url.path)
  }
}
