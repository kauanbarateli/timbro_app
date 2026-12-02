import Darwin
import Foundation

public enum CAFError: Error, CustomStringConvertible {
    case posix(String, Int32)
    public var description: String {
        switch self {
        case .posix(let op, let code): return "\(op): \(String(cString: strerror(code)))"
        }
    }
}

/// Escreve um CAF PCM 16 bits, mono, little endian, escrevendo direto no arquivo a cada `append`.
///
/// O bloco `data` começa com tamanho -1 ("até o fim do arquivo", previsto pela especificação do CAF)
/// e só recebe o tamanho final em `close()`. Se o processo cair no meio, o arquivo continua legível.
public final class CAFWriter {
    public let url: URL
    public let sampleRate: Double
    public private(set) var framesWritten: Int64 = 0
    private var fd: Int32
    private var closed = false

    private static let dataChunkSizeOffset: off_t = 8 + (12 + 32) + 4   // cabeçalho + 'desc' + tipo 'data'

    public init(url: URL, sampleRate: Double = 16_000) throws {
        self.url = url
        self.sampleRate = sampleRate
        fd = open(url.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        guard fd >= 0 else { throw CAFError.posix("open", errno) }
        var header = Data()
        header.append(contentsOf: Array("caff".utf8))
        header.append(be: UInt16(1))                  // versão
        header.append(be: UInt16(0))                  // flags
        header.append(contentsOf: Array("desc".utf8))
        header.append(be: Int64(32))
        header.append(be: sampleRate.bitPattern)
        header.append(contentsOf: Array("lpcm".utf8))
        header.append(be: UInt32(2))                  // kCAFLinearPCMFormatFlagIsLittleEndian
        header.append(be: UInt32(2))                  // bytes por pacote
        header.append(be: UInt32(1))                  // quadros por pacote
        header.append(be: UInt32(1))                  // canais
        header.append(be: UInt32(16))                 // bits por canal
        header.append(contentsOf: Array("data".utf8))
        header.append(be: Int64(-1))                  // tamanho desconhecido até fechar
        header.append(be: UInt32(0))                  // contagem de edições
        try writeAll(header)
    }

    deinit { if !closed { _ = Darwin.close(fd) } }

    public func append(_ samples: [Float]) throws {
        guard !samples.isEmpty else { return }
        var bytes = [UInt8](repeating: 0, count: samples.count * 2)
        for (i, s) in samples.enumerated() {
            let v = Int16((max(-1, min(1, s)) * 32_767).rounded())
            bytes[2 * i] = UInt8(truncatingIfNeeded: v)
            bytes[2 * i + 1] = UInt8(truncatingIfNeeded: v >> 8)
        }
        try writeAll(bytes)
        framesWritten += Int64(samples.count)
    }

    public func appendSilence(frames: Int) throws {
        var remaining = frames
        let zeros = [UInt8](repeating: 0, count: 2 * 16_384)
        while remaining > 0 {
            let n = min(remaining, 16_384)
            try writeAll(Array(zeros[0 ..< 2 * n]))
            remaining -= n
        }
        framesWritten += Int64(frames)
    }

    /// Corta a faixa para `frames` quadros (usado no fim, quando o último buffer passou da linha do tempo).
    public func truncate(toFrames frames: Int64) throws {
        guard frames >= 0, frames < framesWritten else { return }
        let size = off_t(Self.dataChunkSizeOffset + 8 + 4) + off_t(frames * 2)
        guard ftruncate(fd, size) == 0 else { throw CAFError.posix("ftruncate", errno) }
        lseek(fd, size, SEEK_SET)
        framesWritten = frames
    }

    /// Grava o tamanho final do bloco de dados e fecha o arquivo.
    public func close() throws {
        guard !closed else { return }
        closed = true
        var size = (Int64(4) + framesWritten * 2).bigEndian
        let written = withUnsafeBytes(of: &size) { pwrite(fd, $0.baseAddress, 8, Self.dataChunkSizeOffset) }
        let closeResult = Darwin.close(fd)
        if written != 8 { throw CAFError.posix("pwrite", errno) }
        if closeResult != 0 { throw CAFError.posix("close", errno) }
    }

    private func writeAll(_ data: Data) throws {
        try data.withUnsafeBytes { try writeAll($0) }
    }

    private func writeAll(_ bytes: [UInt8]) throws {
        try bytes.withUnsafeBytes { try writeAll($0) }
    }

    private func writeAll(_ raw: UnsafeRawBufferPointer) throws {
        var offset = 0
        while offset < raw.count {
            let n = Darwin.write(fd, raw.baseAddress! + offset, raw.count - offset)
            if n < 0 {
                if errno == EINTR { continue }
                throw CAFError.posix("write", errno)
            }
            offset += n
        }
    }
}

private extension Data {
    mutating func append<T: FixedWidthInteger>(be value: T) {
        Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) }
    }
}
