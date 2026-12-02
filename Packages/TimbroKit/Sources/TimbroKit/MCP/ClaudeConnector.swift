import Darwin
import Foundation

/// O conector do Timbro para o Claude: o `timbro-mcp` no Claude Desktop (pacote `.mcpb`) e no
/// Claude Code (`claude mcp add`), ticket 22.
///
/// - **Claude Desktop:** o Timbro só gera o pacote; o app o abre no Claude Desktop, que mostra o
///   próprio diálogo de instalação e copia a extensão para as pastas dele. Remover apaga essa
///   extensão, as configurações dela e a linha na lista.
/// - **Claude Code:** o Timbro roda `claude mcp add` e `claude mcp remove` no escopo do usuário.
///   Nunca edita o `.claude.json`: só o lê para dizer o estado.
///
/// Nos dois, só mexe no que é do Timbro.
public struct ClaudeConnector: Sendable {
  public static let executableName = "timbro-mcp"
  /// O nome do servidor no Claude Code.
  static let serverName = "timbro"
  /// Quanto esperar o `claude` terminar.
  private static let commandTimeout: TimeInterval = 30

  /// Onde o conector pisa. Os testes e o modo falso trocam tudo por pastas descartáveis.
  public struct Locations: Equatable, Sendable {
    public var home: URL
    /// O `timbro-mcp` que vai dentro do app (`Contents/Helpers`).
    public var bundledExecutable: URL
    /// O app que está rodando. Dentro de `/Applications`, o Claude Code aponta para o executável do
    /// próprio app; fora, para uma cópia, que sobrevive ao worktree e ao `make clean`.
    public var appBundle: URL
    /// O Claude Desktop, se está no Mac.
    public var desktopApp: URL?
    /// Onde procurar o `claude`, na ordem.
    public var claudeCommands: [URL]

    public init(
      home: URL, bundledExecutable: URL, appBundle: URL, desktopApp: URL?, claudeCommands: [URL]
    ) {
      self.home = home
      self.bundledExecutable = bundledExecutable
      self.appBundle = appBundle
      self.desktopApp = desktopApp
      self.claudeCommands = claudeCommands
    }

    /// Os lugares em que o instalador do Claude Code costuma pôr o `claude`. Um app aberto pelo
    /// Finder não herda o `PATH` do Terminal.
    public static func claudeCommands(in home: URL) -> [URL] {
      [
        home.appending(path: ".local/bin/claude"),
        URL(filePath: "/opt/homebrew/bin/claude"),
        URL(filePath: "/usr/local/bin/claude"),
        home.appending(path: ".claude/local/claude"),
      ]
    }

    /// O Mac de verdade. Quem acha o Claude Desktop é o app, pelo identificador.
    public static func live(bundle: Bundle = .main, desktopApp: URL?) -> Locations {
      let home = FileManager.default.homeDirectoryForCurrentUser
      return Locations(
        home: home,
        bundledExecutable: bundle.bundleURL.appending(
          path: "Contents/Helpers/\(ClaudeConnector.executableName)"),
        appBundle: bundle.bundleURL, desktopApp: desktopApp,
        claudeCommands: claudeCommands(in: home))
    }
  }

  public let locations: Locations
  /// A versão do app, que vai no manifesto do pacote.
  let version: String

  public init(locations: Locations, version: String) {
    self.locations = locations
    self.version = version
  }

  // MARK: Caminhos

  private var timbroSupport: URL {
    locations.home.appending(path: "Library/Application Support/Timbro")
  }

  /// O pacote gerado para o Claude Desktop.
  public var packageURL: URL { timbroSupport.appending(path: "Conector/Timbro.mcpb") }

  private var copiedExecutable: URL { timbroSupport.appending(path: "bin/\(Self.executableName)") }

  private var runsFromApplications: Bool {
    locations.appBundle.standardizedFileURL.path.hasPrefix("/Applications/")
  }

  /// O executável que o Claude Code deve chamar.
  private var codeExecutable: URL {
    runsFromApplications ? locations.bundledExecutable : copiedExecutable
  }

  private var desktopSupport: URL {
    locations.home.appending(path: "Library/Application Support/Claude")
  }

  private var codeConfiguration: URL { locations.home.appending(path: ".claude.json") }

  private var claudeCommand: URL? {
    locations.claudeCommands.first { FileManager.default.isExecutableFile(atPath: $0.path) }
  }

  // MARK: Erros e resultados

  public enum ConnectorError: Error, Equatable, Sendable {
    /// O app não traz o `timbro-mcp`.
    case executableMissing
    /// O Claude Desktop não está no Mac.
    case desktopMissing
    /// O Claude Code já tem um servidor `timbro` que não é do Timbro.
    case foreignServer
    /// O `claude` não foi achado: a pessoa cola o comando no Terminal.
    case commandMissing(command: String)
    case commandFailed(output: String)

    public var message: String {
      switch self {
      case .executableMissing:
        "Este Timbro não traz o conector. Compile o app de novo."
      case .desktopMissing:
        "O Claude Desktop não está neste Mac."
      case .foreignServer:
        "O Claude Code já tem um servidor chamado timbro que não é do Timbro, e ele ficou como "
          + "estava. Remova-o antes de instalar."
      case .commandMissing:
        "O comando claude não foi encontrado. Copie o comando e cole no Terminal."
      case .commandFailed(let output):
        "O claude não concluiu: \(output)"
      }
    }
  }

  public enum RemoveResult: Equatable, Sendable {
    case removed
    case nothingToRemove
    /// O que há com o nosso nome é de outra origem, e ficou.
    case keptForeign
    /// Saiu, mas sobrou algo que a pessoa precisa saber.
    case partial(String)
    case failed(String)
  }

  // MARK: Remover

  /// O que **Remover** fez nos dois, e o que a janela diz.
  public struct Removal: Equatable, Sendable {
    public var desktop: RemoveResult
    public var code: RemoveResult
    public var message: String
    public var isError: Bool
  }

  /// Tira o conector do Claude Desktop e do Claude Code. Um que falha não impede o outro.
  public func remove() -> Removal {
    let desktop = removeFromDesktop()
    let code = removeFromClaudeCode()
    var removedFrom: [String] = []
    var notes: [String] = []
    switch desktop {
    case .removed, .partial: removedFrom.append("do Claude Desktop")
    case .nothingToRemove, .keptForeign, .failed: break
    }
    if case .removed = code { removedFrom.append("do Claude Code") }
    for result in [desktop, code] {
      switch result {
      case .partial(let note), .failed(let note): notes.append(note)
      case .keptForeign:
        notes.append("O servidor timbro do Claude Code é de outra origem e foi mantido.")
      case .removed, .nothingToRemove: break
      }
    }
    var sentences: [String] = []
    if !removedFrom.isEmpty {
      sentences.append("Conector removido \(removedFrom.joined(separator: " e ")).")
      if desktop == .removed {
        sentences.append("Se o Claude Desktop estiver aberto, feche e abra de novo.")
      }
    }
    sentences += notes
    if sentences.isEmpty { sentences = ["Não havia conector do Timbro para remover."] }
    return Removal(
      desktop: desktop, code: code, message: sentences.joined(separator: " "),
      isError: !notes.isEmpty)
  }

  // MARK: Claude Desktop

  public enum DesktopStatus: Equatable, Sendable {
    /// O Claude Desktop não está neste Mac.
    case appMissing
    case notInstalled
    case installed(version: String)
    /// Instalado com o executável de outra versão do Timbro.
    case outdated(version: String)
    /// A extensão está lá, sem o executável.
    case broken

    public var isPresent: Bool {
      switch self {
      case .installed, .outdated, .broken: true
      case .appMissing, .notInstalled: false
      }
    }

    public var summary: String {
      switch self {
      case .appMissing: "Claude Desktop não encontrado"
      case .notInstalled: "Não instalado"
      case .installed(let version): "Instalado (versão \(version))"
      case .outdated: "Instalado, de outra versão do Timbro"
      case .broken: "Instalação incompleta"
      }
    }
  }

  private struct Extension {
    var folder: URL
    var version: String
  }

  /// As extensões do Claude Desktop que são do Timbro: o Claude Desktop monta a lista lendo o
  /// `manifest.json` de cada pasta, e aqui se faz o mesmo.
  private var ourExtensions: [Extension] {
    let folders =
      (try? FileManager.default.contentsOfDirectory(
        at: desktopSupport.appending(path: "Claude Extensions"),
        includingPropertiesForKeys: nil)) ?? []
    return folders.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { folder in
      guard let data = try? Data(contentsOf: folder.appending(path: "manifest.json")),
        let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        manifest["name"] as? String == ConnectorBundle.name,
        (manifest["author"] as? [String: Any])?["name"] as? String == ConnectorBundle.author
      else { return nil }
      return Extension(folder: folder, version: manifest["version"] as? String ?? "?")
    }
  }

  public func desktopStatus() -> DesktopStatus {
    let found = ourExtensions
    guard !found.isEmpty else { return locations.desktopApp == nil ? .appMissing : .notInstalled }
    let states = found.map { ourExtension -> DesktopStatus in
      let executable = ourExtension.folder.appending(path: ConnectorBundle.executablePath)
      guard FileManager.default.fileExists(atPath: executable.path) else { return .broken }
      return isCurrent(executable)
        ? .installed(version: ourExtension.version) : .outdated(version: ourExtension.version)
    }
    return states.first { if case .installed = $0 { true } else { false } } ?? states[0]
  }

  /// Gera o pacote `.mcpb` com o executável deste app. Quem o instala é o Claude Desktop.
  public func prepareDesktopPackage() throws -> URL {
    guard locations.desktopApp != nil else { throw ConnectorError.desktopMissing }
    guard FileManager.default.fileExists(atPath: locations.bundledExecutable.path) else {
      throw ConnectorError.executableMissing
    }
    try ConnectorBundle.write(
      executable: locations.bundledExecutable, version: version, to: packageURL)
    return packageURL
  }

  public func removeFromDesktop() -> RemoveResult {
    let found = ourExtensions
    try? FileManager.default.removeItem(at: packageURL)
    guard !found.isEmpty else { return .nothingToRemove }
    let ids = found.map(\.folder.lastPathComponent)
    for ourExtension in found {
      do {
        try FileManager.default.removeItem(at: ourExtension.folder)
      } catch {
        Log.mcp.error("Remover extensão: \(error.localizedDescription, privacy: .private)")
        return .failed("Não consegui apagar a extensão do Claude Desktop.")
      }
    }
    for id in ids {
      try? FileManager.default.removeItem(
        at: desktopSupport.appending(path: "Claude Extensions Settings/\(id).json"))
    }
    return forget(extensions: ids)
      ? .removed
      : .partial(
        "A extensão saiu, mas a lista extensions-installations.json do Claude Desktop não pôde "
          + "ser atualizada e ficou como estava.")
  }

  /// Tira as nossas linhas da lista de extensões instaladas, sem tocar nas outras.
  private func forget(extensions ids: [String]) -> Bool {
    let file = desktopSupport.appending(path: "extensions-installations.json")
    guard FileManager.default.fileExists(atPath: file.path) else { return true }
    guard let data = try? Data(contentsOf: file),
      var list = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      var installed = list["extensions"] as? [String: Any]
    else { return false }
    guard ids.contains(where: { installed[$0] != nil }) else { return true }
    for id in ids { installed[id] = nil }
    list["extensions"] = installed
    do {
      try JSONSerialization.data(
        withJSONObject: list, options: [.prettyPrinted, .withoutEscapingSlashes]
      ).write(to: file, options: .atomic)
      return true
    } catch {
      Log.mcp.error("Lista de extensões: \(error.localizedDescription, privacy: .private)")
      return false
    }
  }

  private func isCurrent(_ executable: URL) -> Bool {
    FileManager.default.contentsEqual(
      atPath: executable.path, andPath: locations.bundledExecutable.path)
  }

  // MARK: Claude Code

  public enum CodeStatus: Equatable, Sendable {
    case notInstalled
    case installed(path: String)
    /// Aponta para a cópia feita por este instalador, de outra versão do Timbro.
    case outdated(path: String)
    /// Aponta para o `timbro-mcp` de outro lugar, que existe.
    case installedElsewhere(path: String)
    /// Aponta para um `timbro-mcp` que não existe mais.
    case broken(path: String)
    /// Há um servidor `timbro` que não é do Timbro.
    case foreign

    public var isPresent: Bool {
      switch self {
      case .installed, .outdated, .installedElsewhere, .broken: true
      case .notInstalled, .foreign: false
      }
    }

    public var summary: String {
      switch self {
      case .notInstalled: "Não instalado"
      case .installed: "Instalado"
      case .outdated: "Instalado, de outra versão do Timbro"
      case .installedElsewhere: "Aponta para outro Timbro"
      case .broken: "Aponta para um arquivo que não existe"
      case .foreign: "Há outro servidor chamado timbro"
      }
    }
  }

  public func codeStatus() -> CodeStatus {
    guard let data = try? Data(contentsOf: codeConfiguration),
      let configuration = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let servers = configuration["mcpServers"] as? [String: Any],
      let entry = servers[Self.serverName]
    else { return .notInstalled }
    guard let command = (entry as? [String: Any])?["command"] as? String,
      URL(filePath: command).lastPathComponent == Self.executableName
    else { return .foreign }
    guard FileManager.default.fileExists(atPath: command) else { return .broken(path: command) }
    guard command == codeExecutable.path else { return .installedElsewhere(path: command) }
    return isCurrent(codeExecutable) ? .installed(path: command) : .outdated(path: command)
  }

  /// O comando que faz à mão o que **Instalar no Claude Code** faz.
  public var manualInstallCommand: String {
    "claude mcp add --scope user \(Self.serverName) -- \(Self.quoted(codeExecutable.path))"
  }

  var manualRemoveCommand: String { "claude mcp remove --scope user \(Self.serverName)" }

  private static func quoted(_ path: String) -> String {
    "'" + path.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
  }

  public func installInClaudeCode() throws {
    let before = codeStatus()
    guard before != .foreign else { throw ConnectorError.foreignServer }
    try placeExecutable()
    guard let claude = claudeCommand else {
      throw ConnectorError.commandMissing(command: manualInstallCommand)
    }
    // O `claude mcp add` recusa um nome que já existe.
    if before != .notInstalled {
      try run(claude, ["mcp", "remove", "--scope", "user", Self.serverName])
    }
    try run(
      claude,
      ["mcp", "add", "--scope", "user", Self.serverName, "--", codeExecutable.path])
    guard case .installed = codeStatus() else {
      throw ConnectorError.commandFailed(output: "terminou sem registrar o conector.")
    }
  }

  public func removeFromClaudeCode() -> RemoveResult {
    switch codeStatus() {
    case .foreign:
      return .keptForeign
    case .notInstalled:
      try? FileManager.default.removeItem(at: copiedExecutable)
      return .nothingToRemove
    case .installed, .outdated, .installedElsewhere, .broken:
      guard let claude = claudeCommand else {
        return .failed(
          "O comando claude não foi encontrado. Cole no Terminal: \(manualRemoveCommand)")
      }
      do {
        try run(claude, ["mcp", "remove", "--scope", "user", Self.serverName])
      } catch let error as ConnectorError {
        return .failed(error.message)
      } catch {
        return .failed("O claude não concluiu.")
      }
      guard codeStatus() == .notInstalled else {
        return .failed("O claude terminou sem tirar o conector.")
      }
      try? FileManager.default.removeItem(at: copiedExecutable)
      return .removed
    }
  }

  /// Fora de `/Applications`, copia o executável para a pasta do Timbro, trocando a cópia de uma
  /// vez.
  private func placeExecutable() throws {
    let files = FileManager.default
    guard files.fileExists(atPath: locations.bundledExecutable.path) else {
      throw ConnectorError.executableMissing
    }
    guard !runsFromApplications else { return }
    let folder = copiedExecutable.deletingLastPathComponent()
    try files.createDirectory(at: folder, withIntermediateDirectories: true)
    let temporary = folder.appending(path: ".\(UUID().uuidString)")
    defer { try? files.removeItem(at: temporary) }
    try files.copyItem(at: locations.bundledExecutable, to: temporary)
    try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: temporary.path)
    guard rename(temporary.path, copiedExecutable.path) == 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
  }

  /// Roda o `claude` com a pasta pessoal do conector. A saída vai para um arquivo, que não enche
  /// como um cano.
  private func run(_ claude: URL, _ arguments: [String]) throws {
    let files = FileManager.default
    let log = files.temporaryDirectory.appending(path: "timbro-claude-\(UUID().uuidString)")
    guard files.createFile(atPath: log.path, contents: nil) else {
      throw ConnectorError.commandFailed(output: "sem onde guardar a saída.")
    }
    defer { try? files.removeItem(at: log) }
    let output = try FileHandle(forWritingTo: log)
    defer { try? output.close() }

    let process = Process()
    process.executableURL = claude
    process.arguments = arguments
    var environment = ProcessInfo.processInfo.environment
    environment["HOME"] = locations.home.path
    environment["PATH"] =
      "\(claude.deletingLastPathComponent().path):/usr/bin:/bin:/usr/sbin:/sbin"
    // A configuração que vale é a da pasta pessoal, a mesma que `codeStatus` lê.
    environment["CLAUDE_CONFIG_DIR"] = nil
    process.environment = environment
    process.currentDirectoryURL = locations.home
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = output
    process.standardError = output
    let finished = DispatchSemaphore(value: 0)
    process.terminationHandler = { _ in finished.signal() }
    do {
      try process.run()
    } catch {
      throw ConnectorError.commandFailed(output: "não foi possível abrir o comando.")
    }
    guard finished.wait(timeout: .now() + Self.commandTimeout) == .success else {
      process.terminate()
      throw ConnectorError.commandFailed(output: "demorou demais e foi interrompido.")
    }
    guard process.terminationStatus == 0 else {
      let said = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
      let tail = said.trimmingCharacters(in: .whitespacesAndNewlines).suffix(300)
      throw ConnectorError.commandFailed(
        output: tail.isEmpty ? "saiu com o código \(process.terminationStatus)." : String(tail))
    }
  }
}
