import AppKit
import CoreGraphics
import CoreMedia
import Foundation
import ScreenCaptureKit
import Synchronization

/// O áudio da reunião pelo **ScreenCaptureKit**, filtrado por app e só com áudio (o vídeo fica em
/// 2×2 px a 2 quadros por segundo e é ignorado). É a alternativa ao tap de processo (decisão D5
/// provisória): pede a permissão de gravação de tela em vez da de áudio do sistema, e o app
/// precisa estar aberto para o macOS listá-lo. Portado da Prova A.
///
/// O filtro cobre **todos os processos do app**, não só o primeiro da lista, e é refeito durante a
/// gravação quando um processo do app abre ou fecha (`ScreenCaptureTargets`). Sem isso, um segundo
/// Firefox (outro perfil, ou aberto depois de começar) tocava para um filtro que não o incluía, e
/// a faixa remota saía muda sem erro (investigação de 02/12, `docs/evidencias/06/`).
final class ScreenCaptureAudioSource: NSObject, AudioSource, SCStreamOutput, SCStreamDelegate,
  @unchecked Sendable
{
  /// O ScreenCaptureKit não anota `Sendable`. Quem usa estes objetos é a tarefa de acompanhamento,
  /// uma só por gravação, que `stop()` cancela e espera antes de parar o stream.
  private struct Target: @unchecked Sendable {
    let stream: SCStream
    let display: SCDisplay
  }

  /// De quanto em quanto tempo se confere se o app ganhou ou perdeu processos.
  private static let followInterval: Duration = .seconds(1)

  private let app: SourceApp
  private let queue = DispatchQueue(
    label: "com.kauanbarateli.timbro.sck.audio", qos: .userInteractive)
  private let sink = Mutex<(any AudioSink)?>(nil)
  private var stream: SCStream?
  private var followTask: Task<Void, Never>?

  init(app: SourceApp) {
    self.app = app
  }

  func start(sink: any AudioSink, clock: any SessionClock) async throws {
    let content: SCShareableContent
    do {
      content = try await SCShareableContent.excludingDesktopWindows(
        false, onScreenWindowsOnly: false)
    } catch {
      throw MeetingAudioError.screenCaptureUnavailable(error.localizedDescription)
    }
    // Todos os processos do app: com um segundo perfil do Firefox aberto, o macOS lista dois, e a
    // ordem muda de uma chamada para outra.
    let running = content.applications.filter { $0.bundleIdentifier == app.bundleID }
    guard !running.isEmpty else { throw MeetingAudioError.appNotRunning(app.name) }
    guard let display = content.displays.first else { throw MeetingAudioError.noDisplay }

    let filter = SCContentFilter(display: display, including: running, exceptingWindows: [])
    let configuration = SCStreamConfiguration()
    configuration.capturesAudio = true
    configuration.excludesCurrentProcessAudio = true
    configuration.sampleRate = 48_000
    configuration.channelCount = 2
    configuration.width = 2
    configuration.height = 2
    configuration.minimumFrameInterval = CMTime(value: 1, timescale: 2)
    configuration.showsCursor = false

    self.sink.withLock { $0 = sink }
    let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
    do {
      try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
      try await stream.startCapture()
    } catch {
      self.sink.withLock { $0 = nil }
      throw MeetingAudioError.screenCaptureUnavailable(error.localizedDescription)
    }
    self.stream = stream

    let target = Target(stream: stream, display: display)
    let initial = Set(running.map(\.processID))
    followTask = Task(priority: .utility) { [self] in
      await follow(target, initial: initial)
    }
  }

  func stop() async {
    followTask?.cancel()
    await followTask?.value
    followTask = nil
    sink.withLock { $0 = nil }
    try? await stream?.stopCapture()
    stream = nil
  }

  // MARK: Acompanhamento dos processos do app

  /// Refaz o filtro quando o app ganha ou perde processos. A consulta de todo ciclo é a barata, do
  /// `NSRunningApplication`; o ScreenCaptureKit só é listado quando o conjunto mudou.
  private func follow(_ target: Target, initial: Set<pid_t>) async {
    var targets = ScreenCaptureTargets(applied: initial)
    let bundleID = app.bundleID
    while !Task.isCancelled {
      try? await Task.sleep(for: Self.followInterval)
      guard !Task.isCancelled else { return }
      let running = Set(
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
          .map(\.processIdentifier))
      guard targets.needsListing(running: running) else { continue }
      guard
        let content = try? await SCShareableContent.excludingDesktopWindows(
          false, onScreenWindowsOnly: false)
      else { continue }
      let listed = content.applications.filter { $0.bundleIdentifier == bundleID }
      guard let proposal = targets.resolve(listed: Set(listed.map(\.processID))), !Task.isCancelled
      else { continue }
      let pids = proposal.sorted().map(String.init).joined(separator: ", ")
      do {
        let filter = SCContentFilter(
          display: target.display, including: listed, exceptingWindows: [])
        try await target.stream.updateContentFilter(filter)
        targets.didApply(proposal)
        sink.withLock({ $0 })?.report(
          SourceEvent(kind: "sck-filter-updated", detail: "\(app.name): PIDs \(pids)"))
      } catch {
        sink.withLock({ $0 })?.report(
          SourceEvent(
            kind: "sck-filter-failed",
            detail: "\(app.name): PIDs \(pids): \(error.localizedDescription)"))
      }
    }
  }

  // MARK: SCStreamOutput

  func stream(
    _ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
    of type: SCStreamOutputType
  ) {
    guard type == .audio, sampleBuffer.isValid, sampleBuffer.numSamples > 0,
      let format = sampleBuffer.formatDescription?.audioStreamBasicDescription,
      let sink = sink.withLock({ $0 })
    else { return }
    // O carimbo do ScreenCaptureKit já é horário de host, em segundos.
    let host = sampleBuffer.presentationTimeStamp.seconds
    var mono: [Float] = []
    try? sampleBuffer.withAudioBufferList { list, _ in
      mono = monoMix(list, frames: sampleBuffer.numSamples)
    }
    guard !mono.isEmpty else { return }
    sink.deliver(AudioChunk(hostTime: host, sampleRate: format.mSampleRate, samples: mono))
  }

  func stream(_ stream: SCStream, didStopWithError error: any Error) {
    sink.withLock({ $0 })?.report(
      SourceEvent(kind: "sck-stopped", detail: error.localizedDescription))
  }
}
