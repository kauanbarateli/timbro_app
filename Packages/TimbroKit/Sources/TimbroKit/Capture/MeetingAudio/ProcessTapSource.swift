import AudioToolbox
import CoreAudio
import Foundation
import Synchronization

/// Horário de host em que chegou o último buffer. Silêncio não conta como queda: o tap entrega
/// buffers mesmo calado. Quem para de entregar é a queda de verdade.
private final class ArrivalClock: Sendable {
  private let value = Mutex<TimeInterval>(0)
  func mark(_ now: TimeInterval) { value.withLock { $0 = now } }
  var last: TimeInterval { value.withLock { $0 } }
}

/// O áudio da reunião por **tap de processo do Core Audio**, com todos os processos de áudio do
/// app (por bundle ID) numa mistura estéreo, entregue como mono (decisão D5 provisória: método
/// padrão). Portado da Prova A; a referência de API é o AudioCap, de insidegui.
///
/// O que a Prova A mostrou e está tratado aqui:
/// - Quedas de 0,2 a 0,7 s vêm da fonte e se repetem em todos os métodos. O posicionador as vira
///   lacuna; esta fonte só recria o tap quando o fluxo para de vez (3 s sem buffers).
/// - Processos de áudio aparecem e somem com a chamada. A fonte reconstrói o tap quando o conjunto
///   muda, e espera o app aparecer se ele ainda não abriu áudio (a chamada ainda não tocou).
/// - Trocar a saída de som padrão pode derrubar o agregado: se o tap não voltar a entregar em
///   1,2 s, é recriado com o relógio da saída nova.
/// - Sem permissão de áudio do sistema o tap grava mudo, sem erro. Quem vigia isso é a checagem de
///   nível da `Session`, não esta fonte.
final class ProcessTapSource: AudioSource, @unchecked Sendable {
  private let app: SourceApp
  private let queue = DispatchQueue(label: "com.kauanbarateli.timbro.tap.control")
  private let ioQueue = DispatchQueue(
    label: "com.kauanbarateli.timbro.tap.io", qos: .userInteractive)

  // Tudo abaixo só é tocado na `queue`.
  private var sink: (any AudioSink)?
  private var clock: (any SessionClock)?
  private var tapID = AudioObjectID(kAudioObjectUnknown)
  private var aggregateID = AudioObjectID(kAudioObjectUnknown)
  private var procID: AudioDeviceIOProcID?
  private var currentObjects: [AudioObjectID] = []
  private var currentDescriptions: [String] = []
  private var outputName = "?"
  private var monitor: DispatchSourceTimer?
  private var outputListener: AudioObjectPropertyListenerBlock?
  private var stopped = true
  private var lastRebuild: TimeInterval = 0
  private var closedReported = false
  private var silentReported = false
  private let arrivals = ArrivalClock()

  init(app: SourceApp) {
    self.app = app
  }

  // MARK: Ciclo de vida

  func start(sink: any AudioSink, clock: any SessionClock) async throws {
    // O tap e o agregado levam centenas de milissegundos para subir: fora da thread principal.
    try await withCheckedThrowingContinuation {
      (continuation: CheckedContinuation<Void, any Error>) in
      queue.async {
        do {
          try self.begin(sink: sink, clock: clock)
          continuation.resume()
        } catch {
          continuation.resume(throwing: error)
        }
      }
    }
  }

  func stop() async {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
      queue.async {
        self.finish()
        continuation.resume()
      }
    }
  }

  private func begin(sink: any AudioSink, clock: any SessionClock) throws {
    self.sink = sink
    self.clock = clock
    stopped = false
    let processes = resolve()
    if processes.isEmpty {
      // O app ainda não abriu áudio. A gravação começa mesmo assim, e o tap sobe quando ele abrir.
      sink.report(
        SourceEvent(kind: "tap-waiting", detail: "\(app.name): nenhum processo de áudio ainda"))
    } else {
      do {
        try build(objects: processes.map(\.objectID))
      } catch {
        finish()
        throw error
      }
      currentDescriptions = describe(processes)
    }
    lastRebuild = clock.hostTime()
    startMonitoring()
  }

  private func finish() {
    stopped = true
    monitor?.cancel()
    monitor = nil
    if let outputListener {
      var address = CoreAudioHAL.address(kAudioHardwarePropertyDefaultOutputDevice)
      AudioObjectRemovePropertyListenerBlock(CoreAudioHAL.system, &address, queue, outputListener)
      self.outputListener = nil
    }
    teardown()
    sink = nil
  }

  // MARK: Processos

  private func resolve() -> [CoreAudioHAL.AudioProcess] {
    CoreAudioHAL.audioProcesses(ofApp: app.bundleID)
  }

  private func describe(_ processes: [CoreAudioHAL.AudioProcess]) -> [String] {
    processes.map {
      "PID \($0.pid) \($0.bundleID.isEmpty ? $0.executableName : $0.bundleID)"
    }
  }

  // MARK: Tap e agregado

  private func build(objects: [AudioObjectID]) throws {
    let description = CATapDescription(stereoMixdownOfProcesses: objects)
    description.uuid = UUID()
    description.name = "Timbro"
    description.muteBehavior = .unmuted
    description.isPrivate = true

    var tap = AudioObjectID(kAudioObjectUnknown)
    var status = AudioHardwareCreateProcessTap(description, &tap)
    guard status == noErr else {
      throw MeetingAudioError.hal(
        operation: "Criar o tap de áudio", status: status,
        hint: "Confira a permissão de áudio do sistema do Timbro.")
    }
    tapID = tap

    guard
      let format = CoreAudioHAL.read(
        tap, kAudioTapPropertyFormat, initial: AudioStreamBasicDescription()),
      format.mFormatID == kAudioFormatLinearPCM,
      format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
      format.mBitsPerChannel == 32
    else {
      teardown()
      throw MeetingAudioError.unsupportedFormat
    }

    let outputID = CoreAudioHAL.defaultOutputID
    guard let outputUID = CoreAudioHAL.deviceUID(outputID) else {
      teardown()
      throw MeetingAudioError.noOutputDevice
    }
    outputName = CoreAudioHAL.deviceName(outputID) ?? outputUID

    let aggregate: [String: Any] = [
      kAudioAggregateDeviceNameKey: "Timbro Tap",
      kAudioAggregateDeviceUIDKey: UUID().uuidString,
      kAudioAggregateDeviceMainSubDeviceKey: outputUID,
      kAudioAggregateDeviceIsPrivateKey: true,
      kAudioAggregateDeviceIsStackedKey: false,
      kAudioAggregateDeviceTapAutoStartKey: true,
      kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
      kAudioAggregateDeviceTapListKey: [
        [
          kAudioSubTapDriftCompensationKey: true,
          kAudioSubTapUIDKey: description.uuid.uuidString,
        ]
      ],
    ]
    var aggregateDevice = AudioObjectID(kAudioObjectUnknown)
    status = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateDevice)
    guard status == noErr else {
      teardown()
      throw MeetingAudioError.hal(
        operation: "Criar o dispositivo de captura", status: status, hint: nil)
    }
    aggregateID = aggregateDevice

    guard let sink, let clock else {
      teardown()
      return
    }
    let rate = format.mSampleRate
    let arrivals = arrivals
    var proc: AudioDeviceIOProcID?
    status = AudioDeviceCreateIOProcIDWithBlock(&proc, aggregateDevice, ioQueue) {
      _, inData, _, _, inTime in
      let time = inTime.pointee
      let host =
        time.mFlags.contains(.hostTimeValid)
        ? HostTime.seconds(fromMachTime: time.mHostTime) : clock.hostTime()
      let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inData))
      let mono = monoMix(list)
      guard !mono.isEmpty else { return }
      arrivals.mark(clock.hostTime())
      sink.deliver(AudioChunk(hostTime: host, sampleRate: rate, samples: mono))
    }
    guard status == noErr, let proc else {
      teardown()
      throw MeetingAudioError.hal(operation: "Abrir a entrada de áudio", status: status, hint: nil)
    }
    procID = proc
    status = AudioDeviceStart(aggregateDevice, proc)
    guard status == noErr else {
      teardown()
      throw MeetingAudioError.hal(operation: "Iniciar a captura", status: status, hint: nil)
    }
    currentObjects = objects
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

  /// Recria tap e dispositivo agregado: os processos mudaram, a saída mudou ou o fluxo parou.
  private func rebuild(objects: [AudioObjectID], reason: String) {
    guard !stopped, let clock else { return }
    let started = clock.hostTime()
    teardown()
    do {
      try build(objects: objects)
      lastRebuild = clock.hostTime()
      let millis = Int((lastRebuild - started) * 1000)
      sink?.report(SourceEvent(kind: "tap-rebuilt", detail: "\(reason) (levou \(millis) ms)"))
    } catch {
      lastRebuild = clock.hostTime()
      sink?.report(SourceEvent(kind: "tap-rebuild-failed", detail: "\(reason): \(error)"))
    }
  }

  // MARK: Vigilância

  private func startMonitoring() {
    var address = CoreAudioHAL.address(kAudioHardwarePropertyDefaultOutputDevice)
    let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
      guard let self else { return }
      self.queue.async { self.defaultOutputChanged() }
    }
    outputListener = listener
    AudioObjectAddPropertyListenerBlock(CoreAudioHAL.system, &address, queue, listener)

    let timer = DispatchSource.makeTimerSource(queue: queue)
    timer.schedule(deadline: .now() + 0.5, repeating: 0.5)
    timer.setEventHandler { [weak self] in self?.tick() }
    monitor = timer
    timer.resume()
  }

  private func defaultOutputChanged() {
    guard !stopped, let clock else { return }
    let changedAt = clock.hostTime()
    let newName = CoreAudioHAL.deviceName(CoreAudioHAL.defaultOutputID) ?? "?"
    sink?.report(
      SourceEvent(kind: "default-output-changed", detail: "\(outputName) → \(newName)"))
    // Dá um tempo para ver se o agregado continua entregando; se não, recria com o relógio novo.
    queue.asyncAfter(deadline: .now() + 1.2) { [weak self] in
      guard let self, !self.stopped, !self.currentObjects.isEmpty else { return }
      if self.arrivals.last < changedAt {
        self.rebuild(
          objects: self.currentObjects, reason: "saída de som mudou para \(newName) e o tap parou")
      }
    }
  }

  private func tick() {
    guard !stopped, let clock else { return }
    let now = clock.hostTime()
    let processes = resolve()
    let objects = processes.map(\.objectID).sorted()

    if processes.isEmpty {
      if !closedReported {
        closedReported = true
        sink?.report(
          SourceEvent(kind: "source-closed", detail: "\(app.name): nenhum processo de áudio agora"))
      }
    } else {
      closedReported = false
      // No máximo uma reconstrução por segundo: se o tap não sobe (permissão, saída), não gira.
      if objects != currentObjects.sorted(), now - lastRebuild >= 1 {
        let old = Set(currentDescriptions)
        let new = Set(describe(processes))
        let added = new.subtracting(old).sorted().joined(separator: ", ")
        let removed = old.subtracting(new).sorted().joined(separator: ", ")
        currentDescriptions = describe(processes)
        rebuild(
          objects: processes.map(\.objectID),
          reason:
            "processos de áudio mudaram (+ \(added.isEmpty ? "nada" : added); − \(removed.isEmpty ? "nada" : removed))"
        )
      }
    }

    // Vigia: 3 s sem buffers é queda. A primeira chegada ainda não aconteceu se `last` é 0.
    let last = arrivals.last
    if last > 0, now - last > 3 {
      if !silentReported {
        silentReported = true
        sink?.report(
          SourceEvent(
            kind: "source-no-buffers",
            detail: "\(app.name): sem buffers há \(String(format: "%.1f", now - last)) s"))
      }
      if now - lastRebuild > 5, !processes.isEmpty {
        rebuild(objects: processes.map(\.objectID), reason: "sem buffers há \(Int(now - last)) s")
      }
    } else if last > 0 {
      silentReported = false
    }
  }
}
