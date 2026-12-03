import Darwin
import Foundation
import Testing

@testable import TimbroKit

/// Uma pasta pessoal de mentira, com um `timbro-bridge` falso dentro de um app falso.
private final class InstallBench: Sendable {
  let root: URL
  let home: URL
  let bundledBridge: URL
  let socket: URL

  init(appFolder: String = "Desktop/Builds") throws {
    root = FileManager.default.temporaryDirectory.appending(
      path: "ti-\(UUID().uuidString.prefix(8).lowercased())", directoryHint: .isDirectory)
    home = root.appending(path: "home", directoryHint: .isDirectory)
    let helpers = home.appending(path: "\(appFolder)/Timbro.app/Contents/Helpers")
    try FileManager.default.createDirectory(at: helpers, withIntermediateDirectories: true)
    bundledBridge = helpers.appending(path: "timbro-bridge")
    try Data("#!/bin/sh\nexit 0\n".utf8).write(to: bundledBridge)
    chmod(bundledBridge.path(percentEncoded: false), 0o755)
    socket = root.appending(path: "p.sock")
  }

  func installer(appBundle: URL? = nil, bundled: Bool = true) -> BridgeInstaller {
    BridgeInstaller(
      locations: .init(
        home: home, bundledBridge: bundled ? bundledBridge : nil,
        appBundle: appBundle
          ?? bundledBridge.deletingLastPathComponent().deletingLastPathComponent()
          .deletingLastPathComponent(), socket: socket))
  }

  func cleanUp() { try? FileManager.default.removeItem(at: root) }

  var supportBin: URL { home.appending(path: "Library/Application Support/Timbro/bin") }

  /// Um app de navegador de mentira na pasta `Applications` da pasta pessoal.
  func addBrowserApp(_ name: String) throws {
    try FileManager.default.createDirectory(
      at: home.appending(path: "Applications/\(name)"), withIntermediateDirectories: true)
  }

  func addChromeAndChromium() throws {
    try addBrowserApp("Google Chrome.app")
    try addBrowserApp("Chromium.app")
  }

  func writeForeignManifest(
    description: String = "Outra ponte", path: String = "/usr/bin/true",
    browser: BrowserKind = .firefox
  ) throws {
    let url = installer().manifestURL(for: browser)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let allowed =
      browser == .firefox
      ? #""allowed_extensions":["timbro@kauanbarateli"]"#
      : #""allowed_origins":["chrome-extension://iheikmjgdpnljaikoanlfnlngmmhdglk/"]"#
    let json = """
      {"name":"com.kauanbarateli.timbro","description":"\(description)","path":"\(path)",\
      "type":"stdio",\(allowed)}
      """
    try Data(json.utf8).write(to: url)
  }

  func manifestJSON(_ browser: BrowserKind = .firefox) throws -> [String: Any] {
    let data = try Data(contentsOf: installer().manifestURL(for: browser))
    return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
  }
}

extension [BridgeInstaller.BrowserBridge] {
  fileprivate func status(_ browser: BrowserKind = .firefox) -> BridgeInstaller.Status? {
    first { $0.browser == browser }?.status
  }
}

@Suite("Instalar a ponte pelo app")
struct BridgeInstallerTests {
  @Test("sem manifesto, a ponte não está instalada")
  func startsNotInstalled() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    #expect(bench.installer().status() == .notInstalled)
  }

  @Test(
    "com o app fora de /Applications, copia o executável para Application Support e aponta o manifesto para lá"
  )
  func installCopiesOutOfTheDesktop() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer()
    let copy = bench.supportBin.appending(path: "timbro-bridge")

    let status = try installer.install().status()

    #expect(status == .installed(path: copy.path(percentEncoded: false)))
    #expect(FileManager.default.isExecutableFile(atPath: copy.path(percentEncoded: false)))
    let manifest = try bench.manifestJSON()
    #expect(manifest["name"] as? String == "com.kauanbarateli.timbro")
    #expect(manifest["description"] as? String == "Ponte do Timbro")
    #expect(manifest["path"] as? String == copy.path(percentEncoded: false))
    #expect(manifest["type"] as? String == "stdio")
    #expect(manifest["allowed_extensions"] as? [String] == ["timbro@kauanbarateli"])
    // O executável nunca fica em Mesa, Documentos ou Downloads.
    #expect(
      !BridgeInstaller.isInProtectedFolder(copy.path(percentEncoded: false), home: bench.home))
    #expect(
      BridgeInstaller.isInProtectedFolder(
        bench.bundledBridge.path(percentEncoded: false), home: bench.home))
  }

  @Test(
    "o executável copiado é o mesmo do app, com permissão de execução e sem arquivo temporário sobrando"
  )
  func copyIsIdenticalAndExecutable() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.installer().install()

    let copy = bench.supportBin.appending(path: "timbro-bridge")
    #expect(try Data(contentsOf: copy) == Data(contentsOf: bench.bundledBridge))
    #expect(
      try FileManager.default.contentsOfDirectory(atPath: bench.supportBin.path) == [
        "timbro-bridge"
      ])
    let manifestFolder = bench.installer().manifestURL.deletingLastPathComponent()
    #expect(
      try FileManager.default.contentsOfDirectory(atPath: manifestFolder.path) == [
        "com.kauanbarateli.timbro.json"
      ])
  }

  @Test(
    "com o app em /Applications, o manifesto aponta para o executável do próprio app e nada é copiado"
  )
  func installInApplicationsPointsInsideTheApp() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer(appBundle: URL(filePath: "/Applications/Timbro.app"))

    #expect(installer.runsFromApplications)
    // O executável do bundle é o do teste; o que importa é para onde o manifesto aponta.
    let target = installer.targetExecutableURL
    #expect(target == bench.bundledBridge)
    try installer.install()

    #expect(
      try bench.manifestJSON()["path"] as? String == bench.bundledBridge.path(percentEncoded: false)
    )
    #expect(!FileManager.default.fileExists(atPath: bench.supportBin.path))
  }

  @Test("instalar de novo é seguro e repara o executável que sumiu")
  func reinstallRepairs() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer()
    try installer.install()
    let copy = bench.supportBin.appending(path: "timbro-bridge")

    try FileManager.default.removeItem(at: copy)
    guard case .broken(let problem) = installer.status() else {
      Issue.record("esperava um manifesto quebrado")
      return
    }
    #expect(problem.contains("não existe"))

    #expect(try installer.install().status() == .installed(path: copy.path(percentEncoded: false)))
    #expect(FileManager.default.isExecutableFile(atPath: copy.path(percentEncoded: false)))
    #expect(try installer.install().status()?.isInstalled == true)
  }

  @Test("recusa sobrescrever um manifesto que não é do Timbro, e o deixa como está")
  func refusesAForeignManifest() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.writeForeignManifest(description: "Timbro: host de TESTE do ticket 12")
    let before = try Data(contentsOf: bench.installer().manifestURL)

    #expect(
      throws: BridgeInstaller.InstallError.foreignManifest(
        description: "Timbro: host de TESTE do ticket 12")
    ) {
      try bench.installer().install()
    }
    #expect(try Data(contentsOf: bench.installer().manifestURL) == before)
    #expect(!FileManager.default.fileExists(atPath: bench.supportBin.path))
    #expect(
      bench.installer().status() == .foreign(description: "Timbro: host de TESTE do ticket 12"))
  }

  @Test("um arquivo no lugar do manifesto que não é JSON também não é sobrescrito")
  func refusesUnreadableFile() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer()
    try FileManager.default.createDirectory(
      at: installer.manifestURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("lixo".utf8).write(to: installer.manifestURL)

    #expect(throws: BridgeInstaller.InstallError.self) { try installer.install() }
    #expect(try String(contentsOf: installer.manifestURL, encoding: .utf8) == "lixo")
  }

  @Test("uma ponte do Timbro que funciona em outro lugar (a de /Applications) não é trocada")
  func refusesToReplaceAWorkingInstallElsewhere() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.writeForeignManifest(description: "Ponte do Timbro", path: "/usr/bin/true")

    #expect(bench.installer().status() == .installedElsewhere(path: "/usr/bin/true"))
    #expect(throws: BridgeInstaller.InstallError.installedElsewhere(path: "/usr/bin/true")) {
      try bench.installer().install()
    }
    // Remover também a respeita: o manifesto é do Timbro, e o instalador o apaga, mas só a cópia dele.
    #expect(try bench.installer().remove() == .removed)
    #expect(!FileManager.default.fileExists(atPath: bench.installer().manifestURL.path))
  }

  @Test(
    "com o app em /Applications e a cópia de desenvolvimento registrada, Instalar ponte troca o manifesto e apaga a cópia"
  )
  func installInApplicationsReplacesTheDevelopmentCopy() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    // O make install-host de antes: executável copiado e manifesto apontando para ele.
    let development = bench.installer()
    try development.install()
    let copy = bench.supportBin.appending(path: "timbro-bridge").path(percentEncoded: false)
    // Um arquivo de sessão ao lado: nada disto pode ser apagado.
    let sessions = bench.supportBin.deletingLastPathComponent().appending(path: "Sessoes")
    try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)

    let installer = bench.installer(appBundle: URL(filePath: "/Applications/Timbro.app"))
    #expect(installer.status() == .developmentCopy(path: copy))
    #expect(installer.status().isInstalled)

    let status = try installer.install().status()

    let bundled = bench.bundledBridge.path(percentEncoded: false)
    #expect(status == .installed(path: bundled))
    #expect(try bench.manifestJSON()["path"] as? String == bundled)
    #expect(!FileManager.default.fileExists(atPath: copy))
    #expect(!FileManager.default.fileExists(atPath: bench.supportBin.path))
    #expect(FileManager.default.fileExists(atPath: sessions.path))
  }

  @Test(
    "com a cópia de desenvolvimento como única coisa em Application Support/Timbro, a pasta some junto"
  )
  func installInApplicationsRemovesEmptyFolders() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.installer().install()

    try bench.installer(appBundle: URL(filePath: "/Applications/Timbro.app")).install()

    #expect(
      !FileManager.default.fileExists(
        atPath: bench.supportBin.deletingLastPathComponent().path(percentEncoded: false)))
  }

  @Test(
    "fora de /Applications, a cópia de desenvolvimento é a instalação de agora, e não outro lugar")
  func developmentCopyIsInstalledOutsideApplications() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer()
    try installer.install()
    let copy = bench.supportBin.appending(path: "timbro-bridge").path(percentEncoded: false)

    #expect(installer.status() == .installed(path: copy))
  }

  @Test("Remover, com o app em /Applications, apaga o manifesto e não toca no executável do app")
  func removeInApplications() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer(appBundle: URL(filePath: "/Applications/Timbro.app"))
    try installer.install()

    #expect(try installer.remove() == .removed)

    #expect(!FileManager.default.fileExists(atPath: installer.manifestURL.path))
    #expect(FileManager.default.isExecutableFile(atPath: bench.bundledBridge.path))
  }

  @Test("Testar reconhece a instalação em /Applications: manifesto e executável passam")
  func testRecognizesTheApplicationsInstall() throws {
    let bench = try InstallBench(appFolder: "Applications-falso")
    defer { bench.cleanUp() }
    let installer = bench.installer(appBundle: URL(filePath: "/Applications/Timbro.app"))
    try installer.install()

    let checks = installer.test()
    #expect(checks[0].passed)
    #expect(checks[1].passed)
    #expect(checks[1].detail == bench.bundledBridge.path(percentEncoded: false))
  }

  @Test("sem o timbro-bridge dentro do app, instalar falha sem escrever nada")
  func bridgeMissing() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer(bundled: false)
    #expect(throws: BridgeInstaller.InstallError.bridgeMissing) { try installer.install() }
    #expect(installer.status() == .notInstalled)
  }

  @Test(
    "remover apaga o manifesto e a cópia, e deixa as pastas vazias para trás só se estiverem vazias"
  )
  func removeUndoesTheInstall() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer()
    try installer.install()
    // Uma sessão do app na mesma pasta de suporte não pode ser tocada.
    let sessions = bench.home.appending(path: "Library/Application Support/Timbro/Sessoes/abc")
    try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)

    #expect(try installer.remove() == .removed)

    #expect(installer.status() == .notInstalled)
    #expect(!FileManager.default.fileExists(atPath: bench.supportBin.path))
    #expect(FileManager.default.fileExists(atPath: sessions.path))
    #expect(try installer.remove() == .nothingToRemove)
  }

  @Test("remover não apaga um manifesto de outra origem")
  func removeKeepsForeign() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.writeForeignManifest()
    let installer = bench.installer()

    #expect(try installer.remove() == .keptForeign(description: "Outra ponte"))
    #expect(FileManager.default.fileExists(atPath: installer.manifestURL.path))
  }

  @Test("remover e instalar de novo volta ao mesmo estado")
  func removeThenInstall() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer()
    let first = try installer.install()
    try installer.remove()
    #expect(try installer.install() == first)
  }

  // MARK: Testar

  @Test("Testar confere o manifesto, o executável e o socket, e nomeia o que falta")
  func testReportsEachCheck() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer()

    let before = installer.test()
    #expect(before.map(\.name) == ["Manifesto", "Executável", "Socket"])
    #expect(before.allSatisfy { !$0.passed })
    #expect(before[0].detail.contains("Instalar ponte"))

    try installer.install()
    let installed = installer.test()
    #expect(installed[0].passed)
    #expect(installed[1].passed)
    // O app não está servindo o socket neste teste.
    #expect(!installed[2].passed)
    #expect(installed[2].detail.contains("O app precisa estar aberto"))
  }

  @Test("Testar vê o socket quando o app o serve")
  func testSeesTheSocket() throws {
    let sandbox = try SocketSandbox()
    defer { sandbox.cleanUp() }
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let listener = try UnixSocket.listen(path: sandbox.socketPath)
    defer { close(listener) }
    let installer = BridgeInstaller(
      locations: .init(
        home: bench.home, bundledBridge: bench.bundledBridge,
        appBundle: bench.bundledBridge, socket: sandbox.socketURL))
    try installer.install()

    #expect(installer.test().allSatisfy { $0.passed })
  }

  @Test("Testar acusa o executável em Mesa, Documentos ou Downloads")
  func testFlagsAProtectedFolder() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    // Um manifesto do Timbro que aponta para o executável que está na Mesa.
    try bench.writeForeignManifest(
      description: "Ponte do Timbro", path: bench.bundledBridge.path(percentEncoded: false))

    let checks = bench.installer().test()
    #expect(checks[0].passed)
    #expect(!checks[1].passed)
    #expect(checks[1].detail.contains("Mesa, Documentos ou Downloads"))
  }

  @Test("Testar acusa um manifesto que não aceita a extensão")
  func testFlagsAWrongExtension() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer()
    try FileManager.default.createDirectory(
      at: installer.manifestURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    let json = """
      {"name":"com.kauanbarateli.timbro","description":"Ponte do Timbro","path":"/usr/bin/true",\
      "type":"stdio","allowed_extensions":["outra@extensao"]}
      """
    try Data(json.utf8).write(to: installer.manifestURL)

    let manifest = installer.test()[0]
    #expect(!manifest.passed)
    #expect(manifest.detail.contains("timbro@kauanbarateli"))
  }
}

@Suite("A ponte no Chrome e no Chromium")
struct BridgeInstallerBrowserTests {
  private static let origin = "chrome-extension://iheikmjgdpnljaikoanlfnlngmmhdglk/"

  @Test("os caminhos são os que cada navegador lê")
  func manifestPaths() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer()
    let support = bench.home.appending(path: "Library/Application Support")
    let name = "NativeMessagingHosts/com.kauanbarateli.timbro.json"
    #expect(
      installer.manifestURL(for: .firefox).path == support.appending(path: "Mozilla/\(name)").path)
    #expect(
      installer.manifestURL(for: .chrome).path
        == support.appending(path: "Google/Chrome/\(name)").path)
    #expect(
      installer.manifestURL(for: .chromium).path == support.appending(path: "Chromium/\(name)").path
    )
  }

  @Test("com os três neste Mac, instalar registra cada um do seu jeito, para o mesmo executável")
  func installsAllThree() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.addChromeAndChromium()
    let copy = bench.supportBin.appending(path: "timbro-bridge").path(percentEncoded: false)

    let bridges = try bench.installer().install()

    #expect(bridges.map(\.browser) == [.firefox, .chrome, .chromium])
    #expect(bridges.allSatisfy { $0.status == .installed(path: copy) })
    for browser in [BrowserKind.chrome, .chromium] {
      let manifest = try bench.manifestJSON(browser)
      #expect(manifest["name"] as? String == "com.kauanbarateli.timbro")
      #expect(manifest["description"] as? String == "Ponte do Timbro")
      #expect(manifest["path"] as? String == copy)
      #expect(manifest["type"] as? String == "stdio")
      #expect(manifest["allowed_origins"] as? [String] == [Self.origin])
      #expect(manifest["allowed_extensions"] == nil)
    }
    #expect(try bench.manifestJSON(.firefox)["allowed_origins"] == nil)
  }

  @Test("um navegador que não está no Mac não ganha pasta nem manifesto")
  func skipsAbsentBrowsers() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }

    let bridges = try bench.installer().install()

    #expect(bridges.status(.chrome) == .notInstalled)
    #expect(bridges.status(.chromium) == .notInstalled)
    let support = bench.home.appending(path: "Library/Application Support")
    #expect(!FileManager.default.fileExists(atPath: support.appending(path: "Google").path))
    #expect(!FileManager.default.fileExists(atPath: support.appending(path: "Chromium").path))
    #expect(bridges.first { $0.browser == .chrome }?.summary == "Não encontrado neste Mac")
    #expect(bridges.first { $0.browser == .firefox }?.summary == "Instalada")
  }

  @Test("os dados de um Chrome já aberto bastam, mesmo com o app fora das pastas de Aplicativos")
  func profileDataCountsAsPresent() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let data = bench.home.appending(path: "Library/Application Support/Google/Chrome")
    try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
    try Data("{}".utf8).write(to: data.appending(path: "Local State"))
    let installer = bench.installer()

    #expect(installer.isPresent(.chrome))
    #expect(!installer.isPresent(.chromium))
    #expect(try installer.install().status(.chrome)?.isInstalled == true)
  }

  @Test("um manifesto de outra origem no Chrome é mantido, e os outros são registrados")
  func foreignInOneBrowser() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.addChromeAndChromium()
    try bench.writeForeignManifest(browser: .chrome)
    let installer = bench.installer()
    let before = try Data(contentsOf: installer.manifestURL(for: .chrome))

    let bridges = try installer.install()

    #expect(bridges.status(.chrome) == .foreign(description: "Outra ponte"))
    #expect(bridges.status(.firefox)?.isInstalled == true)
    #expect(bridges.status(.chromium)?.isInstalled == true)
    #expect(try Data(contentsOf: installer.manifestURL(for: .chrome)) == before)
  }

  @Test("com o manifesto do Firefox alheio e o Chrome no Mac, instala só no Chrome")
  func foreignFirefoxStillInstallsChrome() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.addBrowserApp("Google Chrome.app")
    try bench.writeForeignManifest()

    let bridges = try bench.installer().install()

    #expect(bridges.status(.firefox) == .foreign(description: "Outra ponte"))
    #expect(bridges.status(.chrome)?.isInstalled == true)
  }

  @Test("só com manifestos alheios, instalar é um erro e nada é copiado")
  func onlyForeign() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.addBrowserApp("Google Chrome.app")
    try bench.writeForeignManifest()
    try bench.writeForeignManifest(description: "Outra do Chrome", browser: .chrome)

    #expect(throws: BridgeInstaller.InstallError.foreignManifest(description: "Outra ponte")) {
      try bench.installer().install()
    }
    #expect(!FileManager.default.fileExists(atPath: bench.supportBin.path))
  }

  @Test("uma ponte do Timbro que funciona em outro lugar, em qualquer navegador, não é trocada")
  func installedElsewhereBlocksEverything() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.writeForeignManifest(description: "Ponte do Timbro", browser: .chrome)

    #expect(throws: BridgeInstaller.InstallError.installedElsewhere(path: "/usr/bin/true")) {
      try bench.installer().install()
    }
    #expect(!FileManager.default.fileExists(atPath: bench.installer().manifestURL.path))
  }

  @Test("em /Applications, instalar troca a cópia de desenvolvimento em todos e só então a apaga")
  func replacesTheDevelopmentCopyEverywhere() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.addChromeAndChromium()
    try bench.installer().install()
    let installer = bench.installer(appBundle: URL(filePath: "/Applications/Timbro.app"))
    let bundled = bench.bundledBridge.path(percentEncoded: false)

    let bridges = try installer.install()

    #expect(bridges.allSatisfy { $0.status == .installed(path: bundled) })
    #expect(!FileManager.default.fileExists(atPath: bench.supportBin.path))
  }

  @Test("Remover apaga os manifestos do Timbro de todos e a cópia, e mantém o alheio")
  func removesOursOnly() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.addChromeAndChromium()
    try bench.writeForeignManifest(browser: .chromium)
    let installer = bench.installer()
    try installer.install()

    #expect(try installer.remove() == .removed)

    #expect(installer.status(for: .firefox) == .notInstalled)
    #expect(installer.status(for: .chrome) == .notInstalled)
    #expect(installer.status(for: .chromium) == .foreign(description: "Outra ponte"))
    #expect(!FileManager.default.fileExists(atPath: bench.supportBin.path))
    #expect(try installer.remove() == .keptForeign(description: "Outra ponte"))
  }

  @Test("Remover apaga a ponte de um navegador que já saiu do Mac")
  func removesFromAnUninstalledBrowser() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.addBrowserApp("Chromium.app")
    let installer = bench.installer()
    try installer.install()
    try FileManager.default.removeItem(at: bench.home.appending(path: "Applications/Chromium.app"))
    #expect(installer.browsers().first { $0.browser == .chromium }?.isTarget == true)

    try installer.remove()

    #expect(installer.status(for: .chromium) == .notInstalled)
  }

  @Test("Testar diz de qual navegador é cada manifesto quando há mais de um")
  func testNamesTheBrowser() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.addBrowserApp("Google Chrome.app")
    let installer = bench.installer()

    let before = installer.test()
    #expect(
      before.map(\.name) == ["Manifesto (Firefox)", "Manifesto (Chrome)", "Executável", "Socket"])
    #expect(before.allSatisfy { !$0.passed })

    try installer.install()
    let after = installer.test()
    #expect(after.prefix(3).allSatisfy { $0.passed })
    #expect(after[1].detail.contains(Self.origin))
  }

  @Test("Testar acusa um manifesto do Chrome que não autoriza a extensão")
  func testFlagsAWrongOrigin() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    try bench.addBrowserApp("Google Chrome.app")
    let installer = bench.installer()
    try installer.install()
    let url = installer.manifestURL(for: .chrome)
    let json = """
      {"name":"com.kauanbarateli.timbro","description":"Ponte do Timbro","path":"/usr/bin/true",\
      "type":"stdio","allowed_origins":["chrome-extension://outra/"]}
      """
    try Data(json.utf8).write(to: url)

    let check = installer.test()[1]
    #expect(!check.passed)
    #expect(check.detail.contains(Self.origin))
    #expect(
      installer.status(for: .chrome) == .broken(problem: "não aceita a extensão \(Self.origin)"))
  }

  @Test("a lista de navegadores sai por extenso")
  func spokenBrowsers() {
    #expect([BrowserKind.firefox].spoken == "o Firefox")
    #expect([BrowserKind.firefox, .chrome].spoken == "o Firefox e o Chrome")
    #expect([BrowserKind.firefox, .chrome, .chromium].spoken == "o Firefox, o Chrome e o Chromium")
  }
}

@Suite("De onde o app foi aberto")
struct BridgeInstallerPlaceTests {
  /// Onde o macOS põe o app baixado que alguém abre sem mover pelo Finder (App Translocation).
  private static let isolated = URL(
    filePath:
      "/private/var/folders/ab/cdefgh/T/AppTranslocation/1B2C3D4E-0000-4000-8000-000000000000/d/Timbro.app"
  )

  @Test("em /Applications não há o que dizer")
  func applications() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer(appBundle: URL(filePath: "/Applications/Timbro.app"))
    #expect(installer.appPlace == .applications)
    #expect(installer.appPlace.advice == nil)
  }

  @Test("fora de /Applications, como em Downloads, pede para mover o Timbro para Aplicativos")
  func elsewhere() throws {
    let bench = try InstallBench(appFolder: "Downloads")
    defer { bench.cleanUp() }
    let installer = bench.installer()
    #expect(installer.appPlace == .elsewhere)
    let advice = try #require(installer.appPlace.advice)
    #expect(advice.contains("mova o Timbro para Aplicativos"))
    #expect(advice.contains("Antes de instalar a ponte"))
    #expect(!advice.contains("cópia isolada"))
  }

  @Test("aberto numa cópia isolada pelo macOS, diz isso e pede para mover antes de instalar")
  func isolatedByMacOS() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer(appBundle: Self.isolated)
    #expect(installer.appPlace == .isolatedByMacOS)
    let advice = try #require(installer.appPlace.advice)
    #expect(advice.contains("cópia isolada"))
    #expect(advice.contains("mova o Timbro para Aplicativos"))
  }

  @Test("numa cópia isolada, Instalar ponte é recusado e nada é gravado")
  func refusesToInstallFromTheIsolatedCopy() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = bench.installer(appBundle: Self.isolated)

    #expect(throws: BridgeInstaller.InstallError.appIsolated) { try installer.install() }

    #expect(!FileManager.default.fileExists(atPath: installer.manifestURL.path))
    #expect(!FileManager.default.fileExists(atPath: bench.supportBin.path))
    #expect(
      BridgeInstaller.InstallError.appIsolated.message.contains("mova o Timbro para Aplicativos"))
  }

  @Test("sem saber onde o app está, vale como fora de Aplicativos")
  func unknownBundle() throws {
    let bench = try InstallBench()
    defer { bench.cleanUp() }
    let installer = BridgeInstaller(
      locations: .init(
        home: bench.home, bundledBridge: bench.bundledBridge, appBundle: nil, socket: bench.socket))
    #expect(installer.appPlace == .elsewhere)
  }
}

@Suite("Textos da ponte")
struct BridgeInstallerTextTests {
  @Test("cada estado tem uma linha que a pessoa entende")
  func statusSummaries() {
    #expect(BridgeInstaller.Status.notInstalled.summary == "Não instalada")
    #expect(BridgeInstaller.Status.installed(path: "/x").summary == "Instalada")
    #expect(
      BridgeInstaller.Status.installedElsewhere(path: "/x").summary == "Instalada em outro lugar")
    #expect(
      BridgeInstaller.Status.installedElsewhere(path: "/Applications/Timbro.app/x").summary
        == "Instalada em /Applications")
    #expect(
      BridgeInstaller.Status.developmentCopy(path: "/x").summary
        == "Instalada (cópia de desenvolvimento)")
    #expect(
      BridgeInstaller.Status.broken(problem: "o executável /x não existe").summary
        == "Com problema: o executável /x não existe")
    #expect(
      BridgeInstaller.Status.foreign(description: "Outra ponte").summary
        == "Há um manifesto de outra origem")
  }

  @Test("cada erro de instalação diz o que fazer, sem expor o código do erro")
  func installErrorMessages() {
    #expect(BridgeInstaller.InstallError.bridgeMissing.message.contains("Compile o app"))
    #expect(
      BridgeInstaller.InstallError.foreignManifest(description: "Outra ponte").message
        .contains("não o sobrescreve"))
    #expect(
      BridgeInstaller.InstallError.installedElsewhere(path: "/Applications/x").message
        .contains("Remova-a antes"))
    #expect(BridgeInstaller.InstallError.io("disco cheio").message.contains("disco cheio"))
  }
}
