import CaptureCore
import CoreAudio
import Foundation

struct SourceEvent: Sendable {
    var kind: String
    var detail: String
}

/// Uma fonte de áudio da prova: entrega `AudioChunk` mono com horário de host.
protocol AudioSource: AnyObject, Sendable {
    /// Rótulo para o log ("tap-app org.mozilla.firefox").
    var label: String { get }
    /// Resolve processos, pede permissões e valida o que for preciso antes de a linha do tempo começar.
    func prepare() async throws
    func start(handler: @escaping @Sendable (AudioChunk) -> Void, onEvent: @escaping @Sendable (SourceEvent) -> Void) async throws
    func stop() async
    /// Detalhes do que está sendo capturado (PIDs, dispositivo), para o `linha-do-tempo.json`.
    var details: [String] { get }
}

struct HALError: Error, CustomStringConvertible {
    var operation: String
    var status: OSStatus
    var hint: String?
    var description: String {
        let code = fourCC(status)
        return "\(operation) falhou (OSStatus \(status)\(code.map { " '\($0)'" } ?? ""))" + (hint.map { ". \($0)" } ?? "")
    }
    private func fourCC(_ s: OSStatus) -> String? {
        let bytes = [UInt8((s >> 24) & 0xff), UInt8((s >> 16) & 0xff), UInt8((s >> 8) & 0xff), UInt8(s & 0xff)]
        return bytes.allSatisfy { $0 >= 32 && $0 < 127 } ? String(decoding: bytes, as: UTF8.self) : nil
    }
}

/// Mistura os canais de um `AudioBufferList` Float32 (intercalado ou não) em mono.
func monoMix(_ list: UnsafeMutableAudioBufferListPointer, frames: Int? = nil) -> [Float] {
    guard list.count > 0 else { return [] }
    let totalChannels = list.reduce(0) { $0 + Int($1.mNumberChannels) }
    guard totalChannels > 0 else { return [] }
    let first = list[0]
    let frameCount = frames ?? Int(first.mDataByteSize) / (MemoryLayout<Float>.size * max(1, Int(first.mNumberChannels)))
    guard frameCount > 0 else { return [] }
    var mono = [Float](repeating: 0, count: frameCount)
    for buffer in list {
        guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
        let channels = Int(buffer.mNumberChannels)
        let available = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * max(1, channels))
        let n = min(frameCount, available)
        for c in 0..<channels {
            for i in 0..<n { mono[i] += data[i * channels + c] }
        }
    }
    if totalChannels > 1 {
        let scale = 1 / Float(totalChannels)
        for i in 0..<frameCount { mono[i] *= scale }
    }
    return mono
}
