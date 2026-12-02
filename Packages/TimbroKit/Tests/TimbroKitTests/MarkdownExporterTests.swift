import Foundation
import Testing

@testable import TimbroKit

private let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
private let startedAt = Date(timeIntervalSince1970: 1_796_144_602)

private func document(
  id: UUID = UUID(), title: String = "Reunião de 01-12-2026 14h03", text: String = "Olá, mundo."
) -> SessionDocument {
  SessionDocument(
    sessionID: id, title: title, startedAt: startedAt, duration: 30, sourceLabel: "Microfone",
    speakers: [.you()],
    utterances: [Utterance(start: 1, end: 3, text: text, speakerID: Speaker.you().id)])
}

/// Quantos bytes do começo do arquivo o exportador lê para achar o `sessao`.
private let headSize = 4096

/// O documento que `make` monta com um texto comprido, tal que o Markdown dele tem `character`
/// partido no fim desse começo: `bytesInside` bytes dele ficam dentro, e o resto fica de fora.
private func document(
  splitting character: String, bytesInside: Int, in make: (String) -> SessionDocument
) throws -> SessionDocument {
  let marker = "marcador"
  let rendered = Data(MarkdownRenderer.render(make(marker), timeZone: saoPaulo).utf8)
  let start = try #require(rendered.firstRange(of: Data(marker.utf8))).lowerBound
  let padding = String(repeating: "a", count: headSize - bytesInside - start)
  return make(padding + character + " depois")
}

/// Se o byte `headSize` do arquivo cai mesmo dentro de `character`, com `bytesInside` bytes antes.
private func isSplit(_ file: URL, inside character: String, after bytesInside: Int) throws -> Bool {
  let bytes = try Data(contentsOf: file)
  return bytes.dropFirst(headSize - bytesInside).starts(with: Data(character.utf8))
    && bytesInside > 0 && bytesInside < character.utf8.count
}

/// Pasta temporária própria de cada teste, apagada no fim.
private final class Sandbox {
  let root: URL
  init() throws {
    root = FileManager.default.temporaryDirectory.appending(
      path: "timbro-testes-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }
  deinit { try? FileManager.default.removeItem(at: root) }
  var reunioes: URL { root.appending(path: "Reuniões", directoryHint: .isDirectory) }
  func names(in folder: URL) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
  }
}

@Suite("Exportação do Markdown")
struct MarkdownExporterTests {
  private let exporter = MarkdownExporter()

  @Test("grava <título>.md com o Markdown renderizado e não deixa arquivo temporário")
  func writesFileAtomically() throws {
    let sandbox = try Sandbox()
    try FileManager.default.createDirectory(at: sandbox.reunioes, withIntermediateDirectories: true)
    let doc = document()

    let result = try exporter.export(doc, to: sandbox.reunioes, timeZone: saoPaulo)

    #expect(result.url.lastPathComponent == "Reunião de 01-12-2026 14h03.md")
    #expect(result.url.deletingLastPathComponent().path == sandbox.reunioes.path)
    let written = try String(contentsOf: result.url, encoding: .utf8)
    #expect(written == MarkdownRenderer.render(doc, timeZone: saoPaulo))
    #expect(try sandbox.names(in: sandbox.reunioes) == ["Reunião de 01-12-2026 14h03.md"])
  }

  @Test("cria a pasta de destino quando só ela falta")
  func createsMissingFolder() throws {
    let sandbox = try Sandbox()

    let result = try exporter.export(document(), to: sandbox.reunioes, timeZone: saoPaulo)

    #expect(FileManager.default.fileExists(atPath: result.url.path))
  }

  @Test("arquivo de outra sessão com o mesmo nome vira (2), depois (3), e nunca é sobrescrito")
  func neverOverwritesAnotherSession() throws {
    let sandbox = try Sandbox()
    let first = try exporter.export(document(), to: sandbox.reunioes, timeZone: saoPaulo)
    let firstText = try String(contentsOf: first.url, encoding: .utf8)

    let second = try exporter.export(document(), to: sandbox.reunioes, timeZone: saoPaulo)
    let third = try exporter.export(document(), to: sandbox.reunioes, timeZone: saoPaulo)

    #expect(second.url.lastPathComponent == "Reunião de 01-12-2026 14h03 (2).md")
    #expect(third.url.lastPathComponent == "Reunião de 01-12-2026 14h03 (3).md")
    #expect(try String(contentsOf: first.url, encoding: .utf8) == firstText)
    #expect(try sandbox.names(in: sandbox.reunioes).count == 3)
  }

  @Test("arquivo sem front matter do Timbro, como uma nota sua, também é preservado")
  func preservesForeignFile() throws {
    let sandbox = try Sandbox()
    try FileManager.default.createDirectory(at: sandbox.reunioes, withIntermediateDirectories: true)
    let foreign = sandbox.reunioes.appending(path: "Reunião de 01-12-2026 14h03.md")
    try "Minhas anotações\n".write(to: foreign, atomically: true, encoding: .utf8)

    let result = try exporter.export(document(), to: sandbox.reunioes, timeZone: saoPaulo)

    #expect(result.url.lastPathComponent == "Reunião de 01-12-2026 14h03 (2).md")
    #expect(try String(contentsOf: foreign, encoding: .utf8) == "Minhas anotações\n")
  }

  @Test("exportar de novo a mesma sessão substitui o próprio arquivo")
  func sameSessionReplacesItself() throws {
    let sandbox = try Sandbox()
    var doc = document()
    let first = try exporter.export(doc, to: sandbox.reunioes, timeZone: saoPaulo)

    doc.version = 2
    let second = try exporter.export(doc, to: sandbox.reunioes, timeZone: saoPaulo)

    #expect(second.url == first.url)
    #expect(try String(contentsOf: second.url, encoding: .utf8).contains("versao: 2"))
    #expect(try sandbox.names(in: sandbox.reunioes).count == 1)
  }

  @Test(
    "exportar de novo substitui o próprio arquivo com um caractere partido no corte",
    arguments: [
      ("ã", 1), ("é", 1), ("ç", 1),  // 2 bytes
      ("€", 1), ("€", 2),  // 3 bytes
      ("🎙", 1), ("🎙", 2), ("🎙", 3),  // 4 bytes
    ])
  func replacesItselfWhenTheReadEndsInsideACharacter(character: String, bytesInside: Int) throws {
    let sandbox = try Sandbox()
    let doc = try document(splitting: character, bytesInside: bytesInside) { document(text: $0) }
    let first = try exporter.export(doc, to: sandbox.reunioes, timeZone: saoPaulo)
    try #require(try isSplit(first.url, inside: character, after: bytesInside))

    let second = try exporter.export(doc, to: sandbox.reunioes, timeZone: saoPaulo)

    #expect(second.url == first.url)
    #expect(second.outcome == .replaced)
    #expect(try sandbox.names(in: sandbox.reunioes) == ["Reunião de 01-12-2026 14h03.md"])
  }

  @Test("um front matter maior que o começo lido, partido numa letra, continua sendo da sessão")
  func replacesItselfWhenTheFrontMatterOutgrowsTheHead() throws {
    let sandbox = try Sandbox()
    // Um nome comprido leva a linha `falantes`, e o `---` que a segue, para além do corte.
    let doc = try document(splitting: "é", bytesInside: 1) { name in
      var doc = document()
      doc.speakers.append(
        Speaker(id: "v1", kind: .voiceGroup(1), provisionalLabel: name))
      return doc
    }
    let first = try exporter.export(doc, to: sandbox.reunioes, timeZone: saoPaulo)
    try #require(try isSplit(first.url, inside: "é", after: 1))
    let written = try Data(contentsOf: first.url)
    let closing = try #require(written.firstRange(of: Data("\n---\n".utf8)))
    try #require(closing.lowerBound > headSize)

    let second = try exporter.export(doc, to: sandbox.reunioes, timeZone: saoPaulo)

    #expect(second.url == first.url)
    #expect(second.outcome == .replaced)
  }

  @Test("as versões seguintes seguem num arquivo só, com um caractere partido no corte")
  func nextVersionsStayInOneFile() throws {
    let sandbox = try Sandbox()
    let session = sandbox.root.appending(path: "sessao", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: session, withIntermediateDirectories: true)
    let doc = try document(splitting: "ç", bytesInside: 1) { document(text: $0) }
    let first = try exporter.export(
      doc, to: sandbox.reunioes, sessionFolder: session, timeZone: saoPaulo)
    try #require(try isSplit(first.url, inside: "ç", after: 1))

    for version in 2...3 {
      let next = try exporter.exportNextVersion(
        of: doc, sessionFolder: session, fallbackFolder: sandbox.reunioes, timeZone: saoPaulo)

      #expect(next.url == first.url)
      #expect(next.outcome == .replaced)
      #expect(next.version == version)
    }
    #expect(try sandbox.names(in: sandbox.reunioes) == ["Reunião de 01-12-2026 14h03.md"])
  }

  @Test("limite: um `sessao` que só começa depois dos primeiros 4096 bytes não é lido")
  func doesNotLookForTheSessionPastTheHead() throws {
    let sandbox = try Sandbox()
    try FileManager.default.createDirectory(at: sandbox.reunioes, withIntermediateDirectories: true)
    let doc = document()
    let reordered = sandbox.reunioes.appending(path: "Reunião de 01-12-2026 14h03.md")
    // Como se outro editor tivesse reordenado o front matter. Na dúvida, o arquivo fica.
    let text =
      "---\nfalantes: [\(String(repeating: "ã", count: headSize))]\n"
      + "sessao: \(doc.sessionID.uuidString)\n---\n"
    try text.write(to: reordered, atomically: true, encoding: .utf8)

    let result = try exporter.export(doc, to: sandbox.reunioes, timeZone: saoPaulo)

    #expect(MarkdownExporter.sessionID(inFileAt: reordered) == nil)
    #expect(result.url.lastPathComponent == "Reunião de 01-12-2026 14h03 (2).md")
    #expect(try String(contentsOf: reordered, encoding: .utf8) == text)
  }

  @Test("arquivo de outra sessão com um caractere partido no corte continua intocado")
  func keepsAnotherSessionsFileWhenTheReadEndsInsideACharacter() throws {
    let sandbox = try Sandbox()
    let other = try document(splitting: "ã", bytesInside: 1) { document(text: $0) }
    let first = try exporter.export(other, to: sandbox.reunioes, timeZone: saoPaulo)
    let firstText = try String(contentsOf: first.url, encoding: .utf8)

    let second = try exporter.export(document(), to: sandbox.reunioes, timeZone: saoPaulo)

    #expect(MarkdownExporter.sessionID(inFileAt: first.url) == other.sessionID)
    #expect(second.url.lastPathComponent == "Reunião de 01-12-2026 14h03 (2).md")
    #expect(try String(contentsOf: first.url, encoding: .utf8) == firstText)
  }

  @Test("o número do conflito entra antes da extensão, mesmo com título cheio de acentos")
  func conflictSuffixKeepsExtension() throws {
    let sandbox = try Sandbox()
    _ = try exporter.export(
      document(title: "Ação & revisão"), to: sandbox.reunioes, timeZone: saoPaulo)

    let second = try exporter.export(
      document(title: "Ação & revisão"), to: sandbox.reunioes, timeZone: saoPaulo)

    #expect(second.url.lastPathComponent == "Ação & revisão (2).md")
  }

  @Test("pasta cujo pai não existe, como um volume removido, é pasta indisponível")
  func missingParentIsUnavailable() throws {
    let sandbox = try Sandbox()
    let unplugged = sandbox.root.appending(
      path: "Volumes/Externo/Reuniões", directoryHint: .isDirectory)

    #expect(throws: ExportError.folderUnavailable(path: unplugged.path)) {
      try exporter.export(document(), to: unplugged, timeZone: saoPaulo)
    }
    #expect(!FileManager.default.fileExists(atPath: sandbox.root.appending(path: "Volumes").path))
  }

  @Test("destino que é um arquivo, e não uma pasta, é pasta indisponível")
  func fileInPlaceOfFolderIsUnavailable() throws {
    let sandbox = try Sandbox()
    let notAFolder = sandbox.root.appending(path: "Reuniões")
    try Data().write(to: notAFolder)

    #expect(throws: ExportError.folderUnavailable(path: notAFolder.path)) {
      try exporter.export(document(), to: notAFolder, timeZone: saoPaulo)
    }
  }

  @Test("lê o identificador da sessão do front matter e ignora o resto")
  func readsSessionIDFromFrontMatter() throws {
    let sandbox = try Sandbox()
    let id = UUID()
    let result = try exporter.export(document(id: id), to: sandbox.reunioes, timeZone: saoPaulo)
    let foreign = sandbox.reunioes.appending(path: "nota.md")
    try "sessao: nao-esta-no-front-matter\n".write(to: foreign, atomically: true, encoding: .utf8)

    #expect(MarkdownExporter.sessionID(inFileAt: result.url) == id)
    #expect(MarkdownExporter.sessionID(inFileAt: foreign) == nil)
    #expect(MarkdownExporter.sessionID(inFileAt: sandbox.root.appending(path: "nada.md")) == nil)
  }
}
