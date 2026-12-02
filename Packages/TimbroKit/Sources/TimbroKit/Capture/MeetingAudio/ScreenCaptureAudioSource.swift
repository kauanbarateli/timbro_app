import CoreGraphics
import CoreMedia
import Foundation
import ScreenCaptureKit
import Synchronization

/// O áudio da reunião pelo **ScreenCaptureKit**, filtrado por app e só com áudio (o vídeo fica em
/// 2×2 px a 2 quadros por segundo e é ignorado). É a alternativa ao tap de processo (decisão D5
/// provisória): pede a permissão de gravação de tela em vez da de áudio do sistema, e o app
/// precisa estar aberto para o macOS listá-lo. Portado da Prova A.
final class ScreenCaptureAudioSource: NSObject, AudioSource, SCStreamOutput, SCStreamDelegate,
  @unchecked Sendable
{
  private let app: SourceApp
  private let queue = DispatchQueue(
    label: "com.kauanbarateli.timbro.sck.audio", qos: .userInteractive)
  private let sink = Mutex<(any AudioSink)?>(nil)
  private var stream: SCStream?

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
    guard let running = content.applications.first(where: { $0.bundleIdentifier == app.bundleID })
    else { throw MeetingAudioError.appNotRunning(app.name) }
    guard let display = content.displays.first else { throw MeetingAudioError.noDisplay }

    let filter = SCContentFilter(display: display, including: [running], exceptingWindows: [])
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
  }

  func stop() async {
    sink.withLock { $0 = nil }
    try? await stream?.stopCapture()
    stream = nil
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
