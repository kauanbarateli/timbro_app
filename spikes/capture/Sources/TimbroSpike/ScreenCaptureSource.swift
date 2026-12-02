import AppKit
import CaptureCore
import CoreGraphics
import CoreMedia
import Foundation
import ScreenCaptureKit

/// ScreenCaptureKit com filtro por app e só áudio (o vídeo fica em 2×2 px a 2 fps, ignorado).
///
/// Com bundle ID, o filtro cobre **todos** os processos do app e é refeito quando um abre ou fecha
/// (correção de 02/12; a mesma lógica está em `ScreenCaptureTargets`, no TimbroKit). Antes, o
/// spike pegava `first`, e com dois Firefox abertos (o do dia a dia e um perfil de teste, mesmo
/// bundle ID) a faixa saía muda ou não, conforme a ordem da lista e quem abriu depois. Com PID, o
/// filtro é só aquele processo: serve para isolar um deles.
final class ScreenCaptureSource: NSObject, AudioSource, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let bundleID: String?
    private let pid: pid_t?
    private let queue = DispatchQueue(label: "timbro.sck.audio", qos: .userInteractive)
    private var stream: SCStream?
    private var handler: (@Sendable (AudioChunk) -> Void)?
    private var onEvent: (@Sendable (SourceEvent) -> Void)?
    private var apps: [SCRunningApplication] = []
    private var display: SCDisplay?
    private var followTask: Task<Void, Never>?
    private var info: [String] = []

    /// O ScreenCaptureKit não anota `Sendable`; a tarefa de acompanhamento é uma só e `stop()` a espera.
    private struct Target: @unchecked Sendable {
        let stream: SCStream
        let display: SCDisplay
    }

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
        let matches = content.applications.filter { app in
            if let bundleID { return app.bundleIdentifier == bundleID }
            return app.processID == pid
        }
        guard !matches.isEmpty else {
            throw CLIError.message("o ScreenCaptureKit não encontrou o app \(bundleID ?? String(pid ?? 0)). Ele precisa estar aberto.")
        }
        guard let display = content.displays.first else { throw CLIError.message("o ScreenCaptureKit não encontrou nenhuma tela") }
        apps = matches
        self.display = display
        info = matches.map {
            "app no ScreenCaptureKit: \($0.applicationName) (\($0.bundleIdentifier), PID \($0.processID))"
        }
    }

    func start(handler: @escaping @Sendable (AudioChunk) -> Void, onEvent: @escaping @Sendable (SourceEvent) -> Void) async throws {
        guard !apps.isEmpty, let display else { throw CLIError.message("prepare() não rodou") }
        self.handler = handler
        self.onEvent = onEvent
        let filter = SCContentFilter(display: display, including: apps, exceptingWindows: [])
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
        if let bundleID {
            let target = Target(stream: stream, display: display)
            let initial = Set(apps.map(\.processID))
            followTask = Task(priority: .utility) { [self] in
                await follow(target, bundleID: bundleID, initial: initial)
            }
        }
    }

    func stop() async {
        followTask?.cancel()
        await followTask?.value
        followTask = nil
        try? await stream?.stopCapture()
        stream = nil
    }

    /// De 1 em 1 s confere (barato, `NSRunningApplication`) se o app ganhou ou perdeu processos; só
    /// então lista o ScreenCaptureKit e refaz o filtro. Se o ScreenCaptureKit ainda não lista um
    /// processo que o `NSRunningApplication` já vê, insiste por até 5 ciclos.
    private func follow(_ target: Target, bundleID: String, initial: Set<pid_t>) async {
        var applied = initial
        var observed = initial
        var retries = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let running = Set(NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).map(\.processIdentifier))
            if running != observed { observed = running; retries = 5 }
            guard retries > 0 else { continue }
            retries -= 1
            guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) else { continue }
            let listed = content.applications.filter { $0.bundleIdentifier == bundleID }
            let listedPIDs = Set(listed.map(\.processID))
            guard !listedPIDs.isEmpty, listedPIDs != applied else {
                if listedPIDs.isSuperset(of: observed) { retries = 0 }
                continue
            }
            let pids = listedPIDs.sorted().map(String.init).joined(separator: ", ")
            do {
                try await target.stream.updateContentFilter(SCContentFilter(display: target.display, including: listed, exceptingWindows: []))
                applied = listedPIDs
                onEvent?(SourceEvent(kind: "sck-filter-updated", detail: "PIDs \(pids)"))
            } catch {
                onEvent?(SourceEvent(kind: "sck-filter-failed", detail: "PIDs \(pids): \(error.localizedDescription)"))
            }
        }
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
