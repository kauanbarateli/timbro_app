import Foundation
import Testing

@testable import TimbroKit

/// Uma pasta pessoal descartável, com um `timbro-mcp` e um `claude` de mentira. O `claude` falso
/// anota como foi chamado e faz no `.claude.json` o que o CLI de verdade faz: o formato foi
/// conferido com o CLI real numa pasta pessoal descartável (veja `docs/evidencias/22/`). Nenhum
/// teste olha para a configuração de verdade.
final class ConnectorBench {
  let root: URL
  let home: URL
  let bundledExecutable: URL
  let installedExecutable: URL

  init(claudeCommand: Bool = true, desktopApp: Bool = true) throws {
    root = FileManager.default.temporaryDirectory
      .appending(path: "timbro conector \(UUID().uuidString)", directoryHint: .isDirectory)
      .resolvingSymlinksInPath()
    home = root.appending(path: "home", directoryHint: .isDirectory)
    let helpers = root.appending(path: "Timbro.app/Contents/Helpers", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: helpers, withIntermediateDirectories: true)
    bundledExecutable = helpers.appending(path: "timbro-mcp")
    try Self.script("#!/bin/sh\nexit 0\n", at: bundledExecutable)
    installedExecutable = home.appending(path: "Library/Application Support/Timbro/bin/timbro-mcp")
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    if desktopApp {
      try FileManager.default.createDirectory(
        at: root.appending(path: "Claude.app"), withIntermediateDirectories: true)
    }
    if claudeCommand { try installFakeClaude() }
  }

  deinit {
    try? FileManager.default.removeItem(at: root)
  }

  private static func script(_ text: String, at url: URL) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(text.utf8).write(to: url)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
  }

  var claudeCommand: URL { home.appending(path: ".local/bin/claude") }
  var claudeLog: URL { home.appending(path: "claude.log") }

  func installFakeClaude(failing: Bool = false) throws {
    let body =
      failing
      ? "echo 'config travada' >&2\nexit 1\n"
      : """
      case "$2" in
        add)
          [ -f "$HOME/.claude.json" ] && grep -q '"timbro"' "$HOME/.claude.json" && {
            echo 'MCP server timbro already exists in user config' >&2; exit 1; }
          printf '{"mcpServers":{"timbro":{"type":"stdio","command":"%s","args":[],"env":{}}}}' \\
            "$7" > "$HOME/.claude.json" ;;
        remove) printf '{"mcpServers":{}}' > "$HOME/.claude.json" ;;
      esac

      """
    try Self.script("#!/bin/sh\necho \"$*\" >> \"$HOME/claude.log\"\n" + body, at: claudeCommand)
  }

  var calls: [String] {
    ((try? String(contentsOf: claudeLog, encoding: .utf8)) ?? "")
      .split(separator: "\n").map(String.init)
  }

  func connector(fromApplications: Bool = false) -> ClaudeConnector {
    ClaudeConnector(
      locations: ClaudeConnector.Locations(
        home: home, bundledExecutable: bundledExecutable,
        appBundle: fromApplications
          ? URL(filePath: "/Applications/Timbro.app") : root.appending(path: "Timbro.app"),
        desktopApp: FileManager.default.fileExists(atPath: root.appending(path: "Claude.app").path)
          ? root.appending(path: "Claude.app") : nil,
        claudeCommands: [claudeCommand]),
      version: "0.1.0")
  }

  func writeClaudeJSON(_ text: String) throws {
    try Data(text.utf8).write(to: home.appending(path: ".claude.json"))
  }

  var claudeJSON: [String: Any] {
    get throws {
      try #require(
        try JSONSerialization.jsonObject(
          with: Data(contentsOf: home.appending(path: ".claude.json"))) as? [String: Any])
    }
  }

  // MARK: Claude Desktop

  var desktopSupport: URL { home.appending(path: "Library/Application Support/Claude") }

  /// O que o Claude Desktop faz ao instalar um `.mcpb`: extrai em `Claude Extensions/<id>`,
  /// guarda as configurações ao lado e anota na lista (lido no pacote do Claude Desktop
  /// 18.19841.1, veja `docs/evidencias/22/`).
  @discardableResult
  func installInFakeDesktop(_ package: URL, id: String = "local.mcpb.timbro.timbro") throws -> URL {
    let folder = desktopSupport.appending(path: "Claude Extensions/\(id)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try run("/usr/bin/ditto", ["-x", "-k", package.path, folder.path])
    let settings = desktopSupport.appending(path: "Claude Extensions Settings")
    try FileManager.default.createDirectory(at: settings, withIntermediateDirectories: true)
    try Data(#"{"isEnabled":true}"#.utf8).write(to: settings.appending(path: "\(id).json"))
    return folder
  }

  func writeInstallations(_ text: String) throws {
    try FileManager.default.createDirectory(at: desktopSupport, withIntermediateDirectories: true)
    try Data(text.utf8).write(to: desktopSupport.appending(path: "extensions-installations.json"))
  }

  var installations: [String: Any] {
    get throws {
      let object = try #require(
        try JSONSerialization.jsonObject(
          with: Data(
            contentsOf: desktopSupport.appending(path: "extensions-installations.json")))
          as? [String: Any])
      return try #require(object["extensions"] as? [String: Any])
    }
  }

  func exists(_ path: String) -> Bool {
    FileManager.default.fileExists(atPath: desktopSupport.appending(path: path).path)
  }
}

@Suite("Conector no Claude Desktop")
struct ClaudeDesktopConnectorTests {
  @Test("o pacote é gerado numa pasta do Timbro, com o executável deste app")
  func preparesThePackage() throws {
    let bench = try ConnectorBench()
    let connector = bench.connector()
    #expect(connector.desktopStatus() == .notInstalled)

    let package = try connector.prepareDesktopPackage()
    #expect(
      package.path
        == bench.home.appending(path: "Library/Application Support/Timbro/Conector/Timbro.mcpb")
        .path
    )
    #expect(FileManager.default.fileExists(atPath: package.path))
    // Gerar o pacote não instala nada: quem instala é o Claude Desktop, com a pessoa.
    #expect(connector.desktopStatus() == .notInstalled)
  }

  @Test("sem o Claude Desktop, não há o que instalar, e o estado diz isso")
  func withoutTheApp() throws {
    let bench = try ConnectorBench(desktopApp: false)
    let connector = bench.connector()
    #expect(connector.desktopStatus() == .appMissing)
    #expect(throws: ClaudeConnector.ConnectorError.desktopMissing) {
      try connector.prepareDesktopPackage()
    }
  }

  @Test("instalado pelo Claude Desktop, aparece como instalado; um executável antigo, como antigo")
  func seesTheInstalledExtension() throws {
    let bench = try ConnectorBench()
    let connector = bench.connector()
    let folder = try bench.installInFakeDesktop(try connector.prepareDesktopPackage())
    #expect(connector.desktopStatus() == .installed(version: "0.1.0"))

    try Data("versão nova".utf8).write(to: bench.bundledExecutable)
    #expect(connector.desktopStatus() == .outdated(version: "0.1.0"))

    try FileManager.default.removeItem(at: folder.appending(path: "server/timbro-mcp"))
    #expect(connector.desktopStatus() == .broken)
  }

  @Test("remover tira só a extensão do Timbro: pasta, configurações e a linha na lista")
  func removesOnlyOurs() throws {
    let bench = try ConnectorBench()
    let connector = bench.connector()
    try bench.installInFakeDesktop(try connector.prepareDesktopPackage())
    let other = bench.desktopSupport.appending(path: "Claude Extensions/ant.dir.outra")
    try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
    try Data(#"{"name":"outra","author":{"name":"Alguém"}}"#.utf8)
      .write(to: other.appending(path: "manifest.json"))
    try bench.writeInstallations(
      #"{"extensions":{"local.mcpb.timbro.timbro":{"version":"0.1.0"},"ant.dir.outra":{"version":"2"}},"outro":1}"#
    )

    #expect(connector.removeFromDesktop() == .removed)

    #expect(!bench.exists("Claude Extensions/local.mcpb.timbro.timbro"))
    #expect(!bench.exists("Claude Extensions Settings/local.mcpb.timbro.timbro.json"))
    #expect(bench.exists("Claude Extensions/ant.dir.outra/manifest.json"))
    #expect(Array(try bench.installations.keys) == ["ant.dir.outra"])
    #expect(connector.desktopStatus() == .notInstalled)
    #expect(connector.removeFromDesktop() == .nothingToRemove)
  }

  @Test("uma extensão chamada timbro de outra pessoa não é nossa")
  func leavesSomeoneElses() throws {
    let bench = try ConnectorBench()
    let folder = bench.desktopSupport.appending(path: "Claude Extensions/local.mcpb.fulano.timbro")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(#"{"name":"timbro","author":{"name":"Fulano"}}"#.utf8)
      .write(to: folder.appending(path: "manifest.json"))

    let connector = bench.connector()
    #expect(connector.desktopStatus() == .notInstalled)
    #expect(connector.removeFromDesktop() == .nothingToRemove)
    #expect(FileManager.default.fileExists(atPath: folder.path))
  }

  @Test("com a lista ilegível, a pasta sai e a lista fica como estava, com o aviso")
  func keepsAnUnreadableList() throws {
    let bench = try ConnectorBench()
    let connector = bench.connector()
    try bench.installInFakeDesktop(try connector.prepareDesktopPackage())
    try bench.writeInstallations("isto não é JSON")

    guard case .partial(let message) = connector.removeFromDesktop() else {
      Issue.record("esperava remoção parcial")
      return
    }
    #expect(message.contains("extensions-installations.json"))
    #expect(!bench.exists("Claude Extensions/local.mcpb.timbro.timbro"))
    #expect(
      try String(
        contentsOf: bench.desktopSupport.appending(path: "extensions-installations.json"),
        encoding: .utf8) == "isto não é JSON")
  }
}

@Suite("Conector no Claude Code")
struct ClaudeCodeConnectorTests {
  @Test("fora de /Applications, copia o executável e registra a cópia com o claude")
  func installsACopyFromADevelopmentBuild() throws {
    let bench = try ConnectorBench()
    let connector = bench.connector()
    #expect(connector.codeStatus() == .notInstalled)

    try connector.installInClaudeCode()

    #expect(
      bench.calls == ["mcp add --scope user timbro -- \(bench.installedExecutable.path)"])
    #expect(
      try Data(contentsOf: bench.installedExecutable)
        == Data(contentsOf: bench.bundledExecutable))
    #expect(FileManager.default.isExecutableFile(atPath: bench.installedExecutable.path))
    #expect(connector.codeStatus() == .installed(path: bench.installedExecutable.path))
  }

  @Test("de /Applications, registra o executável de dentro do app, sem copiar")
  func installsTheBundledOne() throws {
    let bench = try ConnectorBench()
    let connector = bench.connector(fromApplications: true)
    // O caminho do app em /Applications não existe aqui; o que se registra é o `bundledExecutable`.
    try connector.installInClaudeCode()
    #expect(bench.calls == ["mcp add --scope user timbro -- \(bench.bundledExecutable.path)"])
    #expect(!FileManager.default.fileExists(atPath: bench.installedExecutable.path))
  }

  @Test("cópia antiga: instalar de novo remove a entrada, atualiza a cópia e registra")
  func reinstalls() throws {
    let bench = try ConnectorBench()
    let connector = bench.connector()
    try connector.installInClaudeCode()
    try Data("#!/bin/sh\nexit 2\n".utf8).write(to: bench.bundledExecutable)
    #expect(connector.codeStatus() == .outdated(path: bench.installedExecutable.path))

    try connector.installInClaudeCode()

    #expect(bench.calls.count == 3)
    #expect(bench.calls[1] == "mcp remove --scope user timbro")
    #expect(connector.codeStatus() == .installed(path: bench.installedExecutable.path))
  }

  @Test("registrado em outro lugar ou sem o arquivo, o estado diz, e instalar corrige")
  func elsewhereAndBroken() throws {
    let bench = try ConnectorBench()
    let connector = bench.connector()
    let elsewhere = bench.root.appending(path: "outro/timbro-mcp")
    try bench.writeClaudeJSON(
      #"{"mcpServers":{"timbro":{"type":"stdio","command":"\#(elsewhere.path)","args":[]}}}"#)
    #expect(connector.codeStatus() == .broken(path: elsewhere.path))
    try FileManager.default.createDirectory(
      at: elsewhere.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("x".utf8).write(to: elsewhere)
    #expect(connector.codeStatus() == .installedElsewhere(path: elsewhere.path))

    try connector.installInClaudeCode()
    #expect(connector.codeStatus() == .installed(path: bench.installedExecutable.path))
  }

  @Test("um servidor timbro que não é do Timbro não é trocado nem removido")
  func leavesAForeignServer() throws {
    let bench = try ConnectorBench()
    let connector = bench.connector()
    try bench.writeClaudeJSON(#"{"mcpServers":{"timbro":{"command":"npx","args":["x"]}}}"#)
    #expect(connector.codeStatus() == .foreign)
    #expect(throws: ClaudeConnector.ConnectorError.foreignServer) {
      try connector.installInClaudeCode()
    }
    #expect(connector.removeFromClaudeCode() == .keptForeign)
    #expect(bench.calls.isEmpty)
  }

  @Test("remover tira a entrada com o claude e apaga a cópia")
  func removes() throws {
    let bench = try ConnectorBench()
    let connector = bench.connector()
    try connector.installInClaudeCode()

    #expect(connector.removeFromClaudeCode() == .removed)

    #expect(bench.calls.last == "mcp remove --scope user timbro")
    #expect(connector.codeStatus() == .notInstalled)
    #expect(!FileManager.default.fileExists(atPath: bench.installedExecutable.path))
    #expect(connector.removeFromClaudeCode() == .nothingToRemove)
    #expect(bench.calls.count == 2)
  }

  @Test("sem o claude no Mac, instalar devolve o comando para colar no Terminal")
  func withoutTheCommand() throws {
    let bench = try ConnectorBench(claudeCommand: false)
    let connector = bench.connector()
    let command =
      "claude mcp add --scope user timbro -- '\(bench.installedExecutable.path)'"
    #expect(throws: ClaudeConnector.ConnectorError.commandMissing(command: command)) {
      try connector.installInClaudeCode()
    }
    // A cópia fica pronta, para o comando colado funcionar.
    #expect(FileManager.default.isExecutableFile(atPath: bench.installedExecutable.path))
    #expect(connector.manualInstallCommand == command)
  }

  @Test("sem o claude, remover não mexe no .claude.json e diz o comando")
  func removeWithoutTheCommand() throws {
    let bench = try ConnectorBench(claudeCommand: false)
    let connector = bench.connector()
    try bench.writeClaudeJSON(
      #"{"mcpServers":{"timbro":{"command":"\#(bench.installedExecutable.path)"}}}"#)
    guard case .failed(let message) = connector.removeFromClaudeCode() else {
      Issue.record("esperava falha")
      return
    }
    #expect(message.contains("claude mcp remove --scope user timbro"))
    #expect(try (bench.claudeJSON["mcpServers"] as? [String: Any])?["timbro"] != nil)
  }

  @Test("quando o claude falha, o erro leva o que ele disse")
  func reportsAFailingCommand() throws {
    let bench = try ConnectorBench()
    try bench.installFakeClaude(failing: true)
    do {
      try bench.connector().installInClaudeCode()
      Issue.record("esperava erro")
    } catch let error as ClaudeConnector.ConnectorError {
      #expect(error.message.contains("config travada"))
    }
  }

  @Test("o claude recebe a pasta pessoal do conector, não a de quem roda o teste")
  func runsInTheGivenHome() throws {
    let bench = try ConnectorBench()
    try bench.connector().installInClaudeCode()
    // O `claude.log` só existe se o `HOME` do processo era o descartável.
    #expect(FileManager.default.fileExists(atPath: bench.claudeLog.path))
  }
}

@Suite("Remover o conector")
struct ClaudeConnectorRemovalTests {
  @Test("Remover tira a entrada do Claude Desktop e a do Claude Code de uma vez")
  func removesBoth() throws {
    let bench = try ConnectorBench()
    let connector = bench.connector()
    try bench.installInFakeDesktop(try connector.prepareDesktopPackage())
    try bench.writeInstallations(#"{"extensions":{"local.mcpb.timbro.timbro":{}}}"#)
    try connector.installInClaudeCode()

    let removal = connector.remove()

    #expect(removal.desktop == .removed)
    #expect(removal.code == .removed)
    #expect(!removal.isError)
    #expect(removal.message.contains("Claude Desktop e do Claude Code"))
    #expect(removal.message.contains("feche e abra"))
    #expect(connector.desktopStatus() == .notInstalled)
    #expect(connector.codeStatus() == .notInstalled)
    #expect(try bench.installations.isEmpty)
    #expect(!bench.exists("Claude Extensions/local.mcpb.timbro.timbro"))
    #expect((try bench.claudeJSON["mcpServers"] as? [String: Any])?.isEmpty == true)
  }

  @Test("sem nada instalado, diz que não havia o que remover")
  func nothingToRemove() throws {
    let removal = try ConnectorBench().connector().remove()
    #expect(removal.desktop == .nothingToRemove)
    #expect(removal.code == .nothingToRemove)
    #expect(!removal.isError)
    #expect(removal.message == "Não havia conector do Timbro para remover.")
  }

  @Test("o que falha num não impede o outro, e a mensagem conta os dois")
  func reportsWhatFailed() throws {
    let bench = try ConnectorBench(claudeCommand: false)
    let connector = bench.connector()
    try bench.installInFakeDesktop(try connector.prepareDesktopPackage())
    try bench.writeClaudeJSON(
      #"{"mcpServers":{"timbro":{"command":"\#(bench.installedExecutable.path)"}}}"#)

    let removal = connector.remove()

    #expect(removal.desktop == .removed)
    #expect(removal.isError)
    #expect(removal.message.contains("Conector removido do Claude Desktop."))
    #expect(removal.message.contains("claude mcp remove"))
  }

  @Test("o servidor de outra origem fica, e a mensagem diz")
  func keepsForeign() throws {
    let bench = try ConnectorBench()
    try bench.writeClaudeJSON(#"{"mcpServers":{"timbro":{"command":"npx"}}}"#)
    let removal = bench.connector().remove()
    #expect(removal.code == .keptForeign)
    #expect(removal.isError)
    #expect(removal.message.contains("outra origem"))
  }
}
