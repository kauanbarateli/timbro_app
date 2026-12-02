import Foundation

/// As opções do autocompletar do nome de um grupo: os participantes que a extensão viu na aba do
/// Meet (`sinais.jsonl`, `kind` `participants`) e os nomes que a sessão já usa.
public enum ReviewNames {
  /// Os nomes das listas de participantes do `sinais.jsonl`, sem repetir e na ordem em que
  /// apareceram. Sem o arquivo (chamada sem extensão, ou sessão sem vínculo), a lista é vazia.
  public static func participants(inSignalLogAt url: URL) throws -> [String] {
    guard FileManager.default.fileExists(atPath: url.path) else { return [] }
    let names = try SignalLog.read(from: url)
      .filter { $0.kind == SignalKind.participants.rawValue }
      .flatMap { $0.names ?? [] }
    return unique(names)
  }

  /// Os participantes do Meet e depois os nomes já usados na sessão (o confirmado ou a sugestão de
  /// cada outro grupo). O nome de **Você** e o que o grupo já mostra ficam de fora, e nomes iguais
  /// entram uma vez.
  public static func candidates(
    participants: [String], in document: SessionDocument, forGroup group: SpeakerID
  ) -> [String] {
    var excluded: Set<String> = []
    if let you = document.speakers.first(where: { $0.kind == .you }) {
      excluded.insert(fold(you.displayName))
    }
    if let own = document.speaker(for: group) { excluded.insert(fold(own.displayName)) }

    let used = document.speakers.compactMap { speaker -> String? in
      guard speaker.kind != .you, speaker.id != group else { return nil }
      return speaker.confirmedName ?? speaker.suggestion?.name
    }
    return unique(participants + used).filter { !excluded.contains(fold($0)) }
  }

  /// O que a pessoa digitou filtra as opções, sem ligar para acento ou caixa: quem começa com o
  /// texto vem antes de quem só o contém. Texto vazio mostra todas.
  public static func matching(_ query: String, in names: [String]) -> [String] {
    let needle = fold(query)
    guard !needle.isEmpty else { return names }
    let prefix = names.filter { fold($0).hasPrefix(needle) }
    let inside = names.filter { !fold($0).hasPrefix(needle) && fold($0).contains(needle) }
    return prefix + inside
  }

  // MARK: Normalização

  private static func unique(_ names: [String]) -> [String] {
    var seen: Set<String> = []
    return names.compactMap { raw in
      let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !name.isEmpty, seen.insert(fold(name)).inserted else { return nil }
      return name
    }
  }

  /// Minúsculas e sem acento, para comparar nomes.
  static func fold(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
      .folding(
        options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pt-BR"))
  }
}
