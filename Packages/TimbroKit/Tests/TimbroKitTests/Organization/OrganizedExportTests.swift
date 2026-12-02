import Foundation
import Testing

@testable import TimbroKit

private let title = "Revisão de produto"
private let original = "\(title).md"
private let copy = "\(title) (organizado).md"

private func organized(of document: SessionDocument) -> OrganizedMeeting {
  OrganizedMeeting(
    summary: "Resumo.", decisions: "Nenhuma decisão registrada.",
    tasks: "Nenhuma tarefa registrada.",
    topics: [
      .init(
        title: "Assunto",
        passages: document.utterances.filter { !$0.text.isEmpty }.map {
          .init(utteranceIDs: [$0.id], text: "Limpa.")
        })
    ])
}

/// Pasta de destino e pasta da sessão, próprias de cada teste, já com a transcrição exportada.
private final class Exported {
  let root: URL
  let document = SyntheticMeeting.document()
  let exporter = MarkdownExporter()
  var destination: URL { root.appending(path: "Reuniões", directoryHint: .isDirectory) }
  var session: URL { root.appending(path: "sessao", directoryHint: .isDirectory) }

  init() throws {
    root = FileManager.default.temporaryDirectory.appending(
      path: "timbro-organizada-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: session, withIntermediateDirectories: true)
    _ = try exporter.export(document, to: destination, sessionFolder: session)
  }
  deinit { try? FileManager.default.removeItem(at: root) }

  func organize() throws -> ExportResult {
    try exporter.exportOrganized(organized(of: document), of: document, sessionFolder: session)
  }

  func names() throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: destination.path).sorted()
  }

  func text(_ name: String) throws -> String {
    try String(contentsOf: destination.appending(path: name), encoding: .utf8)
  }
}

@Suite("Exportação: a versão organizada")
struct OrganizedExportTests {
  @Test("substitui o .md intocado, com o mesmo nome, como versão nova")
  func replacesUntouchedTranscript() throws {
    let exported = try Exported()

    let result = try exported.organize()

    #expect(try exported.names() == [original])
    #expect(result.outcome == .replaced)
    #expect(result.version == 2)
    let text = try exported.text(original)
    #expect(text.contains("\nversao: 2\norganizado: true\n---\n"))
    #expect(text.contains("## Resumo\n\nResumo.\n"))
    #expect(ExportLedger.read(in: exported.session).exports.map(\.version) == [1, 2])
  }

  @Test("um arquivo editado por fora não é sobrescrito: a organizada sai ao lado")
  func keepsEditedFile() throws {
    let exported = try Exported()
    let file = exported.destination.appending(path: original)
    let edited = try exported.text(original) + "\nMinha anotação.\n"
    try edited.write(to: file, atomically: true, encoding: .utf8)

    let result = try exported.organize()

    #expect(try exported.names() == [copy, original].sorted())
    #expect(try exported.text(original) == edited)
    #expect(result.url.lastPathComponent == copy)
    #expect(result.outcome == .revisedCopy)
    #expect(try exported.text(copy).contains("organizado: true"))
  }

  @Test("se o arquivo sumiu, a organizada volta com o nome original")
  func recreatesRemovedFile() throws {
    let exported = try Exported()
    try FileManager.default.removeItem(at: exported.destination.appending(path: original))

    let result = try exported.organize()

    #expect(try exported.names() == [original])
    #expect(result.outcome == .created)
  }

  @Test("com a pasta apagada, falha sem recriá-la")
  func folderGone() throws {
    let exported = try Exported()
    try FileManager.default.removeItem(at: exported.destination)

    #expect(throws: ExportError.folderUnavailable(path: exported.destination.path)) {
      try exported.organize()
    }
    #expect(!FileManager.default.fileExists(atPath: exported.destination.path))
  }

  @Test("a revisão salva depois substitui a organizada, e ela pode ser organizada de novo")
  func reviewAfterOrganization() throws {
    let exported = try Exported()
    _ = try exported.organize()
    var reviewed = exported.document
    reviewed.reviewed = true
    reviewed.version = 2

    let saved = try exported.exporter.exportNextVersion(
      of: reviewed, sessionFolder: exported.session, fallbackFolder: exported.destination)

    #expect(saved.version == 3)
    #expect(saved.outcome == .replaced)
    #expect(!(try exported.text(original)).contains("organizado: true"))
    let again = try exported.exporter.exportOrganized(
      organized(of: reviewed), of: reviewed, sessionFolder: exported.session)
    #expect(again.version == 4)
    #expect(try exported.names() == [original])
  }
}
