import Foundation

/// Enquadramento do Native Messaging e do socket (especificação, 8.1): 4 bytes de tamanho na
/// ordem nativa e o corpo em JSON UTF-8. É o mesmo nos dois trechos da ponte, entre o Firefox e
/// o `timbro-bridge` e entre o `timbro-bridge` e o app.
public enum Framing {
  /// Limite do contrato v1: mensagens maiores são recusadas nos dois sentidos.
  public static let contractMaxPayload = 64 * 1024

  /// O quadro de um corpo. Quem chama garante que ele cabe nos 32 bits do cabeçalho.
  public static func encode(_ payload: Data) -> Data {
    var length = UInt32(truncatingIfNeeded: payload.count)
    var frame = Data(bytes: &length, count: 4)
    frame.append(payload)
    return frame
  }
}

/// Junta pedaços de leitura em quadros completos. Decide o limite pelo cabeçalho, sem esperar nem
/// guardar o corpo. Quadros bons que vieram antes de um quadro ruim no mesmo pedaço são
/// entregues; depois da falha, nada mais sai.
public struct FrameDecoder: Sendable {
  public enum Failure: Error, Equatable, Sendable {
    /// O cabeçalho declara um corpo acima do limite.
    case frameTooLarge(declared: UInt32)
    /// A conexão acabou no meio de um quadro.
    case truncated

    /// O código do `bridge.error` que corresponde à falha, quando há um.
    public var bridgeErrorCode: BridgeErrorCode? {
      switch self {
      case .frameTooLarge: .frameTooLarge
      case .truncated: nil
      }
    }
  }

  private let maxPayload: Int
  private var pending = Data()
  public private(set) var failure: Failure?

  public init(maxPayload: Int = Framing.contractMaxPayload) {
    self.maxPayload = maxPayload
  }

  /// Entrega os quadros que o pedaço completou, na ordem em que chegaram.
  public mutating func feed(_ chunk: Data) -> [Data] {
    guard failure == nil else { return [] }
    pending.append(chunk)
    var frames: [Data] = []
    while pending.count >= 4 {
      let declared = pending.prefix(4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
      guard Int(declared) <= maxPayload else {
        failure = .frameTooLarge(declared: declared)
        pending = Data()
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
