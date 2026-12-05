import Foundation

/// O que a sessão tinha no disco antes de uma **Transcrever de novo** escrever o texto novo: o
/// `.md` vivo, byte a byte, e os arquivos da pasta que essa escrita troca. Existe só enquanto ela
/// anda. Se o app cair no meio, **Continuar** e **Manter a anterior** voltam a isto primeiro, e a
/// anterior fica como estava, organizada ou limpa. Tem texto da reunião, como o `documento.json`,
/// e some com a pasta.
struct RetranscriptionBackup: Codable {
  static let fileName = "antes-de-transcrever-de-novo.json"

  /// Os arquivos da pasta que a escrita do texto novo troca ou apaga.
  private static let sessionFiles = [
    "documento.json", "transcricao-bruta.json", "turnos-de-voz.json", ExportLedger.fileName,
    OrganizationRecord.fileName, CleanupRecord.fileName,
  ]

  /// Os arquivos que existiam, pelo nome.
  private var files: [String: Data]
  /// O `.md` vivo. Nulo se não estava no disco.
  private var markdown: Data?
  /// O SHA-256 do `.md` novo: reconhece o arquivo mesmo se a queda veio antes de o registro das
  /// exportações o anotar.
  private var writing: String

  /// Guarda o que há no disco, antes de gravar `markdown`, o texto novo.
  static func save(in folder: URL, writing markdown: Data) throws {
    var files: [String: Data] = [:]
    for name in sessionFiles {
      let url = folder.appending(path: name)
      if FileManager.default.fileExists(atPath: url.path) {
        files[name] = try Data(contentsOf: url)
      }
    }
    let backup = RetranscriptionBackup(
      files: files,
      markdown: ExportLedger.read(in: folder).last.flatMap { try? Data(contentsOf: $0.url) },
      writing: ExportLedger.hash(of: markdown))
    try JSONEncoder().encode(backup).write(
      to: folder.appending(path: fileName), options: .atomic)
  }

  /// Devolve o `.md` e a pasta ao que eram. Sem nada guardado, a escrita não começou, e não há o
  /// que fazer. Um arquivo que a pessoa editou depois fica como ela deixou.
  static func restore(in folder: URL, exporter: MarkdownExporter) {
    guard let data = try? Data(contentsOf: folder.appending(path: fileName)),
      let backup = try? JSONDecoder().decode(RetranscriptionBackup.self, from: data)
    else { return }
    let before =
      backup.files[ExportLedger.fileName]
      .flatMap { try? JSONDecoder().decode(ExportLedger.self, from: $0) } ?? ExportLedger()
    let written = ExportLedger.read(in: folder).exports.dropFirst(before.exports.count)
    do {
      // O destino primeiro: se cair no meio daqui, a cópia continua, e a volta se repete.
      for record in written.reversed() {
        try exporter.undoWriting(
          of: record.url, sha256: record.sha256,
          putting: record.url == before.last?.url ? backup.markdown : nil)
      }
      if written.isEmpty, let live = before.last, let markdown = backup.markdown {
        try exporter.undoWriting(of: live.url, sha256: backup.writing, putting: markdown)
      }
    } catch {
      // A pasta de destino não deixa: a da sessão volta assim mesmo, e a próxima versão trata o
      // arquivo que ficou como editado por fora.
      Log.session.error("Manter a anterior: \(error.localizedDescription, privacy: .private)")
    }
    do {
      for name in sessionFiles {
        let url = folder.appending(path: name)
        if let saved = backup.files[name] {
          try saved.write(to: url, options: .atomic)
        } else if FileManager.default.fileExists(atPath: url.path) {
          try FileManager.default.removeItem(at: url)
        }
      }
      remove(in: folder)
    } catch {
      Log.session.error("Manter a anterior: \(error.localizedDescription, privacy: .private)")
    }
  }

  static func remove(in folder: URL) {
    try? FileManager.default.removeItem(at: folder.appending(path: fileName))
  }
}
