/// Qual chamada de uma organização.
struct OrganizationCall: Codable, Equatable, Sendable {
  enum Kind: String, Codable {
    /// A chamada única de uma reunião curta.
    case whole
    /// A visão geral de uma reunião longa.
    case overview
    /// As falas limpas de uma parte.
    case part
  }

  var kind: Kind
  /// A parte, a partir de 1, e quantas são.
  var part: Int?
  var parts: Int?

  static let whole = OrganizationCall(kind: .whole)
  static let overview = OrganizationCall(kind: .overview)

  static func part(_ number: Int, of total: Int) -> OrganizationCall {
    OrganizationCall(kind: .part, part: number, parts: total)
  }

  /// Como vai ao log: nada da reunião.
  var logName: String {
    switch kind {
    case .whole: "reunião inteira"
    case .overview: "visão geral"
    case .part: "parte \(part ?? 0) de \(parts ?? 0)"
    }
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
}
