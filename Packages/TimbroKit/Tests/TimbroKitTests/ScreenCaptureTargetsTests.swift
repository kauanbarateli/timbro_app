import Testing

@testable import TimbroKit

/// O que a investigação de 02/12 achou: o filtro do ScreenCaptureKit é por **processo**, e um app
/// pode ter vários (o Firefox do dia a dia e um segundo perfil com `--no-remote`, os dois com o
/// mesmo bundle ID). Pegar só o primeiro, ou só os que existiam ao começar, grava mudo quando o som
/// vem do outro. Estes testes fixam quando a fonte precisa refazer o filtro.
///
/// As chamadas mutantes ficam fora do `#expect`, que não aceita mutar o valor que captura.
@Suite("Processos do app no filtro do ScreenCaptureKit")
struct ScreenCaptureTargetsTests {
  @Test("sem mudança nos processos, o ScreenCaptureKit não é consultado")
  func quietWhileNothingChanges() {
    var targets = ScreenCaptureTargets(applied: [100, 200])
    let first = targets.needsListing(running: [100, 200])
    let second = targets.needsListing(running: [100, 200])
    #expect(!first)
    #expect(!second)
  }

  @Test("um processo novo do app faz o filtro ser refeito com todos")
  func newProcessIsAdded() {
    var targets = ScreenCaptureTargets(applied: [100])
    let asked = targets.needsListing(running: [100, 200])
    let proposal = targets.resolve(listed: [100, 200])
    #expect(asked)
    #expect(proposal == [100, 200])
  }

  @Test("o filtro refeito vira o filtro em vigor, e a próxima consulta não propõe de novo")
  func appliedIsRemembered() {
    var targets = ScreenCaptureTargets(applied: [100])
    _ = targets.needsListing(running: [100, 200])
    let proposal = targets.resolve(listed: [100, 200])
    targets.didApply(proposal ?? [])
    #expect(targets.applied == [100, 200])

    let checksOnce = targets.needsListing(running: [100, 200])  // confere uma vez
    let again = targets.resolve(listed: [100, 200])
    let settled = targets.needsListing(running: [100, 200])  // e sossega
    #expect(checksOnce)
    #expect(again == nil)
    #expect(!settled)
  }

  @Test("se o ScreenCaptureKit ainda não lista o processo novo, tenta de novo nos ciclos seguintes")
  func retriesWhileListingLags() {
    var targets = ScreenCaptureTargets(applied: [100])
    let asked = targets.needsListing(running: [100, 200])
    let early = targets.resolve(listed: [100])  // 200 ainda não apareceu
    let askedAgain = targets.needsListing(running: [100, 200])  // sem mudança, mas insiste
    let late = targets.resolve(listed: [100, 200])
    #expect(asked)
    #expect(early == nil)
    #expect(askedAgain)
    #expect(late == [100, 200])
  }

  @Test("a insistência tem limite, para um processo que o macOS nunca lista")
  func retriesAreBounded() {
    var targets = ScreenCaptureTargets(applied: [100])
    var consultations = 0
    while targets.needsListing(running: [100, 999]), consultations < 50 {
      consultations += 1
      let proposal = targets.resolve(listed: [100])
      #expect(proposal == nil)
    }
    #expect(consultations == ScreenCaptureTargets.retryLimit)
  }

  @Test("um processo que sai tira o filtro dele, e o filtro nunca fica vazio")
  func removalKeepsAtLeastOne() {
    var targets = ScreenCaptureTargets(applied: [100, 200])
    let oneLeft = targets.needsListing(running: [200])
    let shrunk = targets.resolve(listed: [200])
    targets.didApply([200])
    #expect(oneLeft)
    #expect(shrunk == [200])

    // O app inteiro fechou: o filtro antigo fica como está até ele voltar.
    let closed = targets.needsListing(running: [])
    let emptied = targets.resolve(listed: [])
    #expect(closed)
    #expect(emptied == nil)
    #expect(targets.applied == [200])

    // Reabriu, com outro PID.
    let reopened = targets.needsListing(running: [300])
    let back = targets.resolve(listed: [300])
    #expect(reopened)
    #expect(back == [300])
  }

  @Test("se o filtro novo não pôde ser aplicado, a próxima consulta propõe o mesmo de novo")
  func failedApplyIsProposedAgain() {
    var targets = ScreenCaptureTargets(applied: [100])
    _ = targets.needsListing(running: [100, 200])
    let first = targets.resolve(listed: [100, 200])
    // `didApply` não foi chamado: o `updateContentFilter` falhou.
    #expect(first == [100, 200])
    #expect(targets.applied == [100])

    let askedAgain = targets.needsListing(running: [100, 200])
    let second = targets.resolve(listed: [100, 200])
    #expect(askedAgain)
    #expect(second == [100, 200])
  }

  @Test("o ScreenCaptureKit listando um processo a mais que o NSRunningApplication também entra")
  func listedSupersetIsApplied() {
    var targets = ScreenCaptureTargets(applied: [100])
    let asked = targets.needsListing(running: [100, 200])
    let proposal = targets.resolve(listed: [100, 200, 300])
    #expect(asked)
    #expect(proposal == [100, 200, 300])
  }
}
