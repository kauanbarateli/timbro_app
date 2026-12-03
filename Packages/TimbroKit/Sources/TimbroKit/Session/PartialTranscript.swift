import Foundation

/// `transcricao-parcial.json`: o que o transcritor ao vivo já finalizou de cada faixa, com a marca
/// até onde cobre (ticket 28). É o que a recuperação aproveita depois de uma queda: a parte salva
/// mais o resto do arquivo. O `.caf` continua sendo a fonte da verdade, então qualquer dúvida sobre
/// este arquivo manda transcrever a faixa inteira.
struct PartialTranscript: Codable, Equatable, Sendable {
  static let fileName = "transcricao-parcial.json"
  static let currentSchema = 1

  struct Track: Codable, Equatable, Sendable {
    /// Até que segundo da faixa os trechos cobrem.
    var covered: TimeInterval
    /// A faixa inteira está aqui, até o fim: não há o que ler do disco.
    var isComplete: Bool
    var segments: [Segment]
  }

  var schema = currentSchema
  var engine: TranscriptionEngine
  /// BCP 47, o das instruções congeladas.
  var language: String
  /// Pela chave do manifesto (`microphone`, `remote`).
  var tracks: [String: Track] = [:]

  /// A parte salva na pasta, só com as faixas que fazem sentido: mesmo esquema, motor e idioma, a
  /// marca dentro do áudio e os trechos antes dela. `nil` se o arquivo falta, não abre ou é de outra
  /// gravação. `durations` são os segundos de cada faixa no disco.
  static func read(
    in folder: URL, engine: TranscriptionEngine, language: String,
    durations: [String: TimeInterval]
  ) -> PartialTranscript? {
    guard let data = try? Data(contentsOf: folder.appending(path: fileName)),
      var partial = try? JSONDecoder().decode(PartialTranscript.self, from: data),
      partial.schema == currentSchema, partial.engine == engine, partial.language == language
    else { return nil }
    var tracks: [String: Track] = [:]
    for (role, track) in partial.tracks {
      guard let duration = durations[role], let checked = check(track, duration: duration) else {
        Log.session.notice("Parte salva ignorada na faixa \(role, privacy: .public)")
        continue
      }
      tracks[role] = checked
    }
    partial.tracks = tracks
    return partial
  }

  private static func check(_ track: Track, duration: TimeInterval) -> Track? {
    guard track.covered.isFinite, track.covered >= 0, track.covered <= duration + 1 else {
      return nil
    }
    var previous = 0.0
    for segment in track.segments {
      guard segment.start.isFinite, segment.end.isFinite, segment.start >= previous,
        segment.end >= segment.start, segment.end <= track.covered + 0.05
      else { return nil }
      previous = segment.start
    }
    var checked = track
    checked.covered = min(checked.covered, duration)
    // "Completa" que não chega ao fim da faixa vale só como parte: o resto sai do arquivo.
    if checked.isComplete, duration - checked.covered > 1 { checked.isComplete = false }
    return checked
  }

  /// Grava ou, com `nil`, apaga. Roda fora do ator principal: uma reunião longa dá alguns
  /// megabytes.
  @concurrent static func store(_ partial: PartialTranscript?, in folder: URL) async {
    let url = folder.appending(path: fileName)
    do {
      guard let partial else {
        if FileManager.default.fileExists(atPath: url.path) {
          try FileManager.default.removeItem(at: url)
        }
        return
      }
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.sortedKeys]
      try encoder.encode(partial).write(to: url, options: .atomic)
    } catch {
      Log.session.error("Parte salva: \(error.localizedDescription, privacy: .private)")
    }
  }
}
