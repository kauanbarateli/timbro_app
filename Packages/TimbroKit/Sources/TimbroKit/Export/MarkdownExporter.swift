import Darwin
import Foundation

/// O que a exportação fez com o arquivo.
public enum ExportOutcome: Equatable, Sendable {
  /// Um arquivo novo.
  case created
  /// O arquivo da própria sessão foi substituído.
  case replaced
  /// O arquivo da sessão tinha sido editado por fora e ficou como estava: a versão nova saiu num
  /// arquivo ao lado, "<Título> (revisado).md" ou "<Título> (organizado).md".
  case revisedCopy
}

public struct ExportResult: Equatable, Sendable {
  public let url: URL
  /// A versão do documento que foi gravada.
  public let version: Int
  public let outcome: ExportOutcome

  init(url: URL, version: Int = 1, outcome: ExportOutcome = .created) {
    self.url = url
    self.version = version
    self.outcome = outcome
  }
}

public enum ExportError: Error, Equatable, Sendable {
  /// A pasta não existe e não dá para criá-la (volume removido, sem permissão) ou não é uma pasta.
  case folderUnavailable(path: String)
  case writeFailed(path: String, reason: String)
}

/// Grava o Markdown da sessão na pasta de destino, sem nunca sobrescrever arquivo de outra sessão
/// (especificação, seção 11).
///
/// Quatro maneiras de gravar:
/// - `export(_:to:timeZone:)`: grava, ou substitui o arquivo da própria sessão. Sem memória.
/// - `export(_:to:sessionFolder:timeZone:)`: o mesmo, mas lembra o hash do que escreveu em
///   `exportacoes.json`, na pasta da sessão, e não substitui um arquivo que a pessoa editou.
/// - `exportNextVersion(of:sessionFolder:fallbackFolder:timeZone:)`: grava a **próxima versão** do
///   documento (a revisão). Usa o registro para decidir entre substituir o arquivo e salvar ao
///   lado.
/// - `exportOrganized(_:of:sessionFolder:timeZone:)`: a próxima versão escrita a partir da
///   organização pelo Claude, com as mesmas regras.
public struct MarkdownExporter: Sendable {
  /// Quantos arquivos com o mesmo nome o exportador tenta antes de desistir.
  private static let maximumAttempts = 1000
  /// Quantos bytes do começo de um arquivo o exportador lê para saber de que sessão ele é.
  private static let headSize = 4096

  public init() {}

  /// Grava `document` em `folder`. O arquivo da própria sessão é substituído, mesmo editado. Para a
  /// exportação que respeita edições, passe a pasta da sessão.
  public func export(
    _ document: SessionDocument, to folder: URL, timeZone: TimeZone = .current,
    format: MarkdownFormat = MarkdownFormat()
  ) throws -> ExportResult {
    try prepare(folder, mayCreate: true)
    let data = Data(MarkdownRenderer.render(document, timeZone: timeZone, format: format).utf8)
    return try place(
      data, of: document, in: folder, named: document.title, replacing: .ifUntouched(nil)
    ).result
  }

  /// Grava `document` em `folder` e lembra o hash em `exportacoes.json`, em `sessionFolder`. Um
  /// arquivo da própria sessão só é substituído se ainda tem o hash da última exportação: se a
  /// pessoa o editou, ele fica, e o documento vai para o próximo nome livre ("(2)").
  public func export(
    _ document: SessionDocument, to folder: URL, sessionFolder: URL,
    timeZone: TimeZone = .current, format: MarkdownFormat = MarkdownFormat()
  ) throws -> ExportResult {
    var ledger = ExportLedger.read(in: sessionFolder)
    try prepare(folder, mayCreate: true)
    let data = Data(MarkdownRenderer.render(document, timeZone: timeZone, format: format).utf8)
    let placed = try place(
      data, of: document, in: folder, named: document.title, replacing: .ifUntouched(ledger))
    remember(placed, in: &ledger, folder: folder, sessionFolder: sessionFolder)
    return placed.result
  }

  /// **Gravar a próxima versão deste documento.** É o que a revisão usa para salvar.
  ///
  /// - O arquivo da última exportação ainda tem o hash que o exportador gravou: é substituído.
  /// - A pessoa o editou por fora: ele fica intacto, e a revisão sai em "<Título> (revisado).md",
  ///   ou "(revisado) (2)" se esse nome já existe. As próximas versões seguem a cópia.
  /// - O arquivo sumiu: a revisão volta com o nome original.
  /// - A pasta sumiu (apagada, volume removido): `ExportError.folderUnavailable`, e a pasta não é
  ///   recriada. A sessão vai a `exportPending`.
  /// - A sessão nunca exportou: é a primeira exportação, em `fallbackFolder`.
  ///
  /// A versão gravada nunca anda para trás: é a maior entre `document.version` e a da última
  /// exportação mais um.
  public func exportNextVersion(
    of document: SessionDocument, sessionFolder: URL, fallbackFolder: URL,
    timeZone: TimeZone = .current, format: MarkdownFormat = MarkdownFormat()
  ) throws -> ExportResult {
    guard ExportLedger.read(in: sessionFolder).last != nil else {
      return try export(
        document, to: fallbackFolder, sessionFolder: sessionFolder, timeZone: timeZone,
        format: format)
    }
    return try nextVersion(of: document, sessionFolder: sessionFolder, copySuffix: "revisado") {
      MarkdownRenderer.render($0, timeZone: timeZone, format: format)
    }
  }

  /// A versão limpa no Mac (ticket 42) toma o lugar do `.md` da transcrição, pelas regras de
  /// `exportNextVersion`: um arquivo editado por fora fica, e ela sai em "<Título> (limpo).md".
  /// A sessão precisa já ter exportado a transcrição.
  public func exportCleaned(
    _ document: SessionDocument, sessionFolder: URL, timeZone: TimeZone = .current,
    format: MarkdownFormat = MarkdownFormat()
  ) throws -> ExportResult {
    try nextVersion(of: document, sessionFolder: sessionFolder, copySuffix: "limpo") {
      MarkdownRenderer.render($0, timeZone: timeZone, format: format)
    }
  }

  /// A versão organizada pelo Claude toma o lugar do `.md` da transcrição, pelas mesmas regras de
  /// `exportNextVersion`: um arquivo editado por fora fica, e ela sai em "<Título> (organizado).md".
  /// A sessão precisa já ter exportado a transcrição.
  public func exportOrganized(
    _ organized: OrganizedMeeting, of document: SessionDocument, sessionFolder: URL,
    timeZone: TimeZone = .current, format: MarkdownFormat = MarkdownFormat()
  ) throws -> ExportResult {
    try nextVersion(of: document, sessionFolder: sessionFolder, copySuffix: "organizado") {
      OrganizedMarkdown.render(organized, of: $0, timeZone: timeZone, format: format)
    }
  }

  /// Desfaz uma escrita que não chegou a valer (a queda no meio de uma **Transcrever de novo**,
  /// ticket 43). Se `file` ainda é o que o Timbro escreveu (`sha256`), volta a ter `previous`; sem
  /// `previous`, era um arquivo novo, e sai. Um arquivo editado depois, ou sumido, fica como está.
  func undoWriting(of file: URL, sha256: String, putting previous: Data?) throws {
    guard let current = try? Data(contentsOf: file), ExportLedger.hash(of: current) == sha256
    else { return }
    if let previous {
      try write(previous, replacing: file)
    } else {
      try FileManager.default.removeItem(at: file)
    }
  }

  private func nextVersion(
    of document: SessionDocument, sessionFolder: URL, copySuffix: String,
    render: (SessionDocument) -> String
  ) throws -> ExportResult {
    var ledger = ExportLedger.read(in: sessionFolder)
    guard let last = ledger.last else {
      throw ExportError.writeFailed(path: sessionFolder.path, reason: "sessão sem exportação")
    }
    var next = document
    next.version = max(document.version, last.version + 1)

    let folder = URL(fileURLWithPath: last.folder, isDirectory: true)
    try prepare(folder, mayCreate: false)

    let data = Data(render(next).utf8)
    let placed: Placed
    if let current = try? Data(contentsOf: last.url) {
      if ExportLedger.hash(of: current) == last.sha256 {
        // Intocado: a versão nova ocupa o lugar da anterior.
        placed = try place(
          data, of: next, in: folder, named: Self.baseName(of: last.file),
          replacing: .onlyFile(last.file))
      } else {
        // Editado por fora: o que a pessoa escreveu fica, e a versão nova vai ao lado.
        placed = try place(
          data, of: next, in: folder, named: "\(document.title) (\(copySuffix))",
          replacing: .never, outcome: .revisedCopy)
      }
    } else {
      // Sumiu: volta com o nome original.
      placed = try place(
        data, of: next, in: folder, named: document.title, replacing: .ifUntouched(ledger))
    }
    remember(placed, in: &ledger, folder: folder, sessionFolder: sessionFolder)
    return placed.result
  }

  // MARK: Colocar o arquivo

  /// Quando um arquivo que já existe, da própria sessão, pode ser substituído.
  private enum Replacement {
    /// Se o registro conhece o arquivo e o hash mudou, a pessoa o editou, e ele fica.
    case ifUntouched(ExportLedger?)
    /// Só o arquivo com este nome, que o chamador já conferiu.
    case onlyFile(String)
    /// Nunca: usado na cópia (revisado), que não pode pisar em nada.
    case never
  }

  private struct Placed {
    var result: ExportResult
    var sha256: String
  }

  /// Grava `data`, o Markdown de `document`, com o primeiro nome que puder usar a partir de `base`.
  private func place(
    _ data: Data, of document: SessionDocument, in folder: URL, named base: String,
    replacing: Replacement, outcome createdAs: ExportOutcome = .created
  ) throws -> Placed {
    let hash = ExportLedger.hash(of: data)

    for number in 1...Self.maximumAttempts {
      let name = number == 1 ? "\(base).md" : "\(base) (\(number)).md"
      let destination = folder.appending(path: name, directoryHint: .notDirectory)

      if FileManager.default.fileExists(atPath: destination.path) {
        // O arquivo da própria sessão é atualizado. Qualquer outro, mesmo sem front matter, fica.
        guard Self.sessionID(inFileAt: destination) == document.sessionID,
          mayReplace(destination, under: replacing, in: folder)
        else { continue }
        try write(data, replacing: destination)
        return Placed(
          result: ExportResult(url: destination, version: document.version, outcome: .replaced),
          sha256: hash)
      }
      if try writeExclusively(data, to: destination) {
        return Placed(
          result: ExportResult(url: destination, version: document.version, outcome: createdAs),
          sha256: hash)
      }
      // Outro processo criou o arquivo entre a checagem e a gravação: tenta o próximo número.
    }
    throw ExportError.writeFailed(path: folder.path, reason: "nomes de arquivo esgotados")
  }

  private func mayReplace(_ file: URL, under replacement: Replacement, in folder: URL) -> Bool {
    switch replacement {
    case .never:
      return false
    case .onlyFile(let name):
      return file.lastPathComponent == name
    case .ifUntouched(let ledger):
      guard
        let record = ledger?.exports.last(where: {
          $0.folder == folder.path && $0.file == file.lastPathComponent
        })
      else { return true }
      guard let current = try? Data(contentsOf: file) else { return false }
      return ExportLedger.hash(of: current) == record.sha256
    }
  }

  /// "Reunião (2).md" é a versão de "Reunião": o nome base de um arquivo com número é o título.
  private static func baseName(of file: String) -> String {
    String(file.dropLast(".md".count))
  }

  private func remember(
    _ placed: Placed, in ledger: inout ExportLedger, folder: URL, sessionFolder: URL
  ) {
    ledger.exports.append(
      ExportLedger.Record(
        version: placed.result.version, folder: folder.path,
        file: placed.result.url.lastPathComponent, sha256: placed.sha256))
    do {
      try ledger.write(in: sessionFolder)
    } catch {
      // O arquivo já está no destino. Sem o registro, a próxima versão trata o arquivo como se
      // fosse da própria sessão, sem conferir edições.
      Log.session.error("Exportações: \(error.localizedDescription, privacy: .private)")
    }
  }

  // MARK: Pasta

  /// A pasta precisa existir. Com `mayCreate`, se só ela falta, mas a pasta de cima existe, é
  /// criada, como na primeira gravação em Documentos/Reuniões. Volume removido não é recriado, e
  /// uma pasta que a sessão já usou e foi apagada também não (`mayCreate: false`).
  private func prepare(_ folder: URL, mayCreate: Bool) throws {
    var isDirectory: ObjCBool = false
    if FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory) {
      guard isDirectory.boolValue else { throw ExportError.folderUnavailable(path: folder.path) }
      return
    }
    let parent = folder.deletingLastPathComponent()
    guard mayCreate,
      FileManager.default.fileExists(atPath: parent.path, isDirectory: &isDirectory),
      isDirectory.boolValue
    else { throw ExportError.folderUnavailable(path: folder.path) }
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    } catch {
      throw ExportError.folderUnavailable(path: folder.path)
    }
  }

  // MARK: Gravação atômica

  /// Escreve num arquivo temporário da mesma pasta e troca o nome, para ninguém ler um arquivo
  /// pela metade.
  private func temporaryFile(beside destination: URL, writing data: Data) throws -> URL {
    let temporary = destination.deletingLastPathComponent().appending(
      path: ".\(UUID().uuidString).timbro-tmp", directoryHint: .notDirectory)
    do {
      try data.write(to: temporary)
      let handle = try FileHandle(forWritingTo: temporary)
      try handle.synchronize()
      try handle.close()
    } catch {
      try? FileManager.default.removeItem(at: temporary)
      throw ExportError.writeFailed(path: destination.path, reason: error.localizedDescription)
    }
    return temporary
  }

  /// Substitui um arquivo da própria sessão. `rename` troca o arquivo de uma vez.
  private func write(_ data: Data, replacing destination: URL) throws {
    let temporary = try temporaryFile(beside: destination, writing: data)
    guard rename(temporary.path, destination.path) == 0 else {
      let reason = String(cString: strerror(errno))
      try? FileManager.default.removeItem(at: temporary)
      throw ExportError.writeFailed(path: destination.path, reason: reason)
    }
  }

  /// Cria o arquivo só se ele ainda não existe (`RENAME_EXCL`). Devolve falso se alguém chegou
  /// primeiro.
  private func writeExclusively(_ data: Data, to destination: URL) throws -> Bool {
    let temporary = try temporaryFile(beside: destination, writing: data)
    if renamex_np(temporary.path, destination.path, UInt32(RENAME_EXCL)) == 0 { return true }
    let code = errno
    try? FileManager.default.removeItem(at: temporary)
    if code == EEXIST { return false }
    throw ExportError.writeFailed(path: destination.path, reason: String(cString: strerror(code)))
  }

  // MARK: Front matter

  /// O `sessao` do front matter de um arquivo, ou `nil` se não há front matter do Timbro. Lê só os
  /// primeiros `headSize` bytes: a linha `sessao` precisa estar inteira ali. O Timbro a escreve logo
  /// no começo, então o resto do front matter pode passar disso.
  public static func sessionID(inFileAt url: URL) -> UUID? {
    guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
    defer { try? handle.close() }
    guard var data = try? handle.read(upToCount: headSize) else { return nil }
    // Uma leitura que encheu o limite pode ter parado no meio de uma letra acentuada, e o pedaço
    // dela não é UTF-8. A linha cortada fica de fora: uma quebra de linha nunca está dentro de uma
    // letra.
    if data.count == headSize, let lastBreak = data.lastIndex(of: UInt8(ascii: "\n")) {
      data = data[...lastBreak]
    }
    guard let head = String(data: data, encoding: .utf8) else { return nil }

    var lines = head.split(separator: "\n", omittingEmptySubsequences: false).makeIterator()
    guard lines.next().map({ $0.trimmingCharacters(in: .whitespaces) }) == "---" else { return nil }
    while let line = lines.next() {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if trimmed == "---" { return nil }
      if trimmed.hasPrefix("sessao:") {
        let value = trimmed.dropFirst("sessao:".count).trimmingCharacters(in: .whitespaces)
        return UUID(uuidString: value.trimmingCharacters(in: CharacterSet(charactersIn: "\"")))
      }
    }
    return nil
  }
}
