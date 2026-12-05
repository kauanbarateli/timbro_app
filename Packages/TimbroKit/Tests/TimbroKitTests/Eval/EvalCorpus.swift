import Foundation

/// A faixa de uma fala, com os nomes dos arquivos do corpus (`Eval/gerar.py`).
enum EvalTrack: String, Codable, Sendable, CaseIterable {
  case microphone
  case meeting
}

/// Uma fala da verdade de um clipe.
struct EvalTurn: Codable, Equatable, Sendable {
  var quem: String
  var faixa: EvalTrack
  var inicio: Double
  var fim: Double
  var texto: String
}

/// Um clipe do corpus: o `verdade.json` e a pasta com as duas faixas.
struct EvalClip: Decodable, Sendable {
  var clipe: String
  var conjunto: String
  var rapido: Bool
  var duracao: Double
  /// O texto de referência de cada faixa (`microphone`, `meeting`).
  var referencias: [String: String]
  var falas: [EvalTurn]
  /// Os termos que o acerto conta.
  var termos: [String]
  /// Os **Nomes e termos preferidos** que a pessoa teria: os ditos e uns que ninguém diz.
  var lista: [String]
  var folder = URL(filePath: "/")

  private enum CodingKeys: String, CodingKey {
    case clipe, conjunto, rapido, duracao, referencias, falas, termos, lista
  }

  func url(_ track: EvalTrack) -> URL { folder.appending(path: "\(track.rawValue).caf") }
  func reference(_ track: EvalTrack) -> String { referencias[track.rawValue] ?? "" }

  /// A ordem dos conjuntos nas tabelas.
  static let sets = [
    "limpo", "termos", "numeros", "misto", "degradado", "sem-fones", "silencio", "longa",
    "reaproveitado",
  ]

  static func load(from corpus: URL) throws -> [EvalClip] {
    let folders = try FileManager.default.contentsOfDirectory(
      at: corpus, includingPropertiesForKeys: nil)
    let clips = try folders.compactMap { folder -> EvalClip? in
      let truth = folder.appending(path: "verdade.json")
      guard FileManager.default.fileExists(atPath: truth.path),
        !folder.lastPathComponent.hasSuffix(".montando")
      else { return nil }
      var clip = try JSONDecoder().decode(EvalClip.self, from: Data(contentsOf: truth))
      clip.folder = folder
      return clip
    }
    return clips.sorted {
      (sets.firstIndex(of: $0.conjunto) ?? sets.count, $0.clipe)
        < (sets.firstIndex(of: $1.conjunto) ?? sets.count, $1.clipe)
    }
  }
}
