import CaptureCore
import CoreGraphics
import CoreMedia
import Foundation
import ScreenCaptureKit

/// ScreenCaptureKit com filtro por app e só áudio (o vídeo fica em 2×2 px a 2 fps, ignorado).
final class ScreenCaptureSource: NSObject, AudioSource, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let bundleID: String?
    private let pid: pid_t?
    private let queue = DispatchQueue(label: "timbro.sck.audio", qos: .userInteractive)
    private var stream: SCStream?
    private var handler: (@Sendable (AudioChunk) -> Void)?
    private var onEvent: (@Sendable (SourceEvent) -> Void)?
    private var app: SCRunningApplication?
    private var display: SCDisplay?
    private var info: [String] = []

    init(source: String) {
        if let p = pid_t(source) { pid = p; bundleID = nil } else { pid = nil; bundleID = source }
    }

    var label: String { "sck \(bundleID ?? String(pid ?? 0))" }
    var details: [String] { info }

    func prepare() async throws {
        if !CGPreflightScreenCaptureAccess() {
            printErr("→ O macOS vai pedir permissão de gravação de tela para o app que roda este terminal. Aceite a janela e rode de novo se precisar.")
            _ = CGRequestScreenCaptureAccess()
        }
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        } catch {
            throw CLIError.message("ScreenCaptureKit não liberou o conteúdo: \(error.localizedDescription). Confira Ajustes › Privacidade e Segurança › Gravação de Tela e Áudio do Sistema.")
        }
        let match = content.applications.first { app in
            if let bundleID { return app.bundleIdentifier == bundleID }
            return app.processID == pid
        }
        guard let match else {
            throw CLIError.message("o ScreenCaptureKit não encontrou o app \(bundleID ?? String(pid ?? 0)). Ele precisa estar aberto.")
        }
        guard let display = content.displays.first else { throw CLIError.message("o ScreenCaptureKit não encontrou nenhuma tela") }
        app = match
        self.display = display
        info = ["app no ScreenCaptureKit: \(match.applicationName) (\(match.bundleIdentifier), PID \(match.processID))"]
    }

    func start(handler: @escaping @Sendable (AudioChunk) -> Void, onEvent: @escaping @Sendable (SourceEvent) -> Void) async throws {
        guard let app, let display else { throw CLIError.message("prepare() não rodou") }
        self.handler = handler
        self.onEvent = onEvent
        let filter = SCContentFilter(display: display, including: [app], exceptingWindows: [])
        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = 48_000
        config.channelCount = 2
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 2)
        config.showsCursor = false
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        try await stream.startCapture()
        self.stream = stream
    }

    func stop() async {
        try? await stream?.stopCapture()
        stream = nil
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, sampleBuffer.isValid, sampleBuffer.numSamples > 0,
              let asbd = sampleBuffer.formatDescription?.audioStreamBasicDescription else { return }
        let host = sampleBuffer.presentationTimeStamp.seconds
        var mono: [Float] = []
        try? sampleBuffer.withAudioBufferList { list, _ in
            mono = monoMix(list, frames: sampleBuffer.numSamples)
        }
        guard !mono.isEmpty else { return }
        handler?(AudioChunk(hostSeconds: host, sampleRate: asbd.mSampleRate, samples: mono))
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        onEvent?(SourceEvent(kind: "sck-stopped", detail: error.localizedDescription))
    }
}
