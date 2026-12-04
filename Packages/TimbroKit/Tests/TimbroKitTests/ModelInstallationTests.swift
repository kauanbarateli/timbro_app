import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// O disco do teste: o instalador falso o liga, como o download de verdade faz.
private final class InstalledFlag: Sendable {
  private let installed = Mutex(false)
  var isInstalled: Bool { installed.withLock { $0 } }
  func set(_ value: Bool) { installed.withLock { $0 = value } }
}

private struct DownloadError: Error {}

/// Um instalador que espera o teste soltar, para dar tempo de olhar o estado "baixando".
private final class Gate: Sendable {
  private let continuation = Mutex<CheckedContinuation<Void, Never>?>(nil)
  private let opened = Mutex(false)

  func wait() async {
    await withCheckedContinuation { continuation in
      let alreadyOpen = opened.withLock { $0 }
      if alreadyOpen {
        continuation.resume()
      } else {
        self.continuation.withLock { $0 = continuation }
      }
    }
  }

  func open() {
    opened.withLock { $0 = true }
    continuation.withLock { $0 }?.resume()
  }
}

@MainActor
@Suite("Modelo que só baixa por ação explícita")
struct ModelInstallationTests {
  @Test("com o modelo no disco, nasce instalado e pronto")
  func startsInstalled() {
    let disk = InstalledFlag()
    disk.set(true)
    let model = ModelInstallation(isInstalled: { disk.isInstalled }, installer: { _ in })
    #expect(model.state == .installed)
    #expect(model.isReady)
  }

  @Test("sem o modelo, nasce faltando e não pronto: nada é baixado sozinho")
  func startsMissing() {
    let disk = InstalledFlag()
    let downloads = Mutex(0)
    let model = ModelInstallation(
      isInstalled: { disk.isInstalled },
      installer: { _ in downloads.withLock { $0 += 1 } })
    #expect(model.state == .missing)
    #expect(!model.isReady)
    model.refresh()
    #expect(downloads.withLock { $0 } == 0)
  }

  @Test("Baixar leva o progresso real, sem recuar, e termina instalado")
  func installReportsProgress() async throws {
    let disk = InstalledFlag()
    let gate = Gate()
    let model = ModelInstallation(
      isInstalled: { disk.isInstalled },
      installer: { progress in
        progress(0.2)
        progress(0.6)
        progress(0.4)
        await gate.wait()
        disk.set(true)
        progress(1)
      })

    let task = try #require(model.install())
    #expect(model.state == .installing(progress: 0))
    await waitUntil { model.state == .installing(progress: 0.6) }
    #expect(model.state == .installing(progress: 0.6))
    gate.open()
    await task.value
    #expect(model.state == .installed)
    #expect(model.isReady)
  }

  @Test("clicar de novo durante o download não começa outro, e instalado não baixa de novo")
  func noDoubleStart() async throws {
    let disk = InstalledFlag()
    let gate = Gate()
    let downloads = Mutex(0)
    let model = ModelInstallation(
      isInstalled: { disk.isInstalled },
      installer: { _ in
        downloads.withLock { $0 += 1 }
        await gate.wait()
        disk.set(true)
      })

    let first = try #require(model.install())
    #expect(model.install() == nil)
    gate.open()
    await first.value
    #expect(model.install() == nil)
    #expect(downloads.withLock { $0 } == 1)
  }

  @Test("a falha vira uma mensagem, deixa tentar de novo, e a segunda tentativa funciona")
  func failureThenRetry() async throws {
    let disk = InstalledFlag()
    let attempts = Mutex(0)
    let model = ModelInstallation(
      isInstalled: { disk.isInstalled },
      installer: { _ in
        let attempt = attempts.withLock {
          $0 += 1
          return $0
        }
        if attempt == 1 { throw DownloadError() }
        disk.set(true)
      })

    await model.install()?.value
    guard case .failed(let message) = model.state else {
      Issue.record("esperava falha, veio \(model.state)")
      return
    }
    #expect(message.contains("tente de novo"))
    #expect(!model.isReady)

    await model.install()?.value
    #expect(model.state == .installed)
    #expect(attempts.withLock { $0 } == 2)
  }

  @Test("um download que termina sem os arquivos não vale como instalado")
  func incompleteDownload() async {
    let disk = InstalledFlag()
    let model = ModelInstallation(isInstalled: { disk.isInstalled }, installer: { _ in })
    await model.install()?.value
    guard case .failed = model.state else {
      Issue.record("esperava falha, veio \(model.state)")
      return
    }
    #expect(!model.isReady)
  }

  @Test(
    "conferir o disco de novo vê o modelo que sumiu ou que apareceu, e não interrompe o download")
  func refresh() async throws {
    let disk = InstalledFlag()
    disk.set(true)
    let gate = Gate()
    let model = ModelInstallation(
      isInstalled: { disk.isInstalled },
      installer: { _ in
        await gate.wait()
        disk.set(true)
      })
    #expect(model.isReady)

    disk.set(false)
    model.refresh()
    #expect(model.state == .missing)

    let task = try #require(model.install())
    model.refresh()
    #expect(model.state == .installing(progress: 0))
    gate.open()
    await task.value

    disk.set(false)
    model.refresh()
    #expect(model.state == .missing)
    disk.set(true)
    model.refresh()
    #expect(model.isReady)
  }

  @Test("com o modelo anterior no disco, falta o novo mas o motor continua utilizável")
  func previousModelStaysUsable() async throws {
    let disk = InstalledFlag()
    let previous = InstalledFlag()
    previous.set(true)
    let attempts = Mutex(0)
    let model = ModelInstallation(
      isInstalled: { disk.isInstalled },
      installer: { _ in
        let attempt = attempts.withLock {
          $0 += 1
          return $0
        }
        if attempt == 1 { throw DownloadError() }
        disk.set(true)
        previous.set(false)
      },
      hasPrevious: { previous.isInstalled })
    #expect(model.state == .missing)
    #expect(model.usesPrevious)
    #expect(model.isReady)

    // O download que falha não tira o modelo anterior de uso.
    await model.install()?.value
    guard case .failed = model.state else {
      Issue.record("esperava falha, veio \(model.state)")
      return
    }
    #expect(model.usesPrevious && model.isReady)

    await model.install()?.value
    #expect(model.state == .installed)
    #expect(!model.usesPrevious && model.isReady)
  }

  @Test("conferir o disco e terminar o download deixam o dono arrumar a pasta")
  func housekeeping() async {
    let disk = InstalledFlag()
    let runs = Mutex(0)
    let model = ModelInstallation(
      isInstalled: { disk.isInstalled }, installer: { _ in disk.set(true) },
      housekeeping: { runs.withLock { $0 += 1 } })

    model.refresh()
    #expect(runs.withLock { $0 } == 1)
    await model.install()?.value
    #expect(runs.withLock { $0 } == 2)
  }

  @Test("o Parakeet de verdade oferece o Ultra enquanto o v3 segue em uso, e o baixa no clique")
  func parakeetMigration() async throws {
    let disk = try FakeParakeetRepositories()
    defer { disk.cleanUp() }
    try disk.put(.v3)
    let model = ModelInstallation.parakeet(models: disk.models)
    #expect(model.state == .missing)
    #expect(model.usesPrevious && model.isReady)

    await model.install()?.value

    #expect(model.state == .installed)
    #expect(!model.usesPrevious && model.isReady)
    #expect(!disk.has(.v3))
  }

  @Test("sem v3 nem Ultra, o Parakeet falta e não é utilizável, como antes")
  func parakeetMissing() throws {
    let disk = try FakeParakeetRepositories()
    defer { disk.cleanUp() }
    let model = ModelInstallation.parakeet(models: disk.models)
    #expect(model.state == .missing)
    #expect(!model.usesPrevious && !model.isReady)
  }
}
