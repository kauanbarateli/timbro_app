import AVFoundation
import Foundation
import TimbroKit

/// Toca o trecho de um grupo da faixa remota com o `AVAudioPlayer`. Tocar um arquivo do próprio
/// app não pede nenhuma permissão do macOS.
final class ClipPlayer: NSObject, ReviewAudioPlayer, AVAudioPlayerDelegate {
  var onFinish: (@MainActor () -> Void)?

  private var player: AVAudioPlayer?
  private var stopTask: Task<Void, Never>?

  enum Failure: Error { case didNotStart }

  func play(_ clip: ReviewClip, in track: URL) throws {
    stop()
    let player = try AVAudioPlayer(contentsOf: track)
    player.delegate = self
    // A faixa pode ser mais curta que a fala (uma gravação encerrada no meio).
    let start = min(clip.start, max(player.duration - 0.1, 0))
    player.currentTime = start
    guard player.play() else { throw Failure.didNotStart }
    self.player = player

    // O `AVAudioPlayer` toca até o fim do arquivo: o trecho acaba por conta própria.
    let remaining = max(min(clip.end, player.duration) - start, 0.1)
    stopTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(remaining))
      guard !Task.isCancelled else { return }
      self?.finish()
    }
  }

  func stop() {
    stopTask?.cancel()
    stopTask = nil
    player?.stop()
    player = nil
  }

  private func finish() {
    stop()
    onFinish?()
  }

  nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    Task { @MainActor in self.finish() }
  }
}

#if DEBUG
  /// O tocador do modo falso: não faz som (as fontes falsas gravam tons), só conta o tempo do
  /// trecho e anota o que lhe pediram, para o `dump-state` mostrar.
  final class SilentClipPlayer: ReviewAudioPlayer {
    var onFinish: (@MainActor () -> Void)?
    private(set) var clips: [ReviewClip] = []
    private var task: Task<Void, Never>?

    func play(_ clip: ReviewClip, in track: URL) throws {
      stop()
      clips.append(clip)
      task = Task { [weak self] in
        try? await Task.sleep(for: .seconds(clip.duration))
        guard !Task.isCancelled else { return }
        self?.task = nil
        self?.onFinish?()
      }
    }

    func stop() {
      task?.cancel()
      task = nil
    }
  }
#endif
