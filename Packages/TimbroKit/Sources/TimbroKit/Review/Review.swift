import Foundation

/// A revisão de falantes (especificação, seção 10): operações puras sobre o Documento da sessão.
/// Cada uma devolve um documento novo, sem tocar no original. A janela de revisão (`ReviewModel`)
/// só encadeia estas chamadas, e o Markdown é sempre gerado do documento que sai delas.
public enum Review {
  // MARK: Operações

  /// **Confirmar**: aceita a sugestão do grupo como o seu nome. Sem sugestão, ou com um nome que a
  /// pessoa já escreveu, o documento não muda. Uma alternativa (o nome ficou com outro grupo, ou há
  /// dois participantes com ele) não se aceita com Return: a pessoa a escolhe ou a digita.
  public static func confirm(_ group: SpeakerID, in document: SessionDocument) -> SessionDocument {
    var document = document
    guard let index = document.speakers.firstIndex(where: { $0.id == group }),
      document.speakers[index].confirmedName == nil,
      let suggestion = document.speakers[index].suggestion, !suggestion.isAlternative
    else { return document }
    document.speakers[index].confirmedName = suggestion.name
    return document
  }

  /// **Renomear**: o nome escrito vale para o grupo inteiro e vence a sugestão. Um nome em branco
  /// desfaz a confirmação, e o grupo volta a mostrar a sugestão aprovada ou o rótulo provisório.
  public static func rename(
    _ group: SpeakerID, to name: String, in document: SessionDocument
  ) -> SessionDocument {
    var document = document
    guard let index = document.speakers.firstIndex(where: { $0.id == group }) else {
      return document
    }
    let oneLine = name.split(whereSeparator: \.isNewline).joined(separator: " ")
    let trimmed = oneLine.trimmingCharacters(in: .whitespaces)
    document.speakers[index].confirmedName = trimmed.isEmpty ? nil : trimmed
    return document
  }

  /// **Mover uma fala** para outro falante. Qualquer decisão da pessoa sobre a fala, mover ou
  /// deixar onde está, tira a dúvida de voz (`uncertainVoice`) e marca a fala como corrigida à mão
  /// (`reassigned`), que uma nova atribuição automática não pode desfazer. A sobreposição
  /// (`overlap`) é um fato do áudio e continua no texto.
  public static func reassign(
    _ utterance: UUID, to speaker: SpeakerID, in document: SessionDocument
  ) -> SessionDocument {
    var document = document
    guard let index = document.utterances.firstIndex(where: { $0.id == utterance }),
      document.speakers.contains(where: { $0.id == speaker })
    else { return document }
    document.utterances[index].speakerID = speaker
    document.utterances[index].flags.remove(.uncertainVoice)
    document.utterances[index].flags.insert(.reassigned)
    return document
  }

  /// **Salvar revisão**: a próxima versão do arquivo, já revisada. Um grupo de voz que as
  /// correções deixaram sem falas sai do documento, para o `falantes:` do arquivo não listar quem
  /// não aparece na transcrição.
  public static func finalized(_ document: SessionDocument) -> SessionDocument {
    var document = document
    let speaking = Set(document.utterances.map(\.speakerID))
    document.speakers.removeAll { $0.kind != .you && !speaking.contains($0.id) }
    document.reviewed = true
    document.version += 1
    return document
  }

  // MARK: O que há para revisar

  /// Há rótulo provisório ou sugestão não confirmada num grupo de voz, ou uma fala marcada que a
  /// pessoa ainda não decidiu, e a revisão ainda não foi salva. Com isso o painel **Transcrição
  /// salva** oferece **Revisar falantes**.
  public static func needsReview(_ document: SessionDocument) -> Bool {
    guard !document.reviewed else { return false }
    let hasUnconfirmedGroup = document.speakers.contains {
      $0.kind != .you && $0.confirmedName == nil
    }
    return hasUnconfirmedGroup || document.utterances.contains(where: isPending)
  }

  /// A fala pede uma decisão: a voz é um palpite, ou duas vozes falaram juntas e a pessoa ainda não
  /// olhou.
  public static func isPending(_ utterance: Utterance) -> Bool {
    if utterance.flags.contains(.uncertainVoice) { return true }
    return utterance.flags.contains(.overlap) && !utterance.flags.contains(.reassigned)
  }

  /// As falas que pedem decisão, de qualquer grupo, por ordem de tempo.
  public static func flaggedUtterances(in document: SessionDocument) -> [Utterance] {
    document.utterances.filter(isPending).sorted { $0.start < $1.start }
  }

  // MARK: Grupos

  /// Os grupos de voz para a lista da janela, na ordem da numeração. **Você** não é um grupo a
  /// revisar. Um grupo que ficou sem falas continua na lista.
  public static func groups(in document: SessionDocument) -> [ReviewGroup] {
    document.speakers.filter { $0.kind != .you }.enumerated().map { offset, speaker in
      let utterances = document.utterances.filter { $0.speakerID == speaker.id }
      return ReviewGroup(
        id: speaker.id, number: offset + 1, displayName: speaker.displayName,
        provisionalLabel: speaker.provisionalLabel, suggestion: speaker.suggestion,
        isConfirmed: speaker.confirmedName != nil, utteranceCount: utterances.count,
        flaggedCount: utterances.filter(isPending).count,
        longestUtteranceID: ReviewClip.longest(in: utterances)?.id)
    }
  }
}

/// Um grupo de voz na lista da janela de revisão.
public struct ReviewGroup: Equatable, Sendable, Identifiable {
  public var id: SpeakerID
  /// A posição na lista, a partir de 1.
  public var number: Int
  public var displayName: String
  public var provisionalLabel: String
  public var suggestion: Suggestion?
  /// A pessoa já confirmou ou escreveu o nome.
  public var isConfirmed: Bool
  public var utteranceCount: Int
  /// Falas do grupo que ainda pedem decisão.
  public var flaggedCount: Int
  /// A fala de que sai o trecho para ouvir.
  public var longestUtteranceID: UUID?

  /// Há uma sugestão para aceitar com **Confirmar**: ainda não confirmada e que não é alternativa.
  public var hasConfirmableSuggestion: Bool {
    !isConfirmed && suggestion.map { !$0.isAlternative } == true
  }

  /// "Sugestão: Carla · orador em destaque e legenda · 3 de 4 falas". Uma alternativa fraca (outro
  /// grupo ficou com o nome, ou há dois participantes com ele) diz "Alternativa". `nil` sem
  /// sugestão, ou com o nome já confirmado.
  public var suggestionDescription: String? {
    guard !isConfirmed, let suggestion else { return nil }
    var parts = ["\(suggestion.isAlternative ? "Alternativa" : "Sugestão"): \(suggestion.name)"]
    if !suggestion.origins.isEmpty { parts.append(suggestion.originsDescription) }
    parts.append("\(suggestion.votes) de \(Self.falas(suggestion.totalVotes))")
    return parts.joined(separator: " · ")
  }

  /// O que o VoiceOver lê: o grupo, o nome e o número de falas, se o nome está confirmado e o que
  /// falta decidir.
  public var accessibilityLabel: String {
    var parts = ["Grupo \(number): \(displayName)", Self.falas(utteranceCount)]
    // O visto da lista é só visual: quem ouve precisa saber que o nome já foi decidido.
    if isConfirmed { parts.append("nome confirmado") }
    if !isConfirmed, let suggestion {
      if suggestion.name == displayName {
        parts.append("sugestão não confirmada")
      } else {
        parts.append("\(suggestion.isAlternative ? "alternativa" : "sugestão"): \(suggestion.name)")
      }
    }
    if flaggedCount > 0 { parts.append("\(Self.falas(flaggedCount)) para conferir") }
    return parts.joined(separator: ", ")
  }

  private static func falas(_ count: Int) -> String {
    count == 1 ? "1 fala" : "\(count) falas"
  }
}
