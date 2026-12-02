import Foundation

/// Quais **processos** do app o filtro do ScreenCaptureKit cobre, e quando refazê-lo.
///
/// O filtro por app é uma lista de `SCRunningApplication`, um por processo principal. Um app pode
/// ter vários ao mesmo tempo: o Firefox do dia a dia e um segundo perfil aberto com `--no-remote`
/// têm o mesmo bundle ID e PIDs diferentes (a investigação de 02/12 está em
/// `docs/evidencias/06/`). Duas armadilhas deixavam a faixa remota muda sem erro nenhum:
/// escolher só o primeiro da lista (a ordem muda de uma chamada para outra) e montar o filtro só
/// com os processos que existiam ao começar. O filtro tem de cobrir **todos** e acompanhar quem
/// abre ou fecha durante a gravação, como o tap de processo já faz.
///
/// Pura de propósito: a fonte pergunta a ela a cada ciclo e só chama o ScreenCaptureKit quando ela
/// manda. O custo de seguir é a consulta barata ao `NSRunningApplication` (0,04 % de um núcleo por
/// segundo); a listagem do ScreenCaptureKit, quase 20 vezes mais cara, só acontece quando o
/// conjunto de processos muda.
struct ScreenCaptureTargets: Equatable, Sendable {
  /// Quantas listagens seguidas valem a pena para um conjunto que mudou: o ScreenCaptureKit pode
  /// levar alguns ciclos para listar um processo que o `NSRunningApplication` já vê.
  static let retryLimit = 5

  /// Os PIDs que o filtro em vigor cobre.
  private(set) var applied: Set<pid_t>
  private var observed: Set<pid_t>
  private var retriesLeft = 0

  init(applied: Set<pid_t>) {
    self.applied = applied
    observed = applied
  }

  /// A pergunta de cada ciclo, com os PIDs do app que o `NSRunningApplication` vê agora.
  /// `true` quando vale consultar o ScreenCaptureKit: o conjunto mudou, ou ainda se espera que ele
  /// liste um processo novo (até `retryLimit` vezes).
  mutating func needsListing(running: Set<pid_t>) -> Bool {
    if running != observed {
      observed = running
      retriesLeft = Self.retryLimit
    }
    guard retriesLeft > 0 else { return false }
    retriesLeft -= 1
    return true
  }

  /// O que o ScreenCaptureKit listou para o app. Devolve o conjunto com que o filtro deve ser
  /// refeito, ou `nil` se o em vigor já serve. Nunca devolve um conjunto vazio: se o app fechou
  /// por inteiro, o filtro antigo fica até ele voltar, e o aviso de fonte parada cuida do resto.
  mutating func resolve(listed: Set<pid_t>) -> Set<pid_t>? {
    let proposal = (!listed.isEmpty && listed != applied) ? listed : nil
    if proposal == nil, listed.isSuperset(of: observed) { retriesLeft = 0 }
    return proposal
  }

  /// O `updateContentFilter` deu certo. Se falhou, `applied` fica e a próxima consulta propõe de
  /// novo (dentro do limite).
  mutating func didApply(_ processes: Set<pid_t>) {
    applied = processes
  }
}
