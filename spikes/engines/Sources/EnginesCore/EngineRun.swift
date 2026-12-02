import Foundation

/// Resultado de uma execução de motor, gravado em JSON ao lado do texto.
public struct EngineRun: Codable, Sendable {
    public var engine: String
    public var model: String
    public var audio: String
    public var audioSeconds: Double
    public var loadSeconds: Double
    public var transcribeSeconds: Double
    /// Tempo da primeira passada, que inclui a compilação do Core ML quando o modelo é novo. Nil se houve só uma passada.
    public var firstPassSeconds: Double?
    /// Tempo de processamento dividido pela duração do áudio, com o modelo já carregado.
    public var realTimeFactor: Double { audioSeconds > 0 ? transcribeSeconds / audioSeconds : 0 }
    public var peakFootprintMB: Double
    public var peakResidentMB: Double
    /// Maior aumento da memória em uso no sistema durante a execução (inclui o que o Core ML carrega fora do processo).
    /// Nil nos resultados de antes de essa medida existir. Soma o ruído de outros apps abertos.
    public var peakSystemDeltaMB: Double?
    public var modelSizeMB: Double
    public var text: String

    public init(engine: String, model: String, audio: String, audioSeconds: Double, loadSeconds: Double, transcribeSeconds: Double,
                firstPassSeconds: Double? = nil, peakFootprintMB: Double, peakResidentMB: Double, peakSystemDeltaMB: Double? = nil, modelSizeMB: Double, text: String) {
        self.engine = engine; self.model = model; self.audio = audio; self.audioSeconds = audioSeconds
        self.loadSeconds = loadSeconds; self.transcribeSeconds = transcribeSeconds; self.firstPassSeconds = firstPassSeconds
        self.peakFootprintMB = peakFootprintMB; self.peakResidentMB = peakResidentMB; self.peakSystemDeltaMB = peakSystemDeltaMB; self.modelSizeMB = modelSizeMB; self.text = text
    }
}
