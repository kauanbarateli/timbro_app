import Foundation
import Synchronization

/// O miolo do `timbro-bridge`: repassa quadros entre a entrada e a saída padrão (Native
/// Messaging, com o navegador) e o socket do app (especificação, 8.1).
///
/// O executável não tem estado do contrato. Ele só enquadra, confere o limite de 64 KB, confere
/// que o corpo é um objeto JSON e fala por conta própria quando precisa dizer `bridge.error`:
///
/// - `app_closed`: sem ninguém no socket, ao abrir e a cada quadro da extensão (que repete o
///   `hello` e volta ao normal quando o app abre), e quando o app fecha com a ponte ligada.
/// - `frame_too_large`: quadro acima de 64 KB, em qualquer sentido. O enquadramento se perde e
///   a ponte encerra: o navegador abre outra.
/// - `bad_frame`: o corpo não é um objeto JSON. O quadro é descartado e a ponte continua.
public final class BridgeRelay: Sendable {
  /// A conexão atual com o app. A geração impede que um leitor atrasado feche a conexão seguinte
  /// que reaproveitou o mesmo descritor.
  private struct AppConnection: Equatable {
    var descriptor: Int32
    var generation: Int
  }

  private struct State {
    var app: AppConnection?
    var generation = 0
    var stopping = false
  }

  private let socketPath: String
  private let input: Int32
  private let output: Int32
  private let maxFrame: Int
  private let state = Mutex(State())
  private let outputLock = Mutex(())

  public init(
    socketPath: String = BridgePaths.socketURL().path(percentEncoded: false),
    input: Int32 = STDIN_FILENO, output: Int32 = STDOUT_FILENO,
    maxFrame: Int = Framing.contractMaxPayload
  ) {
    self.socketPath = socketPath
    self.input = input
    self.output = output
    self.maxFrame = maxFrame
  }

  /// Roda até o navegador fechar a entrada. Devolve 0 no fim normal e 1 depois de um quadro
  /// acima do limite.
  public func run() -> Int32 {
    signal(SIGPIPE, SIG_IGN)
    if connectIfNeeded() == nil { emit(.bridgeError(.appClosed)) }

    var decoder = FrameDecoder(maxPayload: maxFrame)
    var status: Int32 = 0
    var buffer = [UInt8](repeating: 0, count: 64 * 1024)
    while true {
      let count = read(input, &buffer, buffer.count)
      if count < 0 {
        if errno == EINTR { continue }
        break
      }
      if count == 0 { break }
      for frame in decoder.feed(Data(buffer[0..<count])) { handleFromBrowser(frame) }
      if case .frameTooLarge? = decoder.failure {
        emit(.bridgeError(.frameTooLarge))
        status = 1
        break
      }
    }
    shutdown()
    return status
  }

  // MARK: Do navegador para o app

  private func handleFromBrowser(_ frame: Data) {
    guard BridgeCodec.isJSONObject(frame) else {
      emit(.bridgeError(.badFrame))
      return
    }
    guard let app = connectIfNeeded() else {
      emit(.bridgeError(.appClosed))
      return
    }
    if !UnixSocket.writeAll(app.descriptor, Framing.encode(frame)) {
      disconnect(app)
      emit(.bridgeError(.appClosed))
    }
  }

  // MARK: Do app para o navegador

  private func readFromApp(_ app: AppConnection) {
    var decoder = FrameDecoder(maxPayload: maxFrame)
    var buffer = [UInt8](repeating: 0, count: 64 * 1024)
    var closedByApp = true
    while true {
      let count = read(app.descriptor, &buffer, buffer.count)
      if count < 0 {
        if errno == EINTR { continue }
        break
      }
      if count == 0 { break }
      for frame in decoder.feed(Data(buffer[0..<count])) { write(Framing.encode(frame)) }
      if decoder.failure != nil {
        closedByApp = false
        emit(.bridgeError(.frameTooLarge))
        break
      }
    }
    let ours = disconnect(app)
    if ours && closedByApp { emit(.bridgeError(.appClosed)) }
  }

  // MARK: Conexão com o app

  private func connectIfNeeded() -> AppConnection? {
    state.withLock { state -> AppConnection? in
      if state.stopping { return nil }
      if let app = state.app { return app }
      guard let descriptor = UnixSocket.connect(path: socketPath) else { return nil }
      state.generation += 1
      let app = AppConnection(descriptor: descriptor, generation: state.generation)
      state.app = app
      Thread.detachNewThread { [self] in readFromApp(app) }
      return app
    }
  }

  /// Fecha a conexão se ela ainda é a atual. Devolve se fechou uma conexão que estava aberta.
  @discardableResult
  private func disconnect(_ app: AppConnection) -> Bool {
    state.withLock { state in
      guard state.app == app else { return false }
      state.app = nil
      close(app.descriptor)
      return !state.stopping
    }
  }

  private func shutdown() {
    state.withLock { state in
      state.stopping = true
      if let app = state.app {
        // O leitor acorda com o fim da conexão e não tem mais a quem avisar.
        Darwin.shutdown(app.descriptor, SHUT_RDWR)
        close(app.descriptor)
        state.app = nil
      }
    }
  }

  // MARK: Saída

  private func emit(_ message: AppMessage) {
    write(Framing.encode(BridgeCodec.encode(message)))
  }

  private func write(_ frame: Data) {
    outputLock.withLock { _ in _ = UnixSocket.writeAll(output, frame) }
  }
}
