import Darwin
import Foundation
import Synchronization

/// Roda um comando até o fim, com a entrada pela entrada padrão, um tempo limite e cancelamento. A
/// saída de erro é descartada: ela pode repetir o texto enviado.
enum Subprocess {
  struct Command: Sendable {
    var executable: URL
    var arguments: [String]
    var environment: [String: String]
    var directory: URL
    var input = Data()
    var timeout: Duration
  }

  struct Output: Sendable {
    var status: Int32
    var data: Data
    var timedOut: Bool
  }

  /// Lança `CancellationError` se a tarefa for cancelada, depois de encerrar o processo.
  static func run(_ command: Command) async throws -> Output {
    let running = RunningProcess()
    let output = try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation {
        (continuation: CheckedContinuation<Output, any Error>) in
        // A espera bloqueia a thread, então fica fora do pool das tarefas.
        DispatchQueue.global(qos: .utility).async {
          continuation.resume(with: Result { try running.run(command) })
        }
      }
    } onCancel: {
      running.cancel()
    }
    try Task.checkCancellation()
    return output
  }
}

/// O processo em andamento. O `Process` fica na thread que o roda; de fora só se manda sinal.
private final class RunningProcess: Sendable {
  private struct State {
    var pid: pid_t = 0
    var isCancelled = false
    var isFinished = false
  }

  /// Quanto um processo tem para sair depois do SIGTERM.
  private static let grace: DispatchTimeInterval = .seconds(3)

  private let state = Mutex(State())

  func cancel() {
    state.withLock { $0.isCancelled = true }
    signal(SIGTERM)
    DispatchQueue.global().asyncAfter(deadline: .now() + Self.grace) { self.signal(SIGKILL) }
  }

  private func signal(_ number: Int32) {
    state.withLock {
      if $0.pid > 0, !$0.isFinished { _ = kill($0.pid, number) }
    }
  }

  func run(_ command: Subprocess.Command) throws -> Subprocess.Output {
    let process = Process()
    process.executableURL = command.executable
    process.arguments = command.arguments
    process.environment = command.environment
    process.currentDirectoryURL = command.directory
    let input = Pipe()
    let output = Pipe()
    process.standardInput = input
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice

    let collected = Collected()
    let closed = DispatchSemaphore(value: 0)
    output.fileHandleForReading.readabilityHandler = { handle in
      let data = handle.availableData
      if data.isEmpty {
        handle.readabilityHandler = nil
        closed.signal()
      } else {
        collected.append(data)
      }
    }
    defer { output.fileHandleForReading.readabilityHandler = nil }
    let exited = DispatchSemaphore(value: 0)
    process.terminationHandler = { _ in exited.signal() }

    try state.withLock {
      if $0.isCancelled { throw CancellationError() }
      try process.run()
      $0.pid = process.processIdentifier
    }

    // Um processo que sai sem ler a entrada não pode derrubar o Timbro com SIGPIPE.
    let writer = input.fileHandleForWriting
    _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
    let data = command.input
    DispatchQueue.global(qos: .utility).async {
      try? writer.write(contentsOf: data)
      try? writer.close()
    }

    var timedOut = false
    let limit = DispatchTimeInterval.milliseconds(Int(command.timeout / .milliseconds(1)))
    if exited.wait(timeout: .now() + limit) == .timedOut {
      timedOut = true
      signal(SIGTERM)
      if exited.wait(timeout: .now() + Self.grace) == .timedOut {
        signal(SIGKILL)
        exited.wait()
      }
    }
    state.withLock { $0.isFinished = true }
    // Um neto do processo poderia segurar a saída aberta: a espera por ela tem prazo.
    _ = closed.wait(timeout: .now() + 2)
    return Subprocess.Output(
      status: process.terminationStatus, data: collected.data, timedOut: timedOut)
  }

  private final class Collected: Sendable {
    private let buffer = Mutex(Data())
    var data: Data { buffer.withLock { $0 } }
    func append(_ more: Data) { buffer.withLock { $0.append(more) } }
  }
}
