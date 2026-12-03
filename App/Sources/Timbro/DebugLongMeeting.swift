#if DEBUG
  import Foundation
  import TimbroKit

  /// Uma reunião longa inventada para o modo falso (ticket 26). Com o Claude falso num modo de
  /// reunião longa na abertura, a transcrição falsa devolve estas falas, que passam do que cabe
  /// numa chamada e vão ao Claude em partes. Tudo é sintético: frases montadas de listas.
  nonisolated enum DebugLongMeeting {
    /// Cerca do tamanho da reunião que falhou em 03/12: 300 falas, que vão ao Claude em três partes.
    static let count = 300
    /// Mais de três horas de conversa, grande demais para uma visão geral numa chamada só.
    static let veryLongCount = 1_600

    private static let topics = [
      "o cronograma", "o orçamento", "o site novo", "a campanha de lançamento",
      "o relatório do mês",
      "o contrato do fornecedor", "a lista de testes",
    ]
    private static let reasons = [
      "falta uma resposta do fornecedor", "o prazo ainda não foi confirmado",
      "os números mudaram desde a semana passada", "a revisão ficou pela metade",
      "ninguém conferiu a última versão",
    ]

    private static func sentence(_ index: Int) -> String {
      "item \(index + 1): a gente precisa revisar \(topics[index % topics.count]) antes de sexta, "
        + "porque \(reasons[index % reasons.count]), e depois fechamos com calma o planejamento da "
        + "próxima etapa com todo mundo"
    }

    private static func start(_ index: Int) -> TimeInterval { Double(index) * 7 + 1 }

    /// As falas alternam: as pares são do microfone, as ímpares da reunião.
    static func segments(remote: Bool, count: Int) -> [Segment] {
      (0..<count).filter { ($0 % 2 == 1) == remote }.map {
        Segment(start: start($0), end: start($0) + 4, text: sentence($0))
      }
    }

    /// Duas vozes remotas, uma de cada vez.
    static func turns(count: Int) -> [VoiceTurn] {
      (0..<count).filter { $0 % 2 == 1 }.map {
        VoiceTurn(group: $0 % 4 == 1 ? "S1" : "S2", start: start($0) - 0.2, end: start($0) + 4.2)
      }
    }
  }
#endif
