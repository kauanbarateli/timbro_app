import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// Os pesos do Parakeet no disco (ticket 31): o Ultra, com o modelo CTC dos termos, é o que se
/// baixa; o v3 de quem já o tinha segue em uso até o Ultra carregar.
@Suite("Pesos do Parakeet: Ultra, v3 e a migração")
struct ParakeetModelsTests {
  private let disk: FakeParakeetRepositories

  init() throws {
    disk = try FakeParakeetRepositories()
  }

  private var models: ParakeetModels { disk.models }

  @Test("sem nada no disco não há modelo, e uma gravação nova esperaria o Ultra")
  func nothingInstalled() {
    defer { disk.cleanUp() }
    #expect(models.currentVersion == nil)
    #expect(!models.isInstalled)
    #expect(models.versionForNewRecording == .ultra)
  }

  @Test("com só o v3, o v3 é o modelo em uso")
  func onlyV3() throws {
    defer { disk.cleanUp() }
    try disk.put(.v3)
    #expect(models.currentVersion == .v3)
    #expect(models.isInstalled)
    #expect(models.versionForNewRecording == .v3)
  }

  @Test("o Ultra sem o modelo CTC não vale como instalado: o mesmo botão baixa os dois")
  func ultraNeedsTheVocabularyModel() throws {
    defer { disk.cleanUp() }
    try disk.put(.ultra)
    #expect(models.currentVersion == nil)
    try disk.put(.vocabulary)
    #expect(models.currentVersion == .ultra)
  }

  @Test("baixar traz o Ultra e o CTC, confere que carregam e apaga a pasta do v3")
  func installReplacesV3() async throws {
    defer { disk.cleanUp() }
    try disk.put(.v3)
    let fractions = Mutex<[Double]>([])

    try await models.install { fraction in fractions.withLock { $0.append(fraction) } }

    #expect(disk.downloads == [.ultra, .vocabulary])
    #expect(disk.loads == 1)
    #expect(models.currentVersion == .ultra)
    #expect(!disk.has(.v3))
    let reported = fractions.withLock { $0 }
    #expect(reported == reported.sorted())
    #expect(reported.last == 1)
  }

  @Test("o que já está no disco não é baixado de novo")
  func installFetchesOnlyWhatIsMissing() async throws {
    defer { disk.cleanUp() }
    try disk.put(.ultra)

    try await models.install()

    #expect(disk.downloads == [.vocabulary])
    #expect(models.currentVersion == .ultra)
  }

  @Test("o download que falha deixa o v3 em uso e a pasta dele no lugar")
  func failedDownloadKeepsV3() async throws {
    defer { disk.cleanUp() }
    try disk.put(.v3)
    disk.failsDownload = true

    await #expect(throws: TranscriptionError.self) { try await models.install() }

    #expect(models.currentVersion == .v3)
    #expect(disk.has(.v3))
  }

  @Test("o Ultra que baixa mas não carrega não toma o lugar do v3")
  func unloadableUltraKeepsV3() async throws {
    defer { disk.cleanUp() }
    try disk.put(.v3)
    disk.failsLoad = true

    await #expect(throws: TranscriptionError.self) { try await models.install() }

    #expect(models.currentVersion == .v3)
    #expect(disk.has(.v3))

    // Clicar de novo, com a carga consertada, não baixa outra vez e troca o modelo.
    disk.failsLoad = false
    try await models.install()
    #expect(disk.downloads == [.ultra, .vocabulary])
    #expect(models.currentVersion == .ultra)
    #expect(!disk.has(.v3))
  }

  @Test(
    "uma gravação que começou com o v3 e ainda não virou texto segura a pasta do v3",
    arguments: ["recording", "paused", "processing"])
  func pendingV3SessionKeepsTheFolder(state: String) async throws {
    defer { disk.cleanUp() }
    try disk.put(.v3)
    let session = try disk.putSession(state: state, engine: .parakeet, model: .v3)

    try await models.install()

    #expect(disk.has(.v3))
    #expect(models.currentVersion == .ultra)

    // Salva ou descartada a sessão, a próxima conferência apaga a pasta.
    try FileManager.default.removeItem(at: session)
    models.removeV3IfUnused()
    #expect(!disk.has(.v3))
  }

  @Test(
    "uma sessão que falhou, e pode tentar de novo, também segura o v3",
    arguments: ["transcription", "export"])
  func failedV3SessionKeepsTheFolder(failure: String) async throws {
    defer { disk.cleanUp() }
    try disk.put(.v3)
    try disk.putSession(state: "failed", engine: .parakeet, model: .v3, failure: failure)

    try await models.install()

    #expect(disk.has(.v3))
  }

  @Test("um manifesto de antes deste ticket, sem o campo, é uma gravação com o v3")
  func oldManifestCountsAsV3() async throws {
    defer { disk.cleanUp() }
    try disk.put(.v3)
    try disk.putSession(state: "recording", engine: .parakeet, model: nil)

    try await models.install()

    #expect(disk.has(.v3))
  }

  @Test("sessões salvas, da Apple ou já no Ultra não seguram o v3")
  func otherSessionsDoNotKeepV3() async throws {
    defer { disk.cleanUp() }
    try disk.put(.v3)
    try disk.putSession(state: "saved", engine: .parakeet, model: .v3)
    try disk.putSession(state: "kept", engine: .parakeet, model: .v3)
    try disk.putSession(state: "recording", engine: .apple, model: nil)
    try disk.putSession(state: "recording", engine: .parakeet, model: .ultra)

    try await models.install()

    #expect(!disk.has(.v3))
  }

  @Test("sem o Ultra carregado, a pasta do v3 nunca sai")
  func v3SurvivesWithoutUltra() throws {
    defer { disk.cleanUp() }
    try disk.put(.v3)
    models.removeV3IfUnused()
    #expect(disk.has(.v3))
    // Ultra no disco que ninguém conferiu (o app caiu entre o download e a carga).
    try disk.put(.ultra)
    try disk.put(.vocabulary)
    models.removeV3IfUnused()
    #expect(disk.has(.v3))
    #expect(models.currentVersion == .v3)
  }

  // MARK: O modelo de uma faixa

  @Test("a faixa de uma sessão usa o modelo congelado no manifesto dela")
  func trackUsesTheFrozenModel() async throws {
    defer { disk.cleanUp() }
    try disk.put(.v3)
    let old = try disk.putSession(state: "recording", engine: .parakeet, model: .v3)
    let legacy = try disk.putSession(state: "recording", engine: .parakeet, model: nil)
    try await models.install()
    let new = try disk.putSession(state: "recording", engine: .parakeet, model: .ultra)

    #expect(models.version(forTrack: old.appending(path: "microfone.caf")) == .v3)
    #expect(models.version(forTrack: legacy.appending(path: "microfone-restante.caf")) == .v3)
    #expect(models.version(forTrack: new.appending(path: "reuniao.caf")) == .ultra)
  }

  @Test("o modelo congelado que sumiu é um modelo que falta, não vira outro em silêncio")
  func missingFrozenModel() throws {
    defer { disk.cleanUp() }
    try disk.put(.ultra)
    try disk.put(.vocabulary)
    let old = try disk.putSession(state: "recording", engine: .parakeet, model: .v3)

    #expect(models.version(forTrack: old.appending(path: "microfone.caf")) == nil)
  }

  @Test("uma faixa solta, sem manifesto, usa o modelo em uso")
  func looseTrack() throws {
    defer { disk.cleanUp() }
    try disk.put(.v3)
    #expect(models.version(forTrack: disk.root.appending(path: "faixa.caf")) == .v3)
  }

  @Test("o tamanho do botão é a soma dos arquivos dos dois repositórios")
  func downloadSize() {
    defer { disk.cleanUp() }
    // Leitura da API de arquivos do Hugging Face em 4/12/2026 (docs/evidencias/31).
    #expect(ParakeetModels.ultraDownloadBytes == 632_314_500)
    #expect(ParakeetModels.vocabularyDownloadBytes == 102_803_869)
    #expect(ParakeetModels.downloadMegabytes == 735)
  }
}
