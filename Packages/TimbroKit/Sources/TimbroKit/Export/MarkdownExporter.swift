import Darwin
import Foundation

public struct ExportResult: Equatable, Sendable {
  public let url: URL
}

public enum ExportError: Error, Equatable, Sendable {
  /// A pasta não existe e não dá para criá-la (volume removido, sem permissão) ou não é uma pasta.
  case folderUnavailable(path: String)
  case writeFailed(path: String, reason: String)
}

/// Grava o Markdown da sessão na pasta de destino, sem nunca sobrescrever arquivo de outra sessão
/// (especificação, seção 11).
public struct MarkdownExporter: Sendable {
  /// Quantos arquivos com o mesmo nome o exportador tenta antes de desistir.
  private static let maximumAttempts = 1000

  public init() {}

  public func export(
    _ document: SessionDocument, to folder: URL, timeZone: TimeZone = .current,
    format: MarkdownFormat = MarkdownFormat()
  ) throws -> ExportResult {
    try prepare(folder)
    let data = Data(MarkdownRenderer.render(document, timeZone: timeZone, format: format).utf8)

    for number in 1...Self.maximumAttempts {
      let name = number == 1 ? "\(document.title).md" : "\(document.title) (\(number)).md"
      let destination = folder.appending(path: name, directoryHint: .notDirectory)

      if FileManager.default.fileExists(atPath: destination.path) {
        // O arquivo da própria sessão é atualizado. Qualquer outro, mesmo sem front matter, fica.
        guard Self.sessionID(inFileAt: destination) == document.sessionID else { continue }
        try write(data, replacing: destination)
        return ExportResult(url: destination)
      }
      if try writeExclusively(data, to: destination) { return ExportResult(url: destination) }
      // Outro processo criou o arquivo entre a checagem e a gravação: tenta o próximo número.
    }
    throw ExportError.writeFailed(path: folder.path, reason: "nomes de arquivo esgotados")
  }

  // MARK: Pasta

  /// A pasta precisa existir. Se só ela falta, mas a pasta de cima existe, é criada, como na
  /// primeira gravação em Documentos/Reuniões. Volume removido não é recriado.
  private func prepare(_ folder: URL) throws {
    var isDirectory: ObjCBool = false
    if FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory) {
      guard isDirectory.boolValue else { throw ExportError.folderUnavailable(path: folder.path) }
      return
    }
    let parent = folder.deletingLastPathComponent()
    guard FileManager.default.fileExists(atPath: parent.path, isDirectory: &isDirectory),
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

  /// O `sessao` do front matter de um arquivo, ou `nil` se não há front matter do Timbro. Lê só o
  /// começo do arquivo.
  public static func sessionID(inFileAt url: URL) -> UUID? {
    guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
    defer { try? handle.close() }
    guard let data = try? handle.read(upToCount: 4096),
      let head = String(data: data, encoding: .utf8)
    else { return nil }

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
