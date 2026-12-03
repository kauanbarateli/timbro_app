import Foundation

/// `organizacao.json`, na pasta da sessão: o andamento da organização. É o que faz um app que caiu
/// no meio continuá-la ao reabrir, e uma falha voltar a avisar. Some com a pasta.
struct OrganizationRecord: Codable, Equatable {
  static let fileName = "organizacao.json"
  /// A última resposta recusada, como veio, ao lado do registro. Tem texto da reunião: fica só
  /// neste Mac e some com a pasta.
  static let refusedReplyFileName = "resposta-recusada.txt"

  enum Stage: String, Codable {
    case pending, failed, done
  }

  var schema = 1
  var stage = Stage.pending
  var failure: OrganizationFailure?
  /// A resposta já conferida que ainda não foi gravada: **Tentar de novo** depois de uma pasta
  /// indisponível não chama o Claude outra vez.
  var result: OrganizedMeeting?
  /// O que já passou de uma reunião longa: **Tentar de novo** e a retomada continuam dali.
  var progress: OrganizationProgress?
  /// A chamada que foi recusada ou falhou, sem texto.
  var diagnosis: OrganizationDiagnosis?
  /// A pessoa já fechou a sessão: resolvida a organização, vale a retenção.
  var isClosed = false

  static func read(in folder: URL) -> OrganizationRecord? {
    guard let data = try? Data(contentsOf: folder.appending(path: fileName)) else { return nil }
    return try? JSONDecoder().decode(OrganizationRecord.self, from: data)
  }

  func write(in folder: URL) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    do {
      try encoder.encode(self).write(
        to: folder.appending(path: Self.fileName), options: .atomic)
    } catch {
      Log.session.error(
        "\(Self.fileName, privacy: .public): \(error.localizedDescription, privacy: .private)")
    }
  }

  static func writeRefusedReply(_ reply: String, in folder: URL) {
    do {
      try Data(reply.utf8).write(
        to: folder.appending(path: refusedReplyFileName), options: .atomic)
    } catch {
      Log.session.error(
        "\(refusedReplyFileName, privacy: .public): \(error.localizedDescription, privacy: .private)"
      )
    }
  }

  static func remove(in folder: URL) {
    try? FileManager.default.removeItem(at: folder.appending(path: fileName))
  }
}
