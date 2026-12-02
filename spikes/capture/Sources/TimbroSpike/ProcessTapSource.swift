import AudioToolbox
import CaptureCore
import CoreAudio
import Foundation
import Synchronization

/// Horário de host (de relógio, não de áudio) em que chegou o último buffer.
final class ArrivalClock: Sendable {
    private let value = Mutex<Double>(0)
    func mark() { value.withLock { $0 = HostClock.now() } }
    var last: Double { value.withLock { $0 } }
}

/// Tap de processo do Core Audio, em dois modos: `tap-app` (todos os processos do app, por bundle ID)
/// e `tap-pid` (um processo). Referência: AudioCap, de insidegui.
final class ProcessTapSource: AudioSource, @unchecked Sendable {
    enum Target: Sendable {
        case app(bundleID: String)
        case pid(pid_t)
    }

    private let target: Target
    private let waitSeconds: Double
    private let queue = DispatchQueue(label: "timbro.tap.control")
    private let ioQueue = DispatchQueue(label: "timbro.tap.io", qos: .userInteractive)
    private var handler: (@Sendable (AudioChunk) -> Void)?
    private var onEvent: (@Sendable (SourceEvent) -> Void)?

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var format = AudioStreamBasicDescription()
    private var currentObjects: [AudioObjectID] = []
    private var currentDescriptions: [String] = []
    private var outputName = "?"
    private var monitor: DispatchSourceTimer?
    private var stopped = false
    private var outputListener: AudioObjectPropertyListenerBlock?
    private let arrivals = ArrivalClock()
    private var lastRebuild = 0.0
    private var closedReported = false
    private var silentReported = false

    init(target: Target, waitSeconds: Double) {
        self.target = target
        self.waitSeconds = waitSeconds
    }

    var label: String {
        switch target {
        case .app(let b): return "tap-app \(b)"
        case .pid(let p): return "tap-pid \(p)"
        }
    }

    var details: [String] {
        queue.sync { ["processos no tap: " + (currentDescriptions.isEmpty ? "nenhum" : currentDescriptions.joined(separator: "; ")),
                      "saída (relógio do agregado): \(outputName)",
                      "formato do tap: \(Int(format.mSampleRate)) Hz, \(format.mChannelsPerFrame) canais"] }
    }

    // MARK: Resolução de processos

    private func resolve() -> [HAL.AudioProcess] {
        switch target {
        case .app(let bundleID):
            return HAL.audioProcesses(ofApp: bundleID)
        case .pid(let pid):
            guard let object = HAL.processObject(forPID: pid) else { return [] }
            return HAL.audioProcesses().filter { $0.objectID == object }
        }
    }

    private func describe(_ processes: [HAL.AudioProcess]) -> [String] {
        processes.map { "PID \($0.pid) \($0.bundleID.isEmpty ? $0.executableName : $0.bundleID)\($0.isRunningOutput ? " ▶" : "")" }
    }

    func prepare() async throws {
        let deadline = Date().addingTimeInterval(waitSeconds)
        var processes = resolve()
        var warned = false
        while processes.isEmpty && Date() < deadline {
            if !warned {
                printErr("Aguardando \(label) aparecer na lista de processos de áudio (até \(Int(waitSeconds)) s). Faça o app tocar algum som.")
                warned = true
            }
            try await Task.sleep(for: .milliseconds(500))
            processes = resolve()
        }
        guard !processes.isEmpty else {
            switch target {
            case .app(let b):
                throw CLIError.message("nenhum processo de áudio de \(b). O app precisa ter aberto o áudio (rode `timbro-spike list`).")
            case .pid(let p):
                throw CLIError.message("o PID \(p) não é um processo de áudio no momento (rode `timbro-spike list`).")
            }
        }
        queue.sync {
            currentObjects = processes.map(\.objectID)
            currentDescriptions = describe(processes)
        }
    }

    // MARK: Ciclo de vida

    func start(handler: @escaping @Sendable (AudioChunk) -> Void, onEvent: @escaping @Sendable (SourceEvent) -> Void) async throws {
        self.handler = handler
        self.onEvent = onEvent
        try queue.sync {
            try build(objects: currentObjects)
            lastRebuild = HostClock.now()
        }
        queue.sync { startMonitoring() }
    }

    func stop() async {
        queue.sync {
            stopped = true
            monitor?.cancel()
            monitor = nil
            if let outputListener {
                var addr = HAL.address(kAudioHardwarePropertyDefaultOutputDevice)
                AudioObjectRemovePropertyListenerBlock(HAL.system, &addr, queue, outputListener)
                self.outputListener = nil
            }
            teardown()
        }
    }

    private func build(objects: [AudioObjectID]) throws {
        let description = CATapDescription(stereoMixdownOfProcesses: objects)
        description.uuid = UUID()
        description.name = "timbro-spike"
        description.muteBehavior = .unmuted
        description.isPrivate = true

        var tap = AudioObjectID(kAudioObjectUnknown)
        var status = AudioHardwareCreateProcessTap(description, &tap)
        guard status == noErr else {
            throw HALError(operation: "AudioHardwareCreateProcessTap", status: status,
                           hint: "Confira a permissão de gravação de áudio do sistema para o app que roda o terminal.")
        }
        tapID = tap

        guard let asbd = HAL.read(tap, kAudioTapPropertyFormat, initial: AudioStreamBasicDescription()) else {
            teardown()
            throw HALError(operation: "ler o formato do tap", status: -1)
        }
        guard asbd.mFormatID == kAudioFormatLinearPCM, asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0, asbd.mBitsPerChannel == 32 else {
            teardown()
            throw CLIError.message("formato de tap não suportado pela prova (esperado PCM Float32): \(asbd)")
        }
        format = asbd

        let outputID = HAL.defaultOutputID
        guard let outputUID = HAL.deviceUID(outputID) else {
            teardown()
            throw CLIError.message("não achei a saída de som padrão")
        }
        outputName = HAL.deviceName(outputID) ?? outputUID

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Timbro Spike Tap",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: true,
                kAudioSubTapUIDKey: description.uuid.uuidString,
            ]],
        ]
        var aggregateDevice = AudioObjectID(kAudioObjectUnknown)
        status = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateDevice)
        guard status == noErr else {
            teardown()
            throw HALError(operation: "AudioHardwareCreateAggregateDevice", status: status)
        }
        aggregateID = aggregateDevice

        var proc: AudioDeviceIOProcID?
        let sink = handler
        let channels = max(1, Int(asbd.mChannelsPerFrame))
        let rate = asbd.mSampleRate
        let arrival = arrivals
        status = AudioDeviceCreateIOProcIDWithBlock(&proc, aggregateDevice, ioQueue) { _, inData, _, _, inTime in
            let time = inTime.pointee
            let host = time.mFlags.contains(.hostTimeValid) ? HostClock.seconds(fromHostTime: time.mHostTime) : HostClock.now()
            let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inData))
            let mono = monoMix(list)
            _ = channels
            guard !mono.isEmpty else { return }
            arrival.mark()
            sink?(AudioChunk(hostSeconds: host, sampleRate: rate, samples: mono))
        }
        guard status == noErr, let proc else {
            teardown()
            throw HALError(operation: "AudioDeviceCreateIOProcIDWithBlock", status: status)
        }
        procID = proc
        status = AudioDeviceStart(aggregateDevice, proc)
        guard status == noErr else {
            teardown()
            throw HALError(operation: "AudioDeviceStart", status: status)
        }
    }

    private func teardown() {
        if aggregateID != kAudioObjectUnknown {
            if let procID {
                AudioDeviceStop(aggregateID, procID)
                AudioDeviceDestroyIOProcID(aggregateID, procID)
            }
            AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        procID = nil
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
    }

    /// Recria tap e dispositivo agregado (os processos mudaram, a saída mudou ou o fluxo parou).
    private func rebuild(objects: [AudioObjectID], reason: String) {
        guard !stopped else { return }
        let started = HostClock.now()
        teardown()
        do {
            try build(objects: objects)
            currentObjects = objects
            lastRebuild = HostClock.now()
            onEvent?(SourceEvent(kind: "tap-rebuilt", detail: "\(reason) (levou \(Int((lastRebuild - started) * 1000)) ms)"))
        } catch {
            lastRebuild = HostClock.now()
            onEvent?(SourceEvent(kind: "tap-rebuild-failed", detail: "\(reason): \(error)"))
        }
    }

    // MARK: Monitoramento

    private func startMonitoring() {
        // Mudança da saída de som padrão.
        var addr = HAL.address(kAudioHardwarePropertyDefaultOutputDevice)
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self else { return }
            self.queue.async { self.defaultOutputChanged() }
        }
        outputListener = listener
        AudioObjectAddPropertyListenerBlock(HAL.system, &addr, queue, listener)

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 0.5, repeating: 0.5)
        timer.setEventHandler { [weak self] in self?.tick() }
        monitor = timer
        timer.resume()
    }

    private func defaultOutputChanged() {
        guard !stopped else { return }
        let changedAt = HostClock.now()
        let newName = HAL.deviceName(HAL.defaultOutputID) ?? "?"
        onEvent?(SourceEvent(kind: "default-output-changed", detail: "\(outputName) → \(newName)"))
        // Dá um tempo para ver se o agregado continua entregando; se não, recria com o novo relógio.
        queue.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, !self.stopped else { return }
            let last = self.arrivals.last
            if last < changedAt {
                self.rebuild(objects: self.currentObjects, reason: "saída de som mudou para \(newName) e o tap parou de entregar")
            } else {
                self.onEvent?(SourceEvent(kind: "tap-survived-output-change", detail: "o tap continuou entregando depois da troca de saída"))
            }
        }
    }

    private func tick() {
        guard !stopped else { return }
        let now = HostClock.now()

        // Processos do alvo: novos, saídos.
        let processes = resolve()
        let objects = processes.map(\.objectID).sorted()
        if processes.isEmpty {
            if !closedReported {
                closedReported = true
                onEvent?(SourceEvent(kind: "source-closed", detail: "\(label): nenhum processo de áudio no momento"))
            }
        } else {
            closedReported = false
            if objects != currentObjects.sorted() {
                let old = Set(currentDescriptions)
                let new = Set(describe(processes))
                let added = new.subtracting(old).sorted().joined(separator: ", ")
                let removed = old.subtracting(new).sorted().joined(separator: ", ")
                currentDescriptions = describe(processes)
                var needsRebuild = true
                if case .pid = target { needsRebuild = !objects.contains { currentObjects.contains($0) } }
                if needsRebuild {
                    rebuild(objects: processes.map(\.objectID), reason: "processos de áudio mudaram (+ \(added.isEmpty ? "nada" : added); − \(removed.isEmpty ? "nada" : removed))")
                }
            }
        }

        // Vigia: 3 s sem buffers é queda (silêncio não é queda, o tap entrega buffers mesmo calado).
        let last = arrivals.last
        if last > 0, now - last > 3 {
            if !silentReported {
                silentReported = true
                onEvent?(SourceEvent(kind: "source-no-buffers", detail: "\(label): sem buffers há \(String(format: "%.1f", now - last)) s"))
            }
            if now - lastRebuild > 5, !processes.isEmpty {
                rebuild(objects: processes.map(\.objectID), reason: "sem buffers há \(Int(now - last)) s")
            }
        } else if last > 0 {
            silentReported = false
        }
    }
}
