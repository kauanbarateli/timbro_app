import CoreGraphics
import Foundation
import Testing

@testable import TimbroKit

/// Telas em coordenadas globais do AppKit (origem embaixo à esquerda). O monitor principal fica
/// em (0, 0), e o segundo à direita dele.
private let main = CGRect(x: 0, y: 0, width: 1440, height: 875)
private let right = CGRect(x: 1440, y: 100, width: 1920, height: 1080)
private let iconSize = CGSize(width: 56, height: 56)

@Suite("Posição do ícone flutuante")
struct IconPlacementTests {
  @Test("sem posição salva, o ícone nasce no canto superior direito do monitor principal")
  func defaultsToTopRightOfMainScreen() {
    let origin = IconPlacement.resolve(
      saved: nil, iconSize: iconSize, screens: [main, right], margin: 24)

    #expect(origin == CGPoint(x: 1440 - 56 - 24, y: 875 - 56 - 24))
  }

  @Test("posição salva dentro de um monitor é mantida")
  func keepsSavedPositionWhenVisible() {
    let saved = CGPoint(x: 300, y: 400)

    let origin = IconPlacement.resolve(
      saved: saved, iconSize: iconSize, screens: [main, right], margin: 24)

    #expect(origin == saved)
  }

  @Test("posição salva no segundo monitor é mantida")
  func keepsSavedPositionOnSecondaryScreen() {
    let saved = CGPoint(x: 2000, y: 500)

    let origin = IconPlacement.resolve(
      saved: saved, iconSize: iconSize, screens: [main, right], margin: 24)

    #expect(origin == saved)
  }

  @Test(
    "ícone parcialmente fora do monitor volta para dentro da área visível",
    arguments: [
      (CGPoint(x: 1420, y: 400), CGPoint(x: 1440 - 56, y: 400)),  // vazando à direita
      (CGPoint(x: -30, y: 400), CGPoint(x: 0, y: 400)),  // vazando à esquerda
      (CGPoint(x: 300, y: 860), CGPoint(x: 300, y: 875 - 56)),  // vazando por cima
      (CGPoint(x: 300, y: -20), CGPoint(x: 300, y: 0)),  // vazando por baixo
    ])
  func clampsPartiallyOffscreenIcon(saved: CGPoint, expected: CGPoint) {
    let origin = IconPlacement.resolve(
      saved: saved, iconSize: iconSize, screens: [main], margin: 24)

    #expect(origin == expected)
  }

  @Test("monitor desconectado: posição salva fora de qualquer tela cai no padrão")
  func fallsBackWhenSavedScreenIsGone() {
    let saved = CGPoint(x: 2000, y: 500)  // estava no segundo monitor

    let origin = IconPlacement.resolve(
      saved: saved, iconSize: iconSize, screens: [main], margin: 24)

    #expect(origin == CGPoint(x: 1440 - 56 - 24, y: 875 - 56 - 24))
  }

  @Test("sem nenhuma tela informada, devolve a posição salva ou a origem")
  func withoutScreensReturnsSavedOrZero() {
    #expect(
      IconPlacement.resolve(saved: CGPoint(x: 5, y: 6), iconSize: iconSize, screens: [], margin: 24)
        == CGPoint(x: 5, y: 6))
    #expect(
      IconPlacement.resolve(saved: nil, iconSize: iconSize, screens: [], margin: 24) == .zero)
  }
}

@Suite("Persistência da posição do ícone")
struct PlacementStoreTests {
  /// Cada teste usa um domínio de preferências próprio, apagado no fim.
  private func makeStore() -> (UserDefaultsPlacementStore, cleanup: () -> Void) {
    let suite = "com.kauanbarateli.timbro.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    return (
      UserDefaultsPlacementStore(defaults: defaults),
      { defaults.removePersistentDomain(forName: suite) }
    )
  }

  @Test("começa sem posição")
  func startsEmpty() {
    let (store, cleanup) = makeStore()
    defer { cleanup() }

    #expect(store.load() == nil)
  }

  @Test("lembra a última posição salva")
  func remembersLastSavedPosition() {
    let (store, cleanup) = makeStore()
    defer { cleanup() }

    store.save(CGPoint(x: 120.5, y: 340))
    store.save(CGPoint(x: 800, y: 64.25))

    #expect(store.load() == CGPoint(x: 800, y: 64.25))
  }

  @Test("a posição sobrevive a um novo armazenamento sobre as mesmas preferências")
  func survivesReopening() {
    let suite = "com.kauanbarateli.timbro.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }

    UserDefaultsPlacementStore(defaults: defaults).save(CGPoint(x: 77, y: 99))

    #expect(UserDefaultsPlacementStore(defaults: defaults).load() == CGPoint(x: 77, y: 99))
  }

  @Test("ignora valores corrompidos")
  func ignoresCorruptedValue() {
    let suite = "com.kauanbarateli.timbro.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set("lixo", forKey: UserDefaultsPlacementStore.key)

    #expect(UserDefaultsPlacementStore(defaults: defaults).load() == nil)
  }
}
