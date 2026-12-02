import AVFoundation
import CaptureCore
import CoreAudio
import Foundation

/// Microfone via `AVAudioEngine` no dispositivo escolhido, sem processamento de voz.
final class MicSource: AudioSource, @unchecked Sendable {
    private let requestedUID: String?
    private let engine = AVAudioEngine()
    private let queue = DispatchQueue(label: "timbro.mic.control")
    private var handler: (@Sendable (AudioChunk) -> Void)?
    private var onEvent: (@Sendable (SourceEvent) -> Void)?
    private var observer: NSObjectProtocol?
    private var started = false
    private(set) var deviceName = "?"
    private var deviceInfo: [String] = []

    init(uid: String?) { requestedUID = (uid == nil || uid == "default") ? nil : uid }

    var label: String { "microfone \(requestedUID ?? "default")" }
    var details: [String] { queue.sync { deviceInfo } }

    func prepare() async throws {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return
        case .notDetermined:
            printErr("→ O macOS vai pedir acesso ao microfone para o app que roda este terminal. Aceite a janela.")
            guard await AVCaptureDevice.requestAccess(for: .audio) else { throw CLIError.message("acesso ao microfone negado") }
        default:
            throw CLIError.message("acesso ao microfone negado. Libere em Ajustes do Sistema › Privacidade e Segurança › Microfone.")
        }
    }

    func start(handler: @escaping @Sendable (AudioChunk) -> Void, onEvent: @escaping @Sendable (SourceEvent) -> Void) async throws {
        self.handler = handler
        self.onEvent = onEvent
        try queue.sync { try configureAndStart() }
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
            guard let self else { return }
            self.queue.async { self.handleConfigurationChange() }
        }
        started = true
    }

    func stop() async {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        queue.sync {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
    }

    private func resolveDevice() -> AudioObjectID? {
        guard let uid = requestedUID else { return nil }
        if let id = HAL.deviceID(forUID: uid), HAL.channelCount(id, scope: kAudioDevicePropertyScopeInput) > 0 { return id }
        onEvent?(SourceEvent(kind: "mic-fallback-default", detail: "microfone \(uid) indisponível; usando o padrão"))
        return nil
    }

    private func configureAndStart() throws {
        let input = engine.inputNode
        let explicit = resolveDevice()
        if let explicit { try input.auAudioUnit.setDeviceID(explicit) }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw CLIError.message("o microfone não entregou um formato válido (sem dispositivo de entrada?)")
        }
        let id = explicit ?? HAL.defaultInputID
        deviceName = HAL.deviceName(id) ?? "?"
        let latency = HAL.inputLatency(id).map { "\($0.key)=\(String(format: "%.1f", $0.value))" }.sorted().joined(separator: " ")
        deviceInfo = ["microfone: \(deviceName) (uid \(HAL.deviceUID(id) ?? "?")), \(Int(format.sampleRate)) Hz, \(format.channelCount) canal(is), \(latency)"]
        let handler = self.handler
        input.installTap(onBus: 0, bufferSize: 4_096, format: format) { buffer, time in
            let frames = Int(buffer.frameLength)
            guard frames > 0, let data = buffer.floatChannelData else { return }
            let channels = Int(buffer.format.channelCount)
            var mono = [Float](repeating: 0, count: frames)
            if channels == 1 {
                mono.withUnsafeMutableBufferPointer { $0.baseAddress!.update(from: data[0], count: frames) }
            } else {
                for c in 0..<channels { for i in 0..<frames { mono[i] += data[c][i] } }
                let scale = 1 / Float(channels)
                for i in 0..<frames { mono[i] *= scale }
            }
            let host = time.isHostTimeValid ? HostClock.seconds(fromHostTime: time.hostTime) : HostClock.now()
            handler?(AudioChunk(hostSeconds: host, sampleRate: buffer.format.sampleRate, samples: mono))
        }
        engine.prepare()
        try engine.start()
    }

    /// O engine para sozinho quando o hardware muda (troca de microfone, fones, taxa de amostragem).
    private func handleConfigurationChange() {
        guard started else { return }
        let before = deviceName
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        for attempt in 1...5 {
            do {
                try configureAndStart()
                onEvent?(SourceEvent(kind: "mic-config-change", detail: "\(before) → \(deviceName) (tentativa \(attempt))"))
                return
            } catch {
                onEvent?(SourceEvent(kind: "mic-restart-failed", detail: "tentativa \(attempt): \(error)"))
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
        onEvent?(SourceEvent(kind: "mic-lost", detail: "o microfone não voltou depois de 5 tentativas"))
    }
}
