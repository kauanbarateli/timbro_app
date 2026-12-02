import Foundation

/// O nome curto da pasta de destino, como o painel **Transcrição salva** o mostra:
/// "Documentos / Reuniões".
public enum FolderLabel {
  /// Nomes das pastas da pasta pessoal como o Finder as mostra em português.
  private static let localized = [
    "Documents": "Documentos", "Desktop": "Mesa", "Movies": "Filmes", "Music": "Música",
    "Pictures": "Imagens",
  ]

  public static func make(
    for folder: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser
  ) -> String {
    let folderParts = folder.standardizedFileURL.pathComponents
    let homeParts = home.standardizedFileURL.pathComponents
    var parts: [String]
    if folderParts.starts(with: homeParts) {
      parts = Array(folderParts.dropFirst(homeParts.count))
      if parts.isEmpty { return "Pasta pessoal" }
      parts[0] = localized[parts[0]] ?? parts[0]
    } else {
      parts = Array(folderParts.dropFirst())
    }
    return parts.suffix(2).joined(separator: " / ")
  }

  public static func make(
    forFile file: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser
  ) -> String {
    make(for: file.deletingLastPathComponent(), home: home)
  }
}
