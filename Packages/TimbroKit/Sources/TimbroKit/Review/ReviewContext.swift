import Foundation

/// O que a sessão entrega à janela de revisão: o documento a corrigir, a faixa de onde sai o
/// trecho para ouvir, e os nomes do Meet para o autocompletar.
public struct ReviewContext: Sendable {
  public var document: SessionDocument
  /// A faixa remota, se o arquivo ainda está na pasta da sessão. Sem ele, o trecho não toca.
  public var remoteTrack: URL?
  /// Os participantes que a extensão viu na aba do Meet, sem repetir. Vazio sem vínculo.
  public var participants: [String]
  /// Os motores de **Transcrever de novo…**, com as faixas no disco (ticket 43). Vazio esconde a
  /// ação.
  public var retranscription: [RetranscriptionOption]

  public init(
    document: SessionDocument, remoteTrack: URL?, participants: [String],
    retranscription: [RetranscriptionOption] = []
  ) {
    self.document = document
    self.remoteTrack = remoteTrack
    self.participants = participants
    self.retranscription = retranscription
  }

  /// Lê da pasta da sessão o que a revisão usa. Falta de arquivo não é erro: a janela só perde o
  /// trecho ou o autocompletar.
  public static func load(
    document: SessionDocument, remoteTrack: URL?, signalLog: URL
  ) -> ReviewContext {
    let track = remoteTrack.flatMap {
      FileManager.default.fileExists(atPath: $0.path) ? $0 : nil
    }
    let participants = (try? ReviewNames.participants(inSignalLogAt: signalLog)) ?? []
    return ReviewContext(document: document, remoteTrack: track, participants: participants)
  }
}
