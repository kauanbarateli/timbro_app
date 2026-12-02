import Foundation

/// Um arquivo de reunião reconhecido na pasta de destino.
struct MeetingFile: Sendable {
  let name: String
  let text: String
  let markdown: MeetingMarkdown
  let modifiedAt: Date

  var title: String {
    if let title = markdown.title, !title.isEmpty { return title }
    return String(name.dropLast(".md".count))
  }
}

/// Uma reunião: a sessão, com o arquivo que vale e as outras cópias (revisada, editada).
struct Meeting: Sendable {
  let main: MeetingFile
  let otherFiles: [String]
  let startedAt: Date

  var id: String { main.markdown.sessionID.uuidString.lowercased() }
}

enum MeetingLibraryError: Error {
  case folderMissing
  case folderUnreadable
}

/// As reuniões salvas na pasta de destino, só para leitura.
///
/// Só entram os `.md` do topo da pasta com front matter do Timbro: as outras notas da pessoa nunca
/// saem daqui, e nenhum caminho é montado com o que o cliente manda.
struct MeetingLibrary: Sendable {
  /// Um Markdown maior que isto não é de uma reunião, e fica de fora.
  static let maximumFileSize = 10 * 1_048_576
  private static let headSize = 4096

  let destination: @Sendable () -> URL

  /// Uma entrada por sessão, da mais nova para a mais antiga.
  func meetings() throws -> [Meeting] {
    Self.meetings(from: try files())
  }

  /// Todos os arquivos reconhecidos.
  func files() throws -> [MeetingFile] {
    let folder = destination().resolvingSymlinksInPath()
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory),
      isDirectory.boolValue
    else { throw MeetingLibraryError.folderMissing }
    let found: [URL]
    do {
      found = try FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: Array(Self.keys), options: [.skipsHiddenFiles])
    } catch {
      Log.mcp.error("Pasta de destino: \(error.localizedDescription, privacy: .private)")
      throw MeetingLibraryError.folderUnreadable
    }
    return found.compactMap(Self.file)
  }

  static func meetings(from files: [MeetingFile]) -> [Meeting] {
    Dictionary(grouping: files, by: \.markdown.sessionID).values.map { versions in
      // Vale a versão mais alta; no empate, o arquivo mexido por último.
      let ordered = versions.sorted {
        ($0.markdown.version, $0.modifiedAt, $1.name) > (
          $1.markdown.version, $1.modifiedAt, $0.name
        )
      }
      let main = ordered[0]
      return Meeting(
        main: main, otherFiles: ordered.dropFirst().map(\.name).sorted(),
        startedAt: date(main.markdown.date) ?? main.modifiedAt)
    }
    .sorted { ($0.startedAt, $1.main.name) > ($1.startedAt, $0.main.name) }
  }

  private static let keys: Set<URLResourceKey> = [
    .isRegularFileKey, .fileSizeKey, .contentModificationDateKey,
  ]

  /// O arquivo, se for um Markdown do Timbro. Os outros são largados depois do começo.
  private static func file(_ url: URL) -> MeetingFile? {
    guard url.pathExtension.lowercased() == "md",
      let values = try? url.resourceValues(forKeys: keys),
      // Um atalho não é um arquivo comum: não se segue para fora da pasta.
      values.isRegularFile == true, (values.fileSize ?? 0) <= maximumFileSize,
      let handle = try? FileHandle(forReadingFrom: url)
    else { return nil }
    defer { try? handle.close() }
    guard let head = try? handle.read(upToCount: headSize),
      String(decoding: head, as: UTF8.self).drop(while: { $0 == "\u{FEFF}" }).hasPrefix("---")
    else { return nil }
    guard let rest = try? handle.readToEnd() ?? Data() else { return nil }
    let text = String(decoding: head + rest, as: UTF8.self)
    guard let markdown = MeetingMarkdown(text) else { return nil }
    return MeetingFile(
      name: url.lastPathComponent, text: text, markdown: markdown,
      modifiedAt: values.contentModificationDate ?? .distantPast)
  }

  private static func date(_ text: String) -> Date? {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.date(from: text)
  }
}
