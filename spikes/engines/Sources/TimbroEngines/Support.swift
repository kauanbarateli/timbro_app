import AVFoundation
import Darwin
import Foundation

/// Lê a faixa como mono Float de 16 kHz (as faixas das provas já são CAF 16 kHz mono).
func loadSamples(_ url: URL) throws -> [Float] {
    let file = try AVAudioFile(forReading: url)
    let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!
    guard let converter = AVAudioConverter(from: file.processingFormat, to: target) else { throw CLIError("sem conversor de áudio") }
    let inBuffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: inBuffer)
    let ratio = target.sampleRate / file.processingFormat.sampleRate
    let outCapacity = AVAudioFrameCount(Double(inBuffer.frameLength) * ratio) + 1024
    let outBuffer = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: outCapacity)!
    var consumed = false
    var error: NSError?
    converter.convert(to: outBuffer, error: &error) { _, status in
        if consumed { status.pointee = .endOfStream; return nil }
        consumed = true; status.pointee = .haveData; return inBuffer
    }
    if let error { throw error }
    return Array(UnsafeBufferPointer(start: outBuffer.floatChannelData![0], count: Int(outBuffer.frameLength)))
}

/// Memória em uso no sistema inteiro, como o Monitor de Atividade soma: memória de apps (interna menos purgável) + fixa + comprimida.
/// O Core ML carrega parte do modelo fora do processo (no serviço do Neural Engine), e essa parte não aparece no `phys_footprint`.
func systemMemoryUsedBytes() -> UInt64 {
    var stats = vm_statistics64_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
    let result = withUnsafeMutablePointer(to: &stats) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
    }
    guard result == KERN_SUCCESS else { return 0 }
    let app = UInt64(stats.internal_page_count) - UInt64(stats.purgeable_count)
    return (app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * UInt64(vm_kernel_page_size)
}

/// Amostra a cada 50 ms: pico de `phys_footprint` do processo (o que o Monitor de Atividade chama de Memória),
/// pico do conjunto residente e variação máxima da memória em uso no sistema desde o início.
final class MemorySampler: @unchecked Sendable {
    private let queue = DispatchQueue(label: "memory-sampler")
    private var timer: DispatchSourceTimer?
    private var peak: UInt64 = 0
    private var systemBaseline: UInt64 = 0
    private var systemPeak: UInt64 = 0

    static func footprintBytes() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? info.phys_footprint : 0
    }

    func start() {
        systemBaseline = systemMemoryUsedBytes()
        systemPeak = systemBaseline
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: .milliseconds(50))
        t.setEventHandler { [weak self] in
            guard let self else { return }
            self.peak = max(self.peak, MemorySampler.footprintBytes())
            self.systemPeak = max(self.systemPeak, systemMemoryUsedBytes())
        }
        t.resume()
        timer = t
    }

    func stop() -> (footprintMB: Double, residentMB: Double, systemDeltaMB: Double) {
        timer?.cancel()
        let (foot, sys) = queue.sync { (max(peak, MemorySampler.footprintBytes()), max(systemPeak, systemMemoryUsedBytes())) }
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let delta = sys > systemBaseline ? sys - systemBaseline : 0
        // ru_maxrss vem em bytes no macOS.
        return (Double(foot) / 1_048_576, Double(usage.ru_maxrss) / 1_048_576, Double(delta) / 1_048_576)
    }
}

func folderSizeMB(_ url: URL?) -> Double {
    guard let url else { return 0 }
    let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isRegularFileKey]
    guard let en = FileManager.default.enumerator(at: url.resolvingSymlinksInPath(), includingPropertiesForKeys: keys) else { return 0 }
    var total = 0
    for case let f as URL in en {
        guard let v = try? f.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
        total += v.totalFileAllocatedSize ?? 0
    }
    return Double(total) / 1_048_576
}

func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }
func audioDuration(_ url: URL) throws -> Double {
    let f = try AVAudioFile(forReading: url)
    return Double(f.length) / f.processingFormat.sampleRate
}
func mb(_ v: Double) -> String { String(format: "%.0f MB", v) }
