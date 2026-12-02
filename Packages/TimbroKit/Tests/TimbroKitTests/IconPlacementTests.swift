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

@Suite("Posição do ícone ao trocar de monitor")
struct IconMonitorChangeTests {
  /// O notebook (principal) e um monitor externo à direita, como no `IconPlacementTests`.
  private let laptop = CGRect(x: 0, y: 0, width: 1440, height: 875)
  private let external = CGRect(x: 1440, y: 100, width: 1920, height: 1080)
  private let size = CGSize(width: 56, height: 56)
  private var defaultSpot: CGPoint { CGPoint(x: 1440 - 56 - 24, y: 875 - 56 - 24) }

  @Test("desconectar o monitor onde o ícone está o leva para a tela que sobrou")
  func disconnectingTheMonitorMovesTheIconToTheRemainingOne() {
    let onExternal = CGPoint(x: 2400, y: 600)
    let origin = IconPlacement.settle(
      preferred: onExternal, current: onExternal, iconSize: size, screens: [laptop], margin: 24)
    #expect(origin == defaultSpot)
    #expect(laptop.contains(CGRect(origin: origin, size: size)))
  }

  @Test("reconectar o monitor devolve o ícone ao lugar que a pessoa tinha escolhido")
  func reconnectingTheMonitorBringsTheIconBack() {
    let chosen = CGPoint(x: 2400, y: 600)
    // O ícone ficou no notebook enquanto o monitor estava fora; a posição escolhida continua salva.
    let origin = IconPlacement.settle(
      preferred: chosen, current: defaultSpot, iconSize: size, screens: [laptop, external],
      margin: 24)
    #expect(origin == chosen)
  }

  @Test("sem posição escolhida, o ícone fica onde está, se ainda cabe")
  func withoutAPreferenceTheIconStaysWhereItIs() {
    let current = CGPoint(x: 300, y: 400)
    let origin = IconPlacement.settle(
      preferred: nil, current: current, iconSize: size, screens: [laptop, external], margin: 24)
    #expect(origin == current)
  }

  @Test("trocar por um monitor menor empurra o ícone para dentro dele")
  func aSmallerReplacementMonitorClampsTheIcon() {
    let smaller = CGRect(x: 1440, y: 100, width: 1280, height: 720)
    let chosen = CGPoint(x: 3200, y: 1100)  // cabia no monitor de 1920 × 1080
    let origin = IconPlacement.settle(
      preferred: chosen, current: chosen, iconSize: size, screens: [laptop, smaller], margin: 24)
    #expect(smaller.contains(CGRect(origin: origin, size: size)) || origin == defaultSpot)
  }

  @Test("monitor reorganizado nos Ajustes: o ícone vai para a tela que cobre a posição")
  func rearrangedMonitorsKeepTheIconVisible() {
    // O externo passou para a esquerda do notebook: x negativo.
    let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
    let chosen = CGPoint(x: 2400, y: 600)  // era o externo, que agora está em outro lugar
    let origin = IconPlacement.settle(
      preferred: chosen, current: chosen, iconSize: size, screens: [laptop, left], margin: 24)
    #expect(origin == defaultSpot)
  }

  @Test("o ícone entre dois monitores vai inteiro para o que tem mais dele")
  func iconStraddlingTwoMonitorsLandsOnTheOneWithMore() {
    let straddling = CGPoint(x: 1440 - 14, y: 400)  // 14 pt no notebook, 42 pt no externo
    let origin = IconPlacement.settle(
      preferred: straddling, current: straddling, iconSize: size, screens: [laptop, external],
      margin: 24)
    #expect(origin.x == 1440)
    #expect(external.contains(CGRect(origin: origin, size: size)))
  }

  @Test("a tela principal trocada muda o canto padrão")
  func theDefaultCornerFollowsTheNewMainScreen() {
    // O externo virou o principal (primeiro da lista), com a barra de menus dele.
    let origin = IconPlacement.settle(
      preferred: nil, current: CGPoint(x: -9000, y: -9000), iconSize: size,
      screens: [external, laptop], margin: 24)
    #expect(origin == CGPoint(x: external.maxX - 56 - 24, y: external.maxY - 56 - 24))
  }

  @Test("sem nenhuma tela, devolve a posição atual sem inventar uma")
  func noScreensKeepsTheCurrentPosition() {
    let current = CGPoint(x: 10, y: 20)
    #expect(
      IconPlacement.settle(
        preferred: nil, current: current, iconSize: size, screens: [], margin: 24)
        == current)
  }

  @Test("a área visível sem a barra de menus: o ícone salvo meio por baixo dela desce")
  func savedHalfUnderTheMenuBarMovesDown() {
    // Tela de 875 pt de altura com 24 pt de barra de menus no alto: a área visível acaba em 851.
    let visible = CGRect(x: 0, y: 0, width: 1440, height: 851)
    let saved = CGPoint(x: 700, y: 830)  // 21 pt dentro, 35 pt por baixo da barra
    let origin = IconPlacement.settle(
      preferred: saved, current: saved, iconSize: size, screens: [visible], margin: 24)
    #expect(origin == CGPoint(x: 700, y: 851 - 56))
  }

  @Test("o ícone inteiro por baixo da barra de menus não cobre nenhuma tela: vai ao canto padrão")
  func savedWhollyUnderTheMenuBarFallsToTheDefault() {
    let visible = CGRect(x: 0, y: 0, width: 1440, height: 851)
    let saved = CGPoint(x: 700, y: 860)
    let origin = IconPlacement.settle(
      preferred: saved, current: saved, iconSize: size, screens: [visible], margin: 24)
    #expect(origin == CGPoint(x: 1440 - 56 - 24, y: 851 - 56 - 24))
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

  @Test("a posição vai para as preferências de quem a guarda, não para as de verdade")
  func placementFollowsThePreferencesItBelongsTo() {
    let suite = "com.kauanbarateli.timbro.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let before = UserDefaultsPlacementStore().load()

    Preferences(defaults: defaults).placementStore.save(CGPoint(x: 31, y: 41))

    #expect(UserDefaultsPlacementStore(defaults: defaults).load() == CGPoint(x: 31, y: 41))
    #expect(UserDefaultsPlacementStore().load() == before)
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
