import CryptoKit
import Foundation

/// `exportacoes.json`: o que o exportador gravou para a sessão, com o hash de cada arquivo. É por
/// ele que a próxima escrita sabe se o arquivo ainda é o que o Timbro escreveu ou se a pessoa o
/// editou por fora (especificação, seção 11). Mora na pasta da sessão e some com ela.
public struct ExportLedger: Codable, Equatable, Sendable {
  public static let fileName = "exportacoes.json"

  public struct Record: Codable, Equatable, Sendable {
    /// A versão do documento que foi gravada.
    public var version: Int
    /// A pasta, como o exportador a recebeu.
    public var folder: String
    /// O nome do arquivo, sem a pasta.
    public var file: String
    /// SHA-256 em hexadecimal do que foi escrito.
    public var sha256: String

    public var url: URL {
      URL(fileURLWithPath: folder, isDirectory: true).appending(
        path: file, directoryHint: .notDirectory)
    }
  }

  var schema = 1
  /// Na ordem em que foram gravados. O último é o arquivo vivo da sessão.
  public var exports: [Record] = []

  public var last: Record? { exports.last }

  /// O registro da sessão, ou um vazio se não há (nenhuma exportação ainda, ou arquivo ilegível).
  public static func read(in sessionFolder: URL) -> ExportLedger {
    let url = sessionFolder.appending(path: fileName)
    guard let data = try? Data(contentsOf: url),
      let ledger = try? JSONDecoder().decode(ExportLedger.self, from: data)
    else { return ExportLedger() }
    return ledger
  }

  func write(in sessionFolder: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(self).write(
      to: sessionFolder.appending(path: Self.fileName), options: .atomic)
  }

  public static func hash(of data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
  }
}
