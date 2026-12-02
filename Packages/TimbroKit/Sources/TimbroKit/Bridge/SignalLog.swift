import Foundation

/// Uma linha do `sinais.jsonl`: um sinal aceito pelo Vínculo (especificação, 8.3), já normalizado,
/// com o `receivedAt` e o `timelineAt`. É o que a sugestão de nomes (ticket 14) e a atribuição leem.
///
/// Os campos de `speaking`, `caption` e `participants` são os do contrato v1 (8.2); `v`, `linkId`,
/// `receivedAt` e `timelineAt` são do app. `seq` recomeça a cada vínculo, então `linkId` desfaz o
/// empate quando a extensão troca de aba no meio da gravação.
public struct SignalRecord: Codable, Equatable, Sendable {
  public var v = 1
  public var linkId: String
  public var seq: Int64
  /// `Date.now()` na página, em milissegundos desde 1970.
  public var observedAt: Int64
  /// Quando o app recebeu, em milissegundos desde 1970.
  public var receivedAt: Int64
  /// Segundos na linha do tempo da gravação, sem contar as pausas (8.4).
  public var timelineAt: Double
  public var kind: String
  public var name: String?
  /// `start` ou `end`, só em `speaking`.
  public var state: String?
  /// Só em `caption`, e só quando o `captionText` do `link.ack` permitiu.
  public var text: String?
  /// Só em `participants`. Pode repetir nomes: homônimos são pessoas distintas.
  public var names: [String]?

  init(_ signal: AcceptedSignal, linkID: String) {
    linkId = linkID
    seq = signal.seq
    observedAt = signal.observedAt
    receivedAt = signal.receivedAt
    timelineAt = signal.timelineAt
    switch signal.payload {
    case .speaking(let name, let state):
      kind = "speaking"
      self.name = name
      self.state = state.rawValue
    case .caption(let name, let text):
      kind = "caption"
      self.name = name
      self.text = text
    case .participants(let names):
      kind = "participants"
      self.names = names
    }
  }
}

/// O `sinais.jsonl` da pasta da sessão: uma linha de JSON por sinal aceito, na ordem de chegada.
///
/// Cada sinal abre o arquivo, acrescenta uma linha e fecha. Assim o que já chegou sobrevive a uma
/// queda do app, e o log não guarda estado que precise acompanhar o ciclo da sessão. Ele nunca
/// cria a pasta: se a sessão já foi apagada (**Manter áudio** desligado), o sinal atrasado falha em
/// vez de ressuscitar a pasta. O arquivo é privado do usuário (`0600`).
public struct SignalLog: Sendable {
  public static let fileName = "sinais.jsonl"

  public let url: URL

  public init(url: URL) {
    self.url = url
  }

  public enum Failure: Error, Equatable {
    /// `errno` de `open` ou de `write`.
    case io(Int32)
  }

  /// A linha como vai para o arquivo, sem a quebra de linha. Chaves em ordem alfabética e sem
  /// espaços, para o arquivo esperado dos testes ser comparável byte a byte.
  static func line(for signal: AcceptedSignal, linkID: String) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return try encoder.encode(SignalRecord(signal, linkID: linkID))
  }

  public func append(_ signal: AcceptedSignal, linkID: String) throws {
    var data = try Self.line(for: signal, linkID: linkID)
    data.append(0x0A)
    let descriptor = open(url.path(percentEncoded: false), O_WRONLY | O_APPEND | O_CREAT, 0o600)
    guard descriptor >= 0 else { throw Failure.io(errno) }
    defer { close(descriptor) }
    try data.withUnsafeBytes { buffer in
      var offset = 0
      while offset < buffer.count {
        let written = write(descriptor, buffer.baseAddress! + offset, buffer.count - offset)
        if written < 0 {
          if errno == EINTR { continue }
          throw Failure.io(errno)
        }
        offset += written
      }
    }
  }

  /// Lê o arquivo de volta, uma linha por sinal. Linhas que não são JSON são ignoradas: uma queda
  /// no meio de uma escrita não pode derrubar quem lê.
  public static func read(from url: URL) throws -> [SignalRecord] {
    let text = try String(contentsOf: url, encoding: .utf8)
    let decoder = JSONDecoder()
    return text.split(separator: "\n").compactMap {
      try? decoder.decode(SignalRecord.self, from: Data($0.utf8))
    }
  }
}
