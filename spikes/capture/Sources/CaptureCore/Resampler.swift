import AVFoundation
import Foundation

/// Converte áudio mono Float32 de qualquer taxa para a taxa da faixa (16 kHz), mantendo o estado do
/// conversor entre chamadas. Se a taxa de entrada mudar (troca de dispositivo), o conversor é recriado.
public final class MonoResampler {
    public let targetRate: Double
    private var converter: AVAudioConverter?
    private var currentInputRate: Double = 0

    public init(targetRate: Double = 16_000) { self.targetRate = targetRate }

    public enum ResampleError: Error { case cannotCreateConverter(Double), conversionFailed(String) }

    public func convert(_ input: [Float], inputRate: Double) throws -> [Float] {
        guard !input.isEmpty else { return [] }
        if inputRate == targetRate { return input }
        if converter == nil || currentInputRate != inputRate {
            guard let inFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: inputRate, channels: 1, interleaved: false),
                  let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: targetRate, channels: 1, interleaved: false),
                  let c = AVAudioConverter(from: inFormat, to: outFormat)
            else { throw ResampleError.cannotCreateConverter(inputRate) }
            c.sampleRateConverterQuality = .max
            converter = c
            currentInputRate = inputRate
        }
        guard let converter else { throw ResampleError.cannotCreateConverter(inputRate) }
        let inFormat = converter.inputFormat
        let outFormat = converter.outputFormat
        guard let inBuffer = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: AVAudioFrameCount(input.count)) else {
            throw ResampleError.conversionFailed("buffer de entrada")
        }
        inBuffer.frameLength = AVAudioFrameCount(input.count)
        input.withUnsafeBufferPointer { src in
            inBuffer.floatChannelData![0].update(from: src.baseAddress!, count: input.count)
        }
        let capacity = AVAudioFrameCount((Double(input.count) * targetRate / inputRate).rounded(.up)) + 256
        guard let outBuffer = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: capacity) else {
            throw ResampleError.conversionFailed("buffer de saída")
        }
        // O bloco de entrada é chamado de forma síncrona; a caixa evita capturar `var` num fechamento Sendable.
        nonisolated(unsafe) var supplied = false
        nonisolated(unsafe) let sourceBuffer = inBuffer
        var error: NSError?
        let status = converter.convert(to: outBuffer, error: &error) { _, outStatus in
            if supplied { outStatus.pointee = .noDataNow; return nil }
            supplied = true
            outStatus.pointee = .haveData
            return sourceBuffer
        }
        if status == .error { throw ResampleError.conversionFailed(error?.localizedDescription ?? "erro desconhecido") }
        let n = Int(outBuffer.frameLength)
        return Array(UnsafeBufferPointer(start: outBuffer.floatChannelData![0], count: n))
    }
}
