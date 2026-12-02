import Foundation
import Testing

@testable import TimbroKit

private let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
private let startedAt = Date(timeIntervalSince1970: 1_796_144_602)
private let sessionID = UUID(uuidString: "7F9C2E1A-3B4D-4C5E-9F60-1A2B3C4D5E6F")!

private func document(
  id: UUID = sessionID, title: String = "Reunião de 01-12-2026 14h03", version: Int = 1,
  text: String = "Olá, mundo."
) -> SessionDocument {
  SessionDocument(
    sessionID: id, title: title, startedAt: startedAt, duration: 30, sourceLabel: "Microfone",
    speakers: [.you()],
    utterances: [Utterance(start: 1, end: 3, text: text, speakerID: Speaker.you().id)],
    version: version)
}

/// Pasta de destino e pasta da sessão, próprias de cada teste.
private final class Sandbox {
  let root: URL
  init() throws {
    root = FileManager.default.temporaryDirectory.appending(
      path: "timbro-versoes-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: sessionFolder, withIntermediateDirectories: true)
  }
  deinit { try? FileManager.default.removeItem(at: root) }
  var reunioes: URL { root.appending(path: "Reuniões", directoryHint: .isDirectory) }
  var sessionFolder: URL { root.appending(path: "Sessoes/sessao", directoryHint: .isDirectory) }
  func names(in folder: URL? = nil) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: (folder ?? reunioes).path).sorted()
  }
  func text(_ name: String) throws -> String {
    try String(contentsOf: reunioes.appending(path: name), encoding: .utf8)
  }
}

private let original = "Reunião de 01-12-2026 14h03.md"
private let revised = "Reunião de 01-12-2026 14h03 (revisado).md"

@Suite("Exportação: versões do arquivo")
struct ExportVersionTests {
  private let exporter = MarkdownExporter()

  // MARK: Hash

  @Test("a primeira exportação lembra o hash do que escreveu, em exportacoes.json")
  func remembersTheHashOfWhatItWrote() throws {
    let sandbox = try Sandbox()

    let result = try exporter.export(
      document(), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)

    #expect(result.version == 1)
    #expect(result.outcome == .created)
    let ledger = ExportLedger.read(in: sandbox.sessionFolder)
    let record = try #require(ledger.exports.last)
    #expect(ledger.exports.count == 1)
    #expect(record.file == original)
    #expect(record.version == 1)
    #expect(record.url.path == result.url.path)
    #expect(record.sha256 == ExportLedger.hash(of: try Data(contentsOf: result.url)))
    #expect(
      FileManager.default.fileExists(
        atPath: sandbox.sessionFolder.appending(path: "exportacoes.json").path))
  }

  @Test("sem a pasta da sessão no meio, a exportação antiga continua igual e não deixa registro")
  func plainExportLeavesNoLedger() throws {
    let sandbox = try Sandbox()

    _ = try exporter.export(document(), to: sandbox.reunioes, timeZone: saoPaulo)

    #expect(try sandbox.names(in: sandbox.sessionFolder).isEmpty)
  }

  // MARK: Próxima versão

  @Test("arquivo que ainda é o que o exportador escreveu é substituído pela nova versão")
  func untouchedFileIsReplaced() throws {
    let sandbox = try Sandbox()
    let first = try exporter.export(
      document(), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)

    let second = try exporter.exportNextVersion(
      of: document(version: 2, text: "Texto revisado."), sessionFolder: sandbox.sessionFolder,
      fallbackFolder: sandbox.reunioes, timeZone: saoPaulo)

    #expect(second.url == first.url)
    #expect(second.version == 2)
    #expect(second.outcome == .replaced)
    let text = try sandbox.text(original)
    #expect(text.contains("versao: 2"))
    #expect(text.contains("Texto revisado."))
    #expect(try sandbox.names() == [original])
    let ledger = ExportLedger.read(in: sandbox.sessionFolder)
    #expect(ledger.exports.map(\.version) == [1, 2])
    #expect(ledger.exports.last?.sha256 == ExportLedger.hash(of: Data(text.utf8)))
  }

  @Test("arquivo editado por fora fica intacto, e a revisão sai como (revisado)")
  func editedFileGetsARevisedCopy() throws {
    let sandbox = try Sandbox()
    let first = try exporter.export(
      document(), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)
    let edited = try String(contentsOf: first.url, encoding: .utf8) + "\nMinha anotação.\n"
    try edited.write(to: first.url, atomically: true, encoding: .utf8)

    let second = try exporter.exportNextVersion(
      of: document(version: 2, text: "Texto revisado."), sessionFolder: sandbox.sessionFolder,
      fallbackFolder: sandbox.reunioes, timeZone: saoPaulo)

    #expect(second.url.lastPathComponent == revised)
    #expect(second.outcome == .revisedCopy)
    #expect(second.version == 2)
    #expect(try sandbox.text(original) == edited)
    #expect(try sandbox.text(revised).contains("versao: 2"))
    #expect(try sandbox.names() == [revised, original])
    #expect(ExportLedger.read(in: sandbox.sessionFolder).exports.last?.file == revised)
  }

  @Test("a revisão seguinte vai para a cópia (revisado), e o original editado segue intacto")
  func nextRevisionFollowsTheRevisedCopy() throws {
    let sandbox = try Sandbox()
    let first = try exporter.export(
      document(), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)
    let edited = try String(contentsOf: first.url, encoding: .utf8) + "\nMinha anotação.\n"
    try edited.write(to: first.url, atomically: true, encoding: .utf8)
    _ = try exporter.exportNextVersion(
      of: document(version: 2), sessionFolder: sandbox.sessionFolder,
      fallbackFolder: sandbox.reunioes, timeZone: saoPaulo)

    let third = try exporter.exportNextVersion(
      of: document(version: 3, text: "Terceira."), sessionFolder: sandbox.sessionFolder,
      fallbackFolder: sandbox.reunioes, timeZone: saoPaulo)

    #expect(third.url.lastPathComponent == revised)
    #expect(third.outcome == .replaced)
    #expect(try sandbox.text(revised).contains("versao: 3"))
    #expect(try sandbox.text(original) == edited)
    #expect(try sandbox.names() == [revised, original])
  }

  @Test("se a cópia (revisado) também foi editada, a próxima versão ganha (2)")
  func editedRevisedCopyAlsoIsKept() throws {
    let sandbox = try Sandbox()
    let first = try exporter.export(
      document(), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)
    try "mexi\n".write(to: first.url, atomically: true, encoding: .utf8)
    let second = try exporter.exportNextVersion(
      of: document(version: 2), sessionFolder: sandbox.sessionFolder,
      fallbackFolder: sandbox.reunioes, timeZone: saoPaulo)
    try "mexi de novo\n".write(to: second.url, atomically: true, encoding: .utf8)

    let third = try exporter.exportNextVersion(
      of: document(version: 3), sessionFolder: sandbox.sessionFolder,
      fallbackFolder: sandbox.reunioes, timeZone: saoPaulo)

    #expect(third.url.lastPathComponent == "Reunião de 01-12-2026 14h03 (revisado) (2).md")
    #expect(try sandbox.text(revised) == "mexi de novo\n")
    #expect(try sandbox.names().count == 3)
  }

  @Test("um arquivo que já se chama (revisado), de outra pessoa, nunca é sobrescrito")
  func neverOverwritesAForeignRevisedName() throws {
    let sandbox = try Sandbox()
    let first = try exporter.export(
      document(), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)
    try "mexi\n".write(to: first.url, atomically: true, encoding: .utf8)
    try "Nota minha\n".write(
      to: sandbox.reunioes.appending(path: revised), atomically: true, encoding: .utf8)

    let second = try exporter.exportNextVersion(
      of: document(version: 2), sessionFolder: sandbox.sessionFolder,
      fallbackFolder: sandbox.reunioes, timeZone: saoPaulo)

    #expect(second.url.lastPathComponent == "Reunião de 01-12-2026 14h03 (revisado) (2).md")
    #expect(try sandbox.text(revised) == "Nota minha\n")
  }

  @Test("arquivo que sumiu: a revisão volta com o nome original")
  func missingFileComesBackWithTheOriginalName() throws {
    let sandbox = try Sandbox()
    let first = try exporter.export(
      document(), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)
    try FileManager.default.removeItem(at: first.url)

    let second = try exporter.exportNextVersion(
      of: document(version: 2), sessionFolder: sandbox.sessionFolder,
      fallbackFolder: sandbox.reunioes, timeZone: saoPaulo)

    #expect(second.url.lastPathComponent == original)
    #expect(second.outcome == .created)
    #expect(try sandbox.text(original).contains("versao: 2"))
    #expect(try sandbox.names() == [original])
  }

  @Test("pasta apagada: a revisão não recria a pasta, é pasta indisponível")
  func removedFolderIsUnavailable() throws {
    let sandbox = try Sandbox()
    _ = try exporter.export(
      document(), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)
    try FileManager.default.removeItem(at: sandbox.reunioes)

    #expect(throws: ExportError.folderUnavailable(path: sandbox.reunioes.path)) {
      try exporter.exportNextVersion(
        of: document(version: 2), sessionFolder: sandbox.sessionFolder,
        fallbackFolder: sandbox.reunioes, timeZone: saoPaulo)
    }
    #expect(!FileManager.default.fileExists(atPath: sandbox.reunioes.path))
  }

  @Test("sem exportação anterior, a primeira versão vai para a pasta de destino atual")
  func withoutHistoryItActsAsTheFirstExport() throws {
    let sandbox = try Sandbox()

    let result = try exporter.exportNextVersion(
      of: document(), sessionFolder: sandbox.sessionFolder, fallbackFolder: sandbox.reunioes,
      timeZone: saoPaulo)

    #expect(result.url.lastPathComponent == original)
    #expect(result.outcome == .created)
    #expect(ExportLedger.read(in: sandbox.sessionFolder).exports.count == 1)
  }

  @Test("a versão nunca anda para trás: igual à anterior vira a seguinte, a seguinte fica")
  func versionNeverGoesBackwards() throws {
    let sandbox = try Sandbox()
    _ = try exporter.export(
      document(version: 3), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder,
      timeZone: saoPaulo)

    let same = try exporter.exportNextVersion(
      of: document(version: 3), sessionFolder: sandbox.sessionFolder,
      fallbackFolder: sandbox.reunioes, timeZone: saoPaulo)
    let ahead = try exporter.exportNextVersion(
      of: document(version: 5), sessionFolder: sandbox.sessionFolder,
      fallbackFolder: sandbox.reunioes, timeZone: saoPaulo)

    #expect(same.version == 4)
    #expect(ahead.version == 5)
    #expect(try sandbox.text(original).contains("versao: 5"))
  }

  // MARK: Nova tentativa da primeira exportação

  @Test("repetir a exportação com o arquivo intocado o substitui")
  func retryingAnUntouchedExportReplacesIt() throws {
    let sandbox = try Sandbox()
    let first = try exporter.export(
      document(), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)

    let again = try exporter.export(
      document(), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)

    #expect(again.url == first.url)
    #expect(again.outcome == .replaced)
    #expect(try sandbox.names() == [original])
  }

  @Test("repetir a exportação depois de editar o arquivo não o sobrescreve: vira (2)")
  func retryingAfterAnEditKeepsTheEdit() throws {
    let sandbox = try Sandbox()
    let first = try exporter.export(
      document(), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)
    try "mexi\n".write(to: first.url, atomically: true, encoding: .utf8)

    let again = try exporter.export(
      document(), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)

    #expect(again.url.lastPathComponent == "Reunião de 01-12-2026 14h03 (2).md")
    #expect(try sandbox.text(original) == "mexi\n")
  }

  @Test("a exportação para outra pasta vira o novo ponto de partida das próximas versões")
  func exportingElsewhereMovesTheHistory() throws {
    let sandbox = try Sandbox()
    let other = sandbox.root.appending(path: "Outra", directoryHint: .isDirectory)
    _ = try exporter.export(
      document(), to: sandbox.reunioes, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)
    _ = try exporter.export(
      document(), to: other, sessionFolder: sandbox.sessionFolder, timeZone: saoPaulo)

    let next = try exporter.exportNextVersion(
      of: document(version: 2), sessionFolder: sandbox.sessionFolder,
      fallbackFolder: sandbox.reunioes, timeZone: saoPaulo)

    #expect(next.url.deletingLastPathComponent().path == other.path)
    #expect(next.outcome == .replaced)
  }

  // MARK: O registro

  @Test("um exportacoes.json ilegível vale como sem histórico")
  func corruptLedgerIsEmpty() throws {
    let sandbox = try Sandbox()
    try "isto não é json".write(
      to: sandbox.sessionFolder.appending(path: "exportacoes.json"), atomically: true,
      encoding: .utf8)

    #expect(ExportLedger.read(in: sandbox.sessionFolder).exports.isEmpty)
  }

  @Test("o hash é o SHA-256 em hexadecimal")
  func hashIsSHA256Hex() {
    // SHA-256 de "abc".
    #expect(
      ExportLedger.hash(of: Data("abc".utf8))
        == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
  }
}
