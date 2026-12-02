#if DEBUG
  import Foundation
  import TimbroKit

  /// Peças falsas para exercitar o fluxo inteiro do app sem microfone, sem permissão do macOS e
  /// sem tocar em Documentos. Só no build Debug, com `--fake-session`. Tudo vai para uma pasta
  /// temporária, que `dump-state` informa.
  enum DebugFakes {
    static var isEnabled: Bool { CommandLine.arguments.contains("--fake-session") }

    static let workFolder = FileManager.default.temporaryDirectory.appending(
      path: "TimbroDebug-\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)

    static func configuration() -> SessionConfiguration {
      let folder = workFolder
      // Como `~/Documents`, a pasta-mãe de `Reuniões` já existe; o exportador só cria a última.
      try? FileManager.default.createDirectory(
        at: folder.appending(path: "Documentos", directoryHint: .isDirectory),
        withIntermediateDirectories: true)
      return SessionConfiguration(
        permissions: AlwaysGrantedPermissions(),
        makeMicrophone: { _ in ToneSource() },
        transcriber: CannedTranscriber(),
        storageRoot: folder.appending(path: "Sessoes", directoryHint: .isDirectory),
        destination: { folder.appending(path: "Documentos/Reuniões", directoryHint: .isDirectory) })
    }
  }

  nonisolated struct AlwaysGrantedPermissions: PermissionProvider {
    func status(for permission: Permission) -> PermissionStatus { .granted }
    func request(_ permission: Permission) async -> Bool { true }
  }

  /// Um tom de 440 Hz escrito em tempo real, com o nível oscilando.
  nonisolated final class ToneSource: AudioSource {
    private let task = LockedTask()

    func start(
      writer: TrackWriter, clock: any SessionClock, onLevel: @escaping @Sendable (Float) -> Void
    ) async throws {
      task.set(
        Task.detached {
          var phase = 0.0
          var tick = 0
          while !Task.isCancelled {
            let samples = (0..<1_600).map { _ -> Float in
              phase += 2 * .pi * 440 / 16_000
              return 0.3 * Float(sin(phase))
            }
            try? writer.append(samples: samples)
            tick += 1
            onLevel(0.15 + 0.1 * Float(sin(Double(tick) / 3)) + 0.1)
            try? await Task.sleep(for: .milliseconds(100))
          }
        })
    }

    func stop() async { task.cancel() }
  }

  /// Guarda uma `Task` de forma segura entre threads.
  private nonisolated final class LockedTask: @unchecked Sendable {
    private let lock = NSLock()
    private var task: Task<Void, Never>?
    func set(_ task: Task<Void, Never>) {
      lock.lock()
      self.task = task
      lock.unlock()
    }
    func cancel() {
      lock.lock()
      task?.cancel()
      task = nil
      lock.unlock()
    }
  }

  /// Devolve falas combinadas, com o progresso andando devagar para a barra poder ser vista.
  nonisolated struct CannedTranscriber: Transcriber {
    func transcribe(
      track: URL, language: Locale, vocabulary: [String],
      progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Segment] {
      for step in 0...8 {
        progress(Double(step) / 8)
        try await Task.sleep(for: .milliseconds(300))
      }
      return [
        Segment(start: 1.2, end: 4.0, text: "Bom dia, vamos começar a reunião."),
        Segment(start: 6.5, end: 9.0, text: "Preciso falar sobre o orçamento de dezembro."),
      ]
    }
  }
#endif
