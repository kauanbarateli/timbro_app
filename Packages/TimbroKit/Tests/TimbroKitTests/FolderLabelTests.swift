import Foundation
import Testing

@testable import TimbroKit

@Suite("Nome da pasta no painel")
struct FolderLabelTests {
  private let home = URL(filePath: "/Users/kauan", directoryHint: .isDirectory)

  @Test(
    "pastas da pasta pessoal aparecem como no Finder em português, com barras",
    arguments: [
      ("/Users/kauan/Documents/Reuniões", "Documentos / Reuniões"),
      ("/Users/kauan/Documents", "Documentos"),
      ("/Users/kauan/Desktop/Reuniões", "Mesa / Reuniões"),
      ("/Users/kauan/Downloads", "Downloads"),
      // Mais fundo, só as duas últimas pastas.
      ("/Users/kauan/Documents/Trabalho/Reuniões", "Trabalho / Reuniões"),
      ("/Users/kauan", "Pasta pessoal"),
    ])
  func insideHome(path: String, expected: String) {
    #expect(FolderLabel.make(for: URL(filePath: path), home: home) == expected)
  }

  @Test("fora da pasta pessoal, as duas últimas pastas do caminho")
  func outsideHome() {
    #expect(
      FolderLabel.make(for: URL(filePath: "/Volumes/Externo/Reuniões"), home: home)
        == "Externo / Reuniões")
    #expect(FolderLabel.make(for: URL(filePath: "/Reuniões"), home: home) == "Reuniões")
  }

  @Test("o nome do arquivo não entra, só a pasta que o contém")
  func ofFileUsesParentFolder() {
    let file = URL(filePath: "/Users/kauan/Documents/Reuniões/Reunião de 01-12-2026 14h03.md")

    #expect(FolderLabel.make(forFile: file, home: home) == "Documentos / Reuniões")
  }
}
