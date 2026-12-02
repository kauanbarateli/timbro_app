import Foundation

/// Enquadramento do Native Messaging e do socket: 4 bytes de tamanho na ordem nativa e o corpo em JSON UTF-8.
public enum Framing {
  /// Limite do contrato v1 (especificação, 8.1). O host de prova aceita mais para receber amostras de DOM.
  public static let contractMaxPayload = 64 * 1024

  public static func encode(_ payload: Data) -> Data {
    var length = UInt32(payload.count)
    var frame = Data(bytes: &length, count: 4)
    frame.append(payload)
    return frame
  }
}

/// Junta pedaços de leitura em quadros completos. Decide o limite pelo cabeçalho, sem esperar nem guardar o corpo.
/// Quadros bons que vieram antes de um quadro ruim no mesmo pedaço são entregues; depois da falha, nada mais sai.
public struct FrameDecoder {
  public enum Failure: Error, Equatable {
    case frameTooLarge(declared: UInt32)
    case truncated
  }

  private let maxPayload: Int
  private var pending = Data()
  public private(set) var failure: Failure?

  public init(maxPayload: Int) {
    self.maxPayload = maxPayload
  }

  public mutating func feed(_ chunk: Data) -> [Data] {
    guard failure == nil else { return [] }
    pending.append(chunk)
    var frames: [Data] = []
    while pending.count >= 4 {
      let declared = pending.prefix(4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
      guard Int(declared) <= maxPayload else {
        failure = .frameTooLarge(declared: declared)
        break
      }
      let total = 4 + Int(declared)
      guard pending.count >= total else { break }
      frames.append(Data(pending.dropFirst(4).prefix(Int(declared))))
      pending = Data(pending.dropFirst(total))
    }
    return frames
  }

  /// Chamar quando a conexão acabar. Sobras de um quadro incompleto são uma falha.
  public mutating func finish() {
    if failure == nil && !pending.isEmpty { failure = .truncated }
  }
}
