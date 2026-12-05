import Foundation
import TimbroKit

/// `Timbro --baixar-modelos-de-preparo`: a ação explícita que baixa os pesos dos preparos da cópia
/// que vai ao motor (o detector de voz do ticket 39) para a pasta `Modelos` do app e encerra sem
/// abrir a interface. Sem eles, o passo fica de fora; o processamento nunca baixa nada. Não há botão
/// em Configurações: `make modelos-preparo` roda isto.
enum PreparationModelsCommand {
  static let flag = "--baixar-modelos-de-preparo"

  static func runAndExit() -> Never {
    let models = PreparationModels()
    Task {
      do {
        print(
          "Baixando o detector de voz (\(PreparationModels.voiceDetectorDownloadBytes / 1_000) KB)…"
        )
        try await models.installVoiceDetector()
        print("Pronto. Os pesos ficam em \(models.directory.path(percentEncoded: false))")
        exit(0)
      } catch {
        FileHandle.standardError.write(
          Data("O download falhou: \(error.localizedDescription)\n".utf8))
        exit(1)
      }
    }
    dispatchMain()
  }
}
