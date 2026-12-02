import Darwin
import Foundation

/// Registra o `timbro-bridge` no Firefox (especificação, 8.7): o que `make install-host` faz, mas
/// de dentro do app. Só mexe no que é do Timbro: nunca sobrescreve nem apaga o manifesto de outra
/// origem.
///
/// Onde o executável fica decide se ele abre. Na Prova B, com o binário em `~/Desktop`, o Firefox
/// abriu o processo e ele ficou parado ao carregar, pela proteção de pastas do macOS. Por isso, com
/// o app fora de `/Applications`, o instalador copia o executável para
/// `~/Library/Application Support/Timbro/bin/` e aponta o manifesto para lá.
public struct BridgeInstaller: Sendable {
  /// Onde o instalador pisa. Os testes trocam tudo por pastas temporárias.
  public struct Locations: Sendable {
    public var home: URL
    /// O `timbro-bridge` que vai dentro do app (`Contents/Helpers`), ou `nil` se o app não o traz.
    public var bundledBridge: URL?
    /// O app que está rodando. Dentro de `/Applications`, o manifesto aponta para o executável do
    /// próprio app; fora, para uma cópia.
    public var appBundle: URL?
    public var socket: URL

    public init(home: URL, bundledBridge: URL?, appBundle: URL?, socket: URL) {
      self.home = home
      self.bundledBridge = bundledBridge
      self.appBundle = appBundle
      self.socket = socket
    }

    /// O app de verdade: a pasta pessoal do usuário, o `Contents/Helpers` do próprio bundle e o
    /// socket de `BridgePaths`.
    public static func live(bundle: Bundle = .main) -> Locations {
      Locations(
        home: FileManager.default.homeDirectoryForCurrentUser,
        bundledBridge: bundle.bundleURL.appending(
          path: "Contents/Helpers/\(BridgeInstaller.executableName)", directoryHint: .notDirectory),
        appBundle: bundle.bundleURL, socket: BridgePaths.socketURL())
    }
  }

  public static let executableName = "timbro-bridge"
  /// O texto que identifica o manifesto como do Timbro. É o `description` do manifesto da 8.7.
  public static let manifestDescription = "Ponte do Timbro"

  public let locations: Locations

  public init(locations: Locations = .live()) {
    self.locations = locations
  }

  // MARK: Caminhos

  /// `~/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.json`.
  public var manifestURL: URL {
    locations.home.appending(
      path: "Library/Application Support/Mozilla/NativeMessagingHosts/\(BridgePaths.hostName).json",
      directoryHint: .notDirectory)
  }

  /// A cópia que o instalador faz fora do app: `~/Library/Application Support/Timbro/bin/timbro-bridge`.
  public var copiedExecutableURL: URL {
    locations.home.appending(
      path: "Library/Application Support/Timbro/bin/\(Self.executableName)",
      directoryHint: .notDirectory)
  }

  /// O app está em `/Applications`, onde o macOS não segura o processo que o Firefox abre.
  public var runsFromApplications: Bool {
    guard let path = locations.appBundle?.standardizedFileURL.path(percentEncoded: false) else {
      return false
    }
    return path.hasPrefix("/Applications/")
  }

  /// De onde o app foi aberto, para Integrações dizer o que fazer antes de instalar a ponte.
  public enum AppPlace: Equatable, Sendable {
    case applications
    /// Uma cópia isolada pelo macOS (App Translocation): um app baixado e aberto sem ter sido
    /// movido pelo Finder, direto de Downloads. A pasta é temporária e some quando o app fecha.
    case isolatedByMacOS
    case elsewhere
  }

  public var appPlace: AppPlace {
    if runsFromApplications { return .applications }
    let isolated = locations.appBundle?.pathComponents.contains("AppTranslocation") == true
    return isolated ? .isolatedByMacOS : .elsewhere
  }

  /// Para onde o manifesto deve apontar: o executável do próprio app em `/Applications`, e a cópia
  /// em qualquer outro lugar.
  public var targetExecutableURL: URL {
    if runsFromApplications, let bundled = locations.bundledBridge { return bundled }
    return copiedExecutableURL
  }

  // MARK: Estado

  public enum Status: Equatable, Sendable {
    /// Não há manifesto.
    case notInstalled
    /// O manifesto é do Timbro e aponta para o executável de agora, que existe.
    case installed(path: String)
    /// O manifesto é do Timbro e aponta para outro executável que existe: outra instalação (por
    /// exemplo, a de `/Applications` com este app rodando do `~/Desktop`).
    case installedElsewhere(path: String)
    /// O app roda de `/Applications`, mas o manifesto ainda aponta para a cópia de desenvolvimento
    /// (`make install-host`, em `Application Support/Timbro/bin`). Funciona, e **Instalar ponte**
    /// troca o manifesto pelo executável do app e apaga a cópia, que fica sem uso.
    case developmentCopy(path: String)
    /// O manifesto é do Timbro, mas não funciona: o executável sumiu, o manifesto não se lê ou não
    /// aceita a extensão. Instalar de novo conserta.
    case broken(problem: String)
    /// Há um manifesto no lugar do nosso que não é do Timbro. Nada é sobrescrito.
    case foreign(description: String)

    public var isInstalled: Bool {
      switch self {
      case .installed, .installedElsewhere, .developmentCopy: true
      default: false
      }
    }
  }

  public func status() -> Status {
    guard FileManager.default.fileExists(atPath: manifestURL.path(percentEncoded: false)) else {
      return .notInstalled
    }
    guard let manifest = readManifest() else {
      return .foreign(description: "um arquivo que não se lê como manifesto")
    }
    guard manifest.description == Self.manifestDescription else {
      return .foreign(description: manifest.description ?? "sem descrição")
    }
    if let problem = problem(in: manifest) { return .broken(problem: problem) }
    let path = manifest.path ?? ""
    if path == targetExecutableURL.path(percentEncoded: false) { return .installed(path: path) }
    if runsFromApplications, path == copiedExecutableURL.path(percentEncoded: false) {
      return .developmentCopy(path: path)
    }
    return .installedElsewhere(path: path)
  }

  // MARK: Instalar

  public enum InstallError: Error, Equatable, Sendable {
    /// O app está numa cópia isolada pelo macOS: instalar daqui registraria um lugar que some.
    case appIsolated
    /// O app não traz o `timbro-bridge` em `Contents/Helpers`.
    case bridgeMissing
    /// O manifesto que já existe não é do Timbro: nada é sobrescrito.
    case foreignManifest(description: String)
    /// Já há uma ponte do Timbro funcionando em outro lugar (a de `/Applications`). Remova-a antes.
    case installedElsewhere(path: String)
    case io(String)
  }

  /// Copia o executável (fora de `/Applications`) e grava o manifesto. Pode ser repetido: reinstalar
  /// por cima de uma ponte do Timbro quebrada ou desatualizada a conserta.
  @discardableResult
  public func install() throws -> Status {
    guard appPlace != .isolatedByMacOS else { throw InstallError.appIsolated }
    switch status() {
    case .foreign(let description): throw InstallError.foreignManifest(description: description)
    case .installedElsewhere(let path): throw InstallError.installedElsewhere(path: path)
    case .notInstalled, .installed, .developmentCopy, .broken: break
    }
    guard let bundled = locations.bundledBridge,
      FileManager.default.isExecutableFile(atPath: bundled.path(percentEncoded: false))
    else { throw InstallError.bridgeMissing }

    do {
      if !(runsFromApplications) { try copyExecutable(from: bundled) }
      try writeManifest(pointingTo: targetExecutableURL)
      // O manifesto já aponta para o executável do app: a cópia de desenvolvimento, se existe,
      // ficou sem uso.
      if runsFromApplications { removeCopiedExecutable() }
    } catch let error as InstallError {
      throw error
    } catch {
      throw InstallError.io(error.localizedDescription)
    }
    return status()
  }

  /// Copia por um arquivo temporário e renomeia: um `timbro-bridge` em uso pelo Firefox não fica
  /// pela metade.
  private func copyExecutable(from source: URL) throws {
    let destination = copiedExecutableURL
    let folder = destination.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let temporary = folder.appending(
      path: "\(Self.executableName).novo", directoryHint: .notDirectory)
    try? FileManager.default.removeItem(at: temporary)
    try FileManager.default.copyItem(at: source, to: temporary)
    guard chmod(temporary.path(percentEncoded: false), 0o755) == 0 else {
      try? FileManager.default.removeItem(at: temporary)
      throw InstallError.io(String(cString: strerror(errno)))
    }
    try replace(destination, with: temporary)
  }

  private func writeManifest(pointingTo executable: URL) throws {
    let folder = manifestURL.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let manifest: [String: Any] = [
      "name": BridgePaths.hostName,
      "description": Self.manifestDescription,
      "path": executable.path(percentEncoded: false),
      "type": "stdio",
      "allowed_extensions": [BridgePaths.extensionID],
    ]
    let data = try JSONSerialization.data(
      withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    let temporary = folder.appending(
      path: "\(BridgePaths.hostName).json.novo", directoryHint: .notDirectory)
    try data.write(to: temporary, options: .atomic)
    try replace(manifestURL, with: temporary)
  }

  private func replace(_ destination: URL, with temporary: URL) throws {
    guard
      rename(temporary.path(percentEncoded: false), destination.path(percentEncoded: false)) == 0
    else {
      let reason = String(cString: strerror(errno))
      try? FileManager.default.removeItem(at: temporary)
      throw InstallError.io(reason)
    }
  }

  // MARK: Remover

  public enum RemoveResult: Equatable, Sendable {
    /// Apagou o manifesto e/ou a cópia do executável.
    case removed
    /// Não havia nada do Timbro para apagar.
    case nothingToRemove
    /// O manifesto é de outra origem e foi mantido.
    case keptForeign(description: String)
  }

  /// Apaga o manifesto do Timbro e a cópia do executável que o instalador fez. Não toca em
  /// manifesto de outra origem, nem no executável de `/Applications`, nem nas sessões do app.
  @discardableResult
  public func remove() throws -> RemoveResult {
    if case .foreign(let description) = status() { return .keptForeign(description: description) }
    var removedSomething = false
    do {
      if FileManager.default.fileExists(atPath: manifestURL.path(percentEncoded: false)) {
        try FileManager.default.removeItem(at: manifestURL)
        removedSomething = true
      }
      if FileManager.default.fileExists(atPath: copiedExecutableURL.path(percentEncoded: false)) {
        try FileManager.default.removeItem(at: copiedExecutableURL)
        removeEmptyFolders()
        removedSomething = true
      }
    } catch {
      throw InstallError.io(error.localizedDescription)
    }
    return removedSomething ? .removed : .nothingToRemove
  }

  /// Apaga a cópia do executável em `Application Support/Timbro/bin`, se existe. Um erro aqui não
  /// derruba a instalação: a cópia que sobra não atrapalha nada.
  private func removeCopiedExecutable() {
    guard FileManager.default.fileExists(atPath: copiedExecutableURL.path(percentEncoded: false))
    else { return }
    try? FileManager.default.removeItem(at: copiedExecutableURL)
    removeEmptyFolders()
  }

  /// A pasta `bin` e a do app só somem se ficaram vazias: nada de apagar sessões.
  private func removeEmptyFolders() {
    let bin = copiedExecutableURL.deletingLastPathComponent()
    removeIfEmpty(bin)
    removeIfEmpty(bin.deletingLastPathComponent())
  }

  private func removeIfEmpty(_ folder: URL) {
    let contents = try? FileManager.default.contentsOfDirectory(
      atPath: folder.path(percentEncoded: false))
    if contents?.isEmpty == true { try? FileManager.default.removeItem(at: folder) }
  }

  // MARK: Testar

  /// Uma verificação do **Testar**.
  public struct Check: Equatable, Sendable, Identifiable {
    public var name: String
    public var passed: Bool
    /// O que foi achado, em uma linha. Quando falha, diz o que fazer.
    public var detail: String

    public var id: String { name }

    public init(name: String, passed: Bool, detail: String) {
      self.name = name
      self.passed = passed
      self.detail = detail
    }
  }

  /// Confere o manifesto, o executável e o socket do app. Não abre o Firefox nem fala com a
  /// extensão: só olha o que o Firefox precisaria encontrar.
  public func test() -> [Check] {
    var checks: [Check] = []

    let manifest = readManifest()
    let manifestProblem: String?
    if !FileManager.default.fileExists(atPath: manifestURL.path(percentEncoded: false)) {
      manifestProblem = "não existe. Clique em Instalar ponte."
    } else if let manifest {
      manifestProblem =
        manifest.description == Self.manifestDescription
        ? problem(in: manifest) : "não é do Timbro (\(manifest.description ?? "sem descrição"))"
    } else {
      manifestProblem = "não se lê como manifesto"
    }
    checks.append(
      Check(
        name: "Manifesto", passed: manifestProblem == nil,
        detail: manifestProblem ?? "\(BridgePaths.hostName).json aceita \(BridgePaths.extensionID)")
    )

    let path = manifest?.path ?? ""
    var executableProblem: String?
    if path.isEmpty {
      executableProblem = "o manifesto não diz onde está"
    } else if !FileManager.default.isExecutableFile(atPath: path) {
      executableProblem = "\(path) não existe ou não é executável. Clique em Instalar ponte."
    } else if Self.isInProtectedFolder(path, home: locations.home) {
      executableProblem =
        "está em Mesa, Documentos ou Downloads, onde o macOS segura o processo. Clique em Instalar ponte."
    }
    checks.append(
      Check(name: "Executável", passed: executableProblem == nil, detail: executableProblem ?? path)
    )

    let socketPath = locations.socket.path(percentEncoded: false)
    let reachable = UnixSocket.connect(path: socketPath).map { descriptor in
      close(descriptor)
      return true
    }
    checks.append(
      Check(
        name: "Socket", passed: reachable == true,
        detail: reachable == true
          ? "o app atende em \(socketPath)"
          : "ninguém atende em \(socketPath). O app precisa estar aberto e servindo a ponte."))
    return checks
  }

  /// Desktop, Documentos e Downloads: a proteção de pastas do macOS segura o processo.
  static func isInProtectedFolder(_ path: String, home: URL) -> Bool {
    // Pelos dois lados na mesma forma: `/var` e `/private/var` são a mesma pasta no macOS, e
    // `path(percentEncoded:)` de uma URL de pasta devolve a barra final.
    func plain(_ url: URL) -> String {
      var text = url.resolvingSymlinksInPath().path(percentEncoded: false)
      while text.count > 1, text.hasSuffix("/") { text.removeLast() }
      return text
    }
    let root = plain(home)
    let normalized = plain(URL(filePath: path))
    return ["Desktop", "Documents", "Downloads"].contains { normalized.hasPrefix("\(root)/\($0)/") }
  }

  // MARK: Manifesto

  private struct Manifest: Decodable {
    var name: String?
    var description: String?
    var path: String?
    var type: String?
    var allowedExtensions: [String]?

    enum CodingKeys: String, CodingKey {
      case name, description, path, type
      case allowedExtensions = "allowed_extensions"
    }
  }

  private func readManifest() -> Manifest? {
    guard let data = try? Data(contentsOf: manifestURL) else { return nil }
    return try? JSONDecoder().decode(Manifest.self, from: data)
  }

  /// O que impede um manifesto do Timbro de funcionar, ou `nil`.
  private func problem(in manifest: Manifest) -> String? {
    if manifest.name != BridgePaths.hostName {
      return "o nome do host não é \(BridgePaths.hostName)"
    }
    if manifest.type != "stdio" { return "o tipo não é stdio" }
    if manifest.allowedExtensions?.contains(BridgePaths.extensionID) != true {
      return "não aceita a extensão \(BridgePaths.extensionID)"
    }
    guard let path = manifest.path, !path.isEmpty else { return "não diz onde está o executável" }
    if !FileManager.default.isExecutableFile(atPath: path) {
      return "o executável \(path) não existe"
    }
    return nil
  }
}

// MARK: Textos da interface

extension BridgeInstaller.Status {
  /// A linha do bloco **Extensão do navegador** de Integrações.
  public var summary: String {
    switch self {
    case .notInstalled: "Não instalada"
    case .installed: "Instalada"
    case .installedElsewhere(let path):
      path.hasPrefix("/Applications/") ? "Instalada em /Applications" : "Instalada em outro lugar"
    case .developmentCopy: "Instalada (cópia de desenvolvimento)"
    case .broken(let problem): "Com problema: \(problem)"
    case .foreign: "Há um manifesto de outra origem"
    }
  }
}

extension BridgeInstaller.AppPlace {
  /// O que o bloco **Extensão do navegador** diz com o app fora de Aplicativos, ou `nil`.
  public var advice: String? {
    let move =
      "Antes de instalar a ponte, mova o Timbro para Aplicativos: feche o Timbro, arraste o "
      + "Timbro.app para a pasta Aplicativos e abra por lá."
    return switch self {
    case .applications: nil
    case .isolatedByMacOS:
      "O macOS abriu o Timbro numa cópia isolada, direto de onde ele foi baixado. " + move
    case .elsewhere: move
    }
  }
}

extension BridgeInstaller.InstallError {
  /// O que a pessoa lê quando **Instalar ponte** não consegue.
  public var message: String {
    switch self {
    case .appIsolated:
      BridgeInstaller.AppPlace.isolatedByMacOS.advice ?? ""
    case .bridgeMissing:
      "Este app não traz o executável da ponte. Compile o app de novo."
    case .foreignManifest(let description):
      "Já existe um manifesto de outra origem (\(description)). Por segurança, o Timbro não o sobrescreve."
    case .installedElsewhere(let path):
      "Já há uma ponte do Timbro funcionando em \(path). Remova-a antes de instalar esta."
    case .io(let reason):
      "Não foi possível instalar a ponte: \(reason)"
    }
  }
}
