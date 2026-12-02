import Foundation

/// Documento da sessão para Markdown (especificação, seção 11). Função pura: o mesmo documento
/// e o mesmo fuso dão sempre o mesmo texto.
public enum MarkdownRenderer {
  public static func render(
    _ document: SessionDocument, timeZone: TimeZone = .current,
    format: MarkdownFormat = MarkdownFormat()
  ) -> String {
    var lines: [String] = []
    lines.append("---")
    lines.append("timbro: 1")
    lines.append("sessao: \(document.sessionID.uuidString.lowercased())")
    lines.append("data: \(isoDate(document.startedAt, timeZone: timeZone))")
    lines.append("duracao: \"\(ElapsedFormat.hoursMinutesSeconds(document.duration))\"")
    lines.append("origem: \(FrontMatterScalar.render(document.sourceLabel))")
    // Dois grupos com o mesmo nome (a mesma pessoa em duas vozes, ou homônimos) entram uma vez.
    var seen: Set<String> = []
    let names = document.speakers.map(\.displayName).filter { seen.insert($0).inserted }
      .map(FrontMatterScalar.render)
    lines.append("falantes: [\(names.joined(separator: ", "))]")
    lines.append("revisado: \(document.reviewed)")
    lines.append("versao: \(document.version)")
    lines.append("---")
    lines.append("")
    lines.append("# \(singleLine(document.title))")
    lines.append("")
    lines.append("## Transcrição")
    lines.append("")

    let blocks = transcriptBlocks(document, format: format)
    if blocks.isEmpty {
      lines.append("> Nenhuma fala reconhecida.")
    } else {
      lines.append(blocks.joined(separator: "\n\n"))
    }
    return lines.joined(separator: "\n") + "\n"
  }

  // MARK: Corpo

  private enum Item {
    case utterance(Utterance)
    case gap(Gap)

    var start: TimeInterval {
      switch self {
      case .utterance(let utterance): utterance.start
      case .gap(let gap): gap.start
      }
    }
  }

  private static func transcriptBlocks(_ document: SessionDocument, format: MarkdownFormat)
    -> [String]
  {
    let items = (document.utterances.map(Item.utterance) + document.gaps.map(Item.gap))
      // A ordenação é estável: o que começa junto mantém a ordem original.
      .enumerated()
      .sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }
      .map(\.element)

    return items.map { item in
      switch item {
      case .utterance(let utterance):
        let name = document.speaker(for: utterance.speakerID)?.displayName ?? "Participante"
        let label =
          format.timestamps
          ? "\(ElapsedFormat.hoursMinutesSeconds(utterance.start)) · \(name)" : name
        return "**\(label)** \(body(of: utterance))"
      case .gap(let gap):
        let from = ElapsedFormat.hoursMinutesSeconds(gap.start)
        if gap.reason.endsTheRecording {
          return "> Gravação encerrada em \(from): \(gap.reason.description)."
        }
        let to = ElapsedFormat.hoursMinutesSeconds(gap.end)
        return "> Lacuna de \(from) a \(to): \(gap.reason.description)."
      }
    }
  }

  private static func body(of utterance: Utterance) -> String {
    var text = singleLine(utterance.text)
    if utterance.flags.contains(.inaudible) {
      text = text.isEmpty ? "[inaudível]" : "\(text) [inaudível]"
    }
    if utterance.flags.contains(.overlap) {
      text = text.isEmpty ? "[falas sobrepostas]" : "\(text) [falas sobrepostas]"
    }
    return text
  }

  /// Quebras de linha viram espaço, para a fala e o título caberem numa linha só.
  private static func singleLine(_ text: String) -> String {
    text.split(whereSeparator: { $0.isNewline }).map {
      $0.trimmingCharacters(in: .whitespaces)
    }.filter { !$0.isEmpty }.joined(separator: " ")
  }

  private static func isoDate(_ date: Date, timeZone: TimeZone) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.timeZone = timeZone
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.string(from: date)
  }
}

/// Valor de uma linha do front matter YAML. Texto comum fica como está, e o que o YAML leria
/// de outro jeito (dois-pontos, vírgula, número, `true`, `#`) vai entre aspas.
public enum FrontMatterScalar {
  public static func render(_ value: String) -> String {
    let text = value.split(whereSeparator: { $0.isNewline }).joined(separator: " ")
    return isSafelyPlain(text) ? text : quoted(text)
  }

  private static let reserved: Set<String> = [
    "true", "false", "yes", "no", "on", "off", "null", "~", "y", "n",
  ]

  private static func isSafelyPlain(_ text: String) -> Bool {
    guard let first = text.first, let last = text.last else { return false }
    guard first.isLetter || first.isNumber, last.isLetter || last.isNumber || last == ")" else {
      return false
    }
    guard text.allSatisfy({ allowed($0) }) else { return false }
    if reserved.contains(text.lowercased()) { return false }
    // Números, datas e horas teriam outro tipo no YAML.
    if first.isNumber, text.allSatisfy({ $0.isNumber || ".-_: ".contains($0) }) { return false }
    return true
  }

  private static func allowed(_ character: Character) -> Bool {
    character.isLetter || character.isNumber || " ._·()-".contains(character)
  }

  private static func quoted(_ text: String) -> String {
    var result = "\""
    for scalar in text.unicodeScalars {
      switch scalar {
      case "\\": result += "\\\\"
      case "\"": result += "\\\""
      case "\t": result += "\\t"
      default:
        if scalar.properties.generalCategory == .control {
          result += String(format: "\\u%04X", scalar.value)
        } else {
          result.unicodeScalars.append(scalar)
        }
      }
    }
    return result + "\""
  }
}
