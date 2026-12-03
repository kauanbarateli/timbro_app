/// Qual chamada de uma organização.
struct OrganizationCall: Codable, Equatable, Sendable {
  enum Kind: String, Codable {
    /// A chamada única de uma reunião curta.
    case whole
    /// O resumo, as decisões e as tarefas de uma reunião longa, ou de um bloco dela.
    case overview
    /// A junção dos resumos parciais.
    case merge
    /// As falas limpas de uma parte.
    case part
  }

  var kind: Kind
  /// A parte, ou o bloco da visão geral, a partir de 1, e quantos são.
  var part: Int?
  var parts: Int?
  /// O caminho das metades, quando o pedido foi dividido: `[2, 1]` é a primeira metade da segunda.
  var halves: [Int]?

  static let whole = OrganizationCall(kind: .whole)
  static let overview = OrganizationCall(kind: .overview)
  static let merge = OrganizationCall(kind: .merge)

  static func part(_ number: Int, of total: Int) -> OrganizationCall {
    OrganizationCall(kind: .part, part: number, parts: total)
  }

  static func block(_ number: Int, of total: Int) -> OrganizationCall {
    OrganizationCall(kind: .overview, part: number, parts: total)
  }

  /// A primeira ou a segunda metade do pedido desta chamada.
  func half(_ number: Int) -> OrganizationCall {
    var call = self
    call.halves = (halves ?? []) + [number]
    return call
  }

  /// Como vai ao log: nada da reunião.
  var logName: String {
    let name =
      switch kind {
      case .whole: "reunião inteira"
      case .merge: "junção da visão geral"
      case .overview:
        part.map { "visão geral, bloco \($0) de \(parts ?? 0)" } ?? "visão geral"
      case .part: "parte \(part ?? 0) de \(parts ?? 0)"
      }
    guard let halves else { return name }
    return "\(name), trecho \(halves.map(String.init).joined(separator: "."))"
  }
}

/// Em que chamada a organização esbarrou, sem texto nenhum da reunião.
struct OrganizationDiagnosis: Codable, Equatable, Sendable {
  var call: OrganizationCall
  /// Quantas vezes a chamada foi feita nesta organização.
  var attempts: Int
  /// A recusa, e a linha dela na resposta recusada, a partir de 1.
  var rejection: OrganizationRejection?
  var line: Int?
}

/// A organização parou numa chamada.
struct OrganizationStop: Error {
  let failure: OrganizationFailure
  let diagnosis: OrganizationDiagnosis
  /// A resposta recusada da chamada que parou: dado privado. Com várias chamadas ao mesmo tempo,
  /// outra pode ter guardado a dela depois.
  var refusedReply: String? = nil

  /// Quantas vezes seguidas um pedido que estoura o tempo é dividido.
  static let timeoutHalvings = 2

  /// Se o pedido ainda pode passar em metades.
  var canSplit: Bool {
    guard failure.recovery?.splits == true else { return false }
    // Cada espera esgotada são minutos, com a fila parada: num quarto do pedido ainda sem
    // resposta, o tamanho não é o problema.
    return failure != .timedOut || (diagnosis.call.halves?.count ?? 0) < Self.timeoutHalvings
  }
}

extension OrganizationFailure {
  /// O que dá para fazer com um pedido que falhou assim, antes de desistir.
  struct Recovery: Equatable, Sendable {
    /// Quantas vezes a mais o mesmo pedido vai.
    let retries: Int
    /// Esgotadas, o pedido vai em metades.
    let splits: Bool
  }

  /// `nil` no que repetir não resolve: Claude Code ausente, login, plano, conexão, chave, conta.
  var recovery: Recovery? {
    switch self {
    case .rejected, .api(.refused): Recovery(retries: 2, splits: true)
    // Cada espera é longa: uma repetição, e o pedido menor costuma passar.
    case .timedOut: Recovery(retries: 1, splits: true)
    // O mesmo pedido seria grande de novo.
    case .api(.tooLarge): Recovery(retries: 0, splits: true)
    case .claudeFailed, .api(.overloaded), .api(.serverError), .api(.unexpected):
      Recovery(retries: 2, splits: false)
    case .claudeNotFound, .notLoggedIn, .planLimit, .exportFailed, .api: nil
    }
  }
}
