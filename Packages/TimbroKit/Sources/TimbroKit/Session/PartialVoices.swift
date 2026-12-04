import Foundation

/// `vozes-parciais.json`: as janelas da faixa remota que o separador ao vivo já ouviu (ticket 33). É
/// o que a recuperação aproveita depois de uma queda: as janelas salvas mais o resto do arquivo. O
/// `.caf` continua sendo a fonte da verdade, então qualquer dúvida sobre este arquivo manda separar a
/// faixa inteira. Guarda as impressões das vozes: sai da pasta assim que o documento fica pronto.
struct PartialVoices: Codable, Equatable, Sendable {
  static let fileName = "vozes-parciais.json"
  static let currentSchema = 1

  var schema = currentSchema
  /// Como a faixa foi cortada. Janelas cortadas de outro jeito não se aproveitam.
  var shape: DiarizationWindows
  /// A faixa inteira está aqui, até o fim: não há o que separar do disco.
  var isComplete: Bool
  var windows: [DiarizedWindow]

  /// As janelas salvas na pasta, ou `nil` se o arquivo falta, não abre, é de outro formato ou não
  /// bate com a faixa. `duration` são os segundos da faixa remota no disco.
  static func read(in folder: URL, shape: DiarizationWindows, duration: TimeInterval)
    -> PartialVoices?
  {
    let url = folder.appending(path: fileName)
    guard FileManager.default.fileExists(atPath: url.path) else { return nil }
    guard let data = try? Data(contentsOf: url),
      let saved = try? JSONDecoder().decode(PartialVoices.self, from: data),
      saved.schema == currentSchema, saved.shape == shape, saved.fits(duration)
    else {
      Log.session.notice("Vozes salvas ignoradas")
      return nil
    }
    return saved
  }

  /// As janelas começam de passo em passo, desde o começo, e cabem na faixa. A do fim, que só
  /// existe numa parte completa, pode ter outro tamanho e tem de chegar ao fim.
  private func fits(_ duration: TimeInterval) -> Bool {
    guard let last = windows.last else { return false }
    let step = shape.length - shape.overlap
    for (index, window) in windows.enumerated() {
      guard window.start.isFinite, window.end.isFinite, window.start >= 0,
        window.end > window.start, window.end <= duration + 1, window.isSound
      else { return false }
      if isComplete, index == windows.count - 1 { break }
      guard abs(window.start - Double(index) * step) < 0.01,
        abs(window.end - window.start - shape.length) < 0.01
      else { return false }
    }
    return !isComplete || duration - last.end <= 1
  }

  /// Grava ou, com `nil`, apaga. Roda fora do ator principal.
  @concurrent static func store(_ voices: PartialVoices?, in folder: URL) async {
    let url = folder.appending(path: fileName)
    do {
      guard let voices else {
        if FileManager.default.fileExists(atPath: url.path) {
          try FileManager.default.removeItem(at: url)
        }
        return
      }
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.sortedKeys]
      try encoder.encode(voices).write(to: url, options: .atomic)
    } catch {
      Log.session.error("Vozes salvas: \(error.localizedDescription, privacy: .private)")
    }
  }
}

extension DiarizedWindow {
  /// Os turnos caem dentro da janela e os números são números.
  fileprivate var isSound: Bool {
    turns.allSatisfy {
      $0.start.isFinite && $0.end.isFinite && $0.end >= $0.start && $0.start >= start - 0.1
        && $0.end <= end + 0.1
    } && voices.allSatisfy { $0.embedding.allSatisfy(\.isFinite) }
  }
}
