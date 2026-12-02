import AVFoundation
import Foundation

public enum AudioFileReader {
    public struct Info: Equatable, Sendable {
        public var frames: Int64
        public var sampleRate: Double
        public var channels: Int
        public var bitsPerChannel: Int
        public var durationSeconds: Double { sampleRate > 0 ? Double(frames) / sampleRate : 0 }
    }

    public static func info(url: URL) throws -> Info {
        let file = try AVAudioFile(forReading: url)
        let asbd = file.fileFormat.streamDescription.pointee
        return Info(frames: file.length, sampleRate: file.fileFormat.sampleRate,
                    channels: Int(file.fileFormat.channelCount), bitsPerChannel: Int(asbd.mBitsPerChannel))
    }

    /// Lê o arquivo inteiro como Float mono (média dos canais).
    public static func readMono(url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let channels = Int(format.channelCount)
        var out: [Float] = []
        out.reserveCapacity(Int(file.length))
        let chunk: AVAudioFrameCount = 65_536
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { return [] }
        while file.framePosition < file.length {
            let wanted = AVAudioFrameCount(min(Int64(chunk), file.length - file.framePosition))
            try file.read(into: buffer, frameCount: wanted)
            let n = Int(buffer.frameLength)
            if n == 0 { break }
            guard let data = buffer.floatChannelData else { break }
            if channels == 1 {
                out.append(contentsOf: UnsafeBufferPointer(start: data[0], count: n))
            } else {
                for i in 0..<n {
                    var sum: Float = 0
                    for c in 0..<channels { sum += data[c][i] }
                    out.append(sum / Float(channels))
                }
            }
        }
        return out
    }
}
