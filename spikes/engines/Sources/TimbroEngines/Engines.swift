import AVFoundation
import FluidAudio
import Foundation
import Speech
import WhisperKit

/// Um candidato de transcrição. Uma execução do executável usa um só, para o pico de memória ser dele.
protocol TranscriptionEngine {
    var name: String { get }
    var model: String { get }
    /// Pasta dos pesos, para medir o tamanho do modelo.
    var modelFolder: URL? { get }
    func load() async throws
    func transcribe(samples: [Float], audio: URL) async throws -> String
}

/// WhisperKit (Argmax). Modelos do repositório `argmaxinc/whisperkit-coreml`, baixados para `~/TimbroProvas/modelos/whisperkit`.
final class WhisperKitEngine: TranscriptionEngine {
    let name = "whisperkit"
    let model: String
    private var pipe: WhisperKit?
    var modelFolder: URL? { pipe?.modelFolder }

    init(model: String) { self.model = model }

    func load() async throws {
        let base = expand("~/TimbroProvas/modelos/whisperkit")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let config = WhisperKitConfig(
            model: model, downloadBase: base, verbose: false, logLevel: .error, prewarm: true, load: true, download: true)
        pipe = try await WhisperKit(config)
    }

    func transcribe(samples: [Float], audio: URL) async throws -> String {
        guard let pipe else { throw CLIError("WhisperKit não foi carregado") }
        let options = DecodingOptions(
            verbose: false, task: .transcribe, language: "pt", temperature: 0, skipSpecialTokens: true, withoutTimestamps: false,
            wordTimestamps: false)
        let results = try await pipe.transcribe(audioArray: samples, decodeOptions: options)
        return results.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Parakeet TDT 0.6B v3 (NVIDIA) convertido para Core ML pelo FluidAudio. `ultra` é a variante pós-treinada do mesmo modelo.
final class ParakeetEngine: TranscriptionEngine {
    let name = "parakeet"
    let model: String
    private let version: AsrModelVersion
    private var manager: AsrManager?
    var modelFolder: URL? { AsrModels.defaultCacheDirectory(for: version) }

    init(model: String) throws {
        self.model = model
        switch model {
        case "v3": version = .v3
        case "ultra": version = .ultra
        default: throw CLIError("modelo do parakeet desconhecido: \(model) (use v3 ou ultra)")
        }
    }

    func load() async throws {
        let models = try await AsrModels.downloadAndLoad(version: version)
        let m = AsrManager(config: .default)
        try await m.loadModels(models)
        manager = m
    }

    func transcribe(samples: [Float], audio: URL) async throws -> String {
        guard let manager else { throw CLIError("Parakeet não foi carregado") }
        var state = TdtDecoderState.make(decoderLayers: await manager.decoderLayerCount)
        let result = try await manager.transcribe(samples, decoderState: &state)
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// SpeechTranscriber da Apple (macOS 26). **Não roda sem `--confirmo-permissao`**: pode abrir o pedido de Reconhecimento de Fala.
final class AppleEngine: TranscriptionEngine {
    let name = "apple"
    let model = "speechtranscriber"
    /// Os modelos da Apple vivem no sistema, não numa pasta nossa.
    var modelFolder: URL? { nil }
    private var locale: Locale?

    func load() async throws {
        guard SpeechTranscriber.isAvailable else { throw CLIError("SpeechTranscriber indisponível neste Mac") }
        let supported = await SpeechTranscriber.supportedLocales
        guard let match = supported.first(where: { $0.identifier(.bcp47) == "pt-BR" }) else {
            throw CLIError("pt-BR não está nos idiomas aceitos pelo SpeechTranscriber")
        }
        let installed = await SpeechTranscriber.installedLocales
        guard installed.contains(where: { $0.identifier(.bcp47) == "pt-BR" }) else {
            throw CLIError("o modelo de pt-BR não está instalado (Ajustes › Geral › Idioma e Região)")
        }
        locale = match
    }

    func transcribe(samples: [Float], audio: URL) async throws -> String {
        guard let locale else { throw CLIError("SpeechTranscriber não foi carregado") }
        let file = try AVAudioFile(forReading: audio)
        let transcriber = SpeechTranscriber(
            locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [])
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        async let collected: String = {
            var parts: [String] = []
            for try await result in transcriber.results {
                parts.append(String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines))
            }
            return parts.filter { !$0.isEmpty }.joined(separator: " ")
        }()
        _ = try await analyzer.analyzeSequence(from: file)
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        return try await collected
    }
}
