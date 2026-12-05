import Foundation

/// A medida de um motor num clipe, com um preparo.
struct EvalRow: Codable, Sendable {
  var preparo: String
  var motor: String
  var conjunto: String
  var clipe: String
  /// Duração de cada faixa, em segundos.
  var duracao: Double
  var microfone: EvalWER
  var reuniao: EvalWER
  var termos: EvalTermTally
  /// `nil` quando o clipe não tem os tempos de quem fala.
  var falas: EvalSpeakerScore?
  /// O tempo de cada repetição: o preparo e as duas faixas no motor, uma depois da outra.
  var segundos: [Double]
  /// O WER das duas faixas em cada repetição, para ver quanto o motor muda de uma para a outra.
  var werPorRepeticao: [Double]
  /// A carga da máquina antes de cada repetição.
  var carga: [Double]

  var total: EvalWER { microfone + reuniao }
  var medianaSegundos: Double { EvalReport.median(segundos) }
  /// Fator de tempo real: o tempo contra o áudio processado, as duas faixas.
  var rtf: Double { duracao > 0 ? medianaSegundos / (2 * duracao) : 0 }
}

struct EvalRun: Codable, Sendable {
  var data: String
  var maquina: String
  var macos: String
  var modo: String
  var repeticoes: Int
  var motores: [String: String]
  var preparos: [String]
  var linhas: [EvalRow]
  /// Segundos para separar as vozes da faixa da reunião, por clipe e preparo.
  var vozes: [String: Double]
}

enum EvalReport {
  static func median(_ values: [Double]) -> Double {
    guard !values.isEmpty else { return 0 }
    let sorted = values.sorted()
    let middle = sorted.count / 2
    return sorted.count.isMultiple(of: 2)
      ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
  }

  static func percent(_ rate: Double) -> String {
    String(format: "%.1f %%", rate * 100).replacingOccurrences(of: ".", with: ",")
  }

  private static func number(_ value: Double, _ digits: Int = 1) -> String {
    String(format: "%.\(digits)f", value).replacingOccurrences(of: ".", with: ",")
  }

  private static func terms(_ tally: EvalTermTally) -> String {
    tally.spoken == 0 ? "—" : "\(tally.hits)/\(tally.spoken)"
  }

  private static func voices(_ score: EvalSpeakerScore?) -> (track: String, voice: String) {
    guard let score, score.turns > 0 else { return ("—", "—") }
    return ("\(score.rightTrack)/\(score.turns)", "\(score.rightVoice)/\(score.turns)")
  }

  static func markdown(_ run: EvalRun) -> String {
    var lines = [
      "# Avaliação de transcrição · \(run.modo)", "",
      "Gerado por `make \(run.modo == "completo" ? "eval" : "eval-rapido")` em \(run.data). "
        + "\(run.maquina), macOS \(run.macos). \(run.repeticoes) repetição(ões) por clipe, "
        + "os motores intercalados no mesmo processo; o tempo é a mediana. Corpus sintético "
        + "(`Eval/`): nenhum áudio nem texto de reunião real.", "",
      "WER com a normalização da avaliação (números por extenso iguais aos em dígitos, sem "
        + "preenchimentos). **Termos**: palavras da lista escritas certo, com acento. **Sobra**: "
        + "palavras da lista que entraram sem ter sido ditas. **Faixa** e **voz**: falas da "
        + "verdade atribuídas, no documento montado pelo app, a Você ou participante certos e à "
        + "pessoa certa.", "",
    ]
    let rows = run.linhas
    let engines = unique(rows.map(\.motor))
    let preparations = unique(rows.map(\.preparo))
    let name = { (id: String) in run.motores[id] ?? id }

    lines += [
      "## Por motor, todos os clipes", "",
      "| preparo | motor | WER | WER microfone | WER reunião | termos | sobra | faixa | voz | tempo somado | RTF |",
      "|---|---|---|---|---|---|---|---|---|---|---|",
    ]
    for preparation in preparations {
      for engine in engines {
        let own = rows.filter { $0.motor == engine && $0.preparo == preparation }
        guard !own.isEmpty else { continue }
        lines.append(summaryLine(preparation, name(engine), own))
      }
    }

    let sets = unique(rows.map(\.conjunto))
    lines += [
      "", "## WER por conjunto", "",
      "| conjunto | preparo | " + engines.map(name).joined(separator: " | ") + " |",
      "|---|---|" + engines.map { _ in "---|" }.joined(),
    ]
    for set in sets {
      for preparation in preparations {
        let cells = engines.map { engine -> String in
          let own = rows.filter {
            $0.motor == engine && $0.preparo == preparation && $0.conjunto == set
          }
          return own.isEmpty ? "—" : percent(own.map(\.total).reduce(EvalWER(), +).rate)
        }
        lines.append("| \(set) | \(preparation) | " + cells.joined(separator: " | ") + " |")
      }
    }

    lines += [
      "", "## Por clipe", "",
      "| conjunto | clipe | s | preparo | motor | WER | microfone | reunião | termos | sobra | faixa | voz | tempo | WER nas repetições | carga |",
      "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|",
    ]
    for row in rows {
      let voice = voices(row.falas)
      let spread =
        row.werPorRepeticao.count < 2
        ? "—"
        : "\(percent(row.werPorRepeticao.min() ?? 0)) a \(percent(row.werPorRepeticao.max() ?? 0))"
      lines.append(
        "| \(row.conjunto) | \(row.clipe) | \(Int(row.duracao.rounded())) | \(row.preparo) "
          + "| \(name(row.motor)) | \(percent(row.total.rate)) | \(percent(row.microfone.rate)) "
          + "| \(percent(row.reuniao.rate)) | \(terms(row.termos)) | \(row.termos.excess) "
          + "| \(voice.track) | \(voice.voice) | \(number(row.medianaSegundos)) s | \(spread) "
          + "| \(number(row.carga.max() ?? 0)) |")
    }

    if !run.vozes.isEmpty {
      lines += [
        "", "## Separação de vozes (FluidAudio, a faixa da reunião, uma vez por clipe)", "",
        "| clipe | segundos |", "|---|---|",
      ]
      for (clip, seconds) in run.vozes.sorted(by: { $0.key < $1.key }) {
        lines.append("| \(clip) | \(number(seconds)) |")
      }
    }
    return lines.joined(separator: "\n") + "\n"
  }

  private static func summaryLine(_ preparation: String, _ engine: String, _ rows: [EvalRow])
    -> String
  {
    let mic = rows.map(\.microfone).reduce(EvalWER(), +)
    let meeting = rows.map(\.reuniao).reduce(EvalWER(), +)
    let tally = rows.map(\.termos).reduce(EvalTermTally(), +)
    let scored = rows.compactMap(\.falas).reduce(EvalSpeakerScore(), +)
    let voice = voices(scored)
    let seconds = rows.map(\.medianaSegundos).reduce(0, +)
    let audio = rows.map { 2 * $0.duracao }.reduce(0, +)
    return "| \(preparation) | \(engine) | \(percent((mic + meeting).rate)) | \(percent(mic.rate)) "
      + "| \(percent(meeting.rate)) | \(terms(tally)) | \(tally.excess) | \(voice.track) "
      + "| \(voice.voice) | \(number(seconds)) s | \(number(audio > 0 ? seconds / audio : 0, 4)) |"
  }

  private static func unique(_ values: [String]) -> [String] {
    var seen: Set<String> = []
    return values.filter { seen.insert($0).inserted }
  }
}

/// Os pisos do `make eval-rapido` (`Eval/pisos.json`): o pior que cada motor pode sair em cada clipe
/// sem a avaliação falhar.
struct EvalFloors: Codable, Sendable {
  struct Floor: Codable, Sendable {
    var werMaximo: Double
    var termosMinimo: Int
    var sobraMaxima: Int
    var vozMinima: Double?
  }

  var nota: String
  /// clipe → motor → piso, com o preparo cru.
  var clipes: [String: [String: Floor]]

  /// Os pisos a partir de uma rodada, com folga: 2 pontos de WER (ou 2 palavras), um termo (ou
  /// 10 %), um falso positivo e 10 % das vozes.
  static func derived(from rows: [EvalRow]) -> EvalFloors {
    var clips: [String: [String: Floor]] = [:]
    for row in rows where row.preparo == "cru" {
      let words = max(1, row.total.referenceWords)
      let slack = max(0.02, 2 / Double(words))
      let terms = max(1, Int((Double(row.termos.spoken) * 0.1).rounded()))
      let voice = row.falas.flatMap { score -> Double? in
        score.turns == 0 ? nil : max(0, Double(score.rightVoice) / Double(score.turns) - 0.1)
      }
      clips[row.clipe, default: [:]][row.motor] = Floor(
        werMaximo: ((row.total.rate + slack) * 1_000).rounded(.up) / 1_000,
        termosMinimo: max(0, row.termos.hits - terms), sobraMaxima: row.termos.excess + 1,
        vozMinima: voice.map { ($0 * 1_000).rounded(.down) / 1_000 })
    }
    return EvalFloors(
      nota:
        "Pisos do make eval-rapido (ticket 36), com folga sobre a linha de base. Refaça com "
        + "TIMBRO_EVAL_WRITE_FLOORS=1 make eval-rapido quando a linha de base mudar de propósito.",
      clipes: clips)
  }

  /// O que furou um piso. Um clipe ou motor sem piso também conta, para os pisos não ficarem para
  /// trás.
  func violations(in rows: [EvalRow]) -> [String] {
    rows.filter { $0.preparo == "cru" }.flatMap { row -> [String] in
      let label = "\(row.clipe) · \(row.motor)"
      guard let floor = clipes[row.clipe]?[row.motor] else { return ["\(label): sem piso"] }
      var found: [String] = []
      if row.total.rate > floor.werMaximo {
        found.append(
          "\(label): WER \(EvalReport.percent(row.total.rate)) acima de \(EvalReport.percent(floor.werMaximo))"
        )
      }
      if row.termos.hits < floor.termosMinimo {
        found.append("\(label): \(row.termos.hits) termos certos, menos que \(floor.termosMinimo)")
      }
      if row.termos.excess > floor.sobraMaxima {
        found.append(
          "\(label): \(row.termos.excess) falsos positivos, mais que \(floor.sobraMaxima)")
      }
      if let minimum = floor.vozMinima, let score = row.falas, score.turns > 0 {
        let share = Double(score.rightVoice) / Double(score.turns)
        if share < minimum {
          found.append(
            "\(label): \(EvalReport.percent(share)) das falas na voz certa, menos que \(EvalReport.percent(minimum))"
          )
        }
      }
      return found
    }
  }
}
