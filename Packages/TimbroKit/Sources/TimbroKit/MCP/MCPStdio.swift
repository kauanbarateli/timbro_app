import Darwin
import Foundation

extension MCPServer {
  /// O transporte stdio: uma mensagem por linha na entrada, uma resposta por linha na saída, e
  /// nada além disso na saída. Roda até o cliente fechar a entrada.
  ///
  /// Devolve 0 no fim normal, inclusive quando o cliente fecha a saída, e 1 se a leitura falha.
  public func serve(input: Int32 = STDIN_FILENO, output: Int32 = STDOUT_FILENO) -> Int32 {
    signal(SIGPIPE, SIG_IGN)
    var pending = Data()
    // Depois de recusar uma linha grande demais, o resto dela é jogado fora.
    var discarding = false
    var buffer = [UInt8](repeating: 0, count: 64 * 1024)
    while true {
      let count = read(input, &buffer, buffer.count)
      if count < 0 {
        if errno == EINTR { continue }
        return 1
      }
      if count == 0 { break }
      var chunk = buffer[..<count]
      while let newline = chunk.firstIndex(of: UInt8(ascii: "\n")) {
        if !discarding {
          pending.append(contentsOf: chunk[..<newline])
          guard answer(pending, on: output) else { return 0 }
        }
        discarding = false
        pending.removeAll(keepingCapacity: true)
        chunk = chunk[(newline + 1)...]
      }
      guard !discarding else { continue }
      pending.append(contentsOf: chunk)
      if pending.count > Self.maximumLine {
        guard answer(pending, on: output) else { return 0 }
        pending = Data()
        discarding = true
      }
    }
    if !pending.isEmpty { _ = answer(pending, on: output) }
    return 0
  }

  /// Escreve a resposta, se houver. Falso quando o cliente já não lê.
  private func answer(_ line: Data, on output: Int32) -> Bool {
    guard var reply = handle(line) else { return true }
    reply.append(UInt8(ascii: "\n"))
    return reply.withUnsafeBytes { bytes in
      var sent = 0
      while sent < bytes.count {
        let written = write(output, bytes.baseAddress! + sent, bytes.count - sent)
        if written < 0 {
          if errno == EINTR { continue }
          return false
        }
        sent += written
      }
      return true
    }
  }
}
