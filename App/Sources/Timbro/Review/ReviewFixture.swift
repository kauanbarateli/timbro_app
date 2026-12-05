#if DEBUG
  import AppKit
  import Foundation
  import TimbroKit

  /// Uma reunião inventada para desenhar e percorrer a janela de revisão sem gravar nada
  /// (`--render-review`). O texto é sintético; nada vem de reunião real.
  ///
  /// Três grupos de voz além do microfone: o 1 só tem a fala em dúvida de sobreposição, o 2 traz
  /// uma sugestão do ticket 14 ainda não confirmada, e o 3 tem as falas de voz incerta.
  enum ReviewFixture {
    static let participants = ["Bernardo Lima", "Carla Souza", "Diego Martins"]

    /// Um caminho que não existe: a janela só desenha, e o botão de ouvir mostraria a falha.
    static let remoteTrack = URL(fileURLWithPath: "/tmp/timbro-revisao-exemplo/remoto.caf")

    static func context(
      withTrack hasTrack: Bool = true, withAlternative: Bool = false,
      withReplacements: Bool = false
    ) -> ReviewContext {
      var document = document(withAlternative: withAlternative)
      if withReplacements { replaceTerms(in: &document) }
      return ReviewContext(
        document: document, remoteTrack: hasTrack ? remoteTrack : nil, participants: participants,
        retranscription: hasTrack ? engines : [])
    }

    /// O caso do ticket 37: uma fala do grupo 2 em que o **ouvido como** trocou duas grafias. O
    /// grupo fica sem fala em dúvida, para a lista abrir com **Todas** e a troca aparecer.
    private static func replaceTerms(in document: inout SessionDocument) {
      guard document.utterances.count > 6 else { return }
      document.utterances[6].flags = []
      document.utterances[2].text =
        "O escopo continua o mesmo que combinamos na terça, com a integração entre o Auralink e a Quixaba e a migração dos dados antigos."
      document.utterances[2].replacements = [
        TermReplacement(heard: "Or Link", term: "Auralink"),
        TermReplacement(heard: "Quixá aba", term: "Quixaba"),
      ]
    }

    /// Os três motores de **Transcrever de novo…** (ticket 43), com as esperas de uma reunião de
    /// uma hora.
    static let engines = [
      RetranscriptionOption(choice: .apple, name: "Apple", detail: "cerca de 2 min"),
      RetranscriptionOption(choice: .parakeet, name: "Parakeet Ultra", detail: "menos de 1 min"),
      RetranscriptionOption(
        choice: .cloud, name: "Nuvem (AssemblyAI)", detail: "pela sua conta; o áudio sai do Mac"),
    ]

    /// `withAlternative` é o caso do ticket 14: o grupo 2 levou o nome de Bernardo Lima com mais
    /// votos e o recebeu no `.md`, e o grupo 1, que também passou no limiar com esse nome, o guarda
    /// só como **alternativa**.
    static func document(withAlternative: Bool = false) -> SessionDocument {
      let voice1 = Speaker(
        id: "voz-1", kind: .voiceGroup(1), provisionalLabel: "Participante 1",
        suggestion: withAlternative
          ? Suggestion(
            name: "Bernardo Lima", votes: 3, totalVotes: 3, origins: [.speaking],
            isAlternative: true)
          : nil)
      let voice2 = Speaker(
        id: "voz-2", kind: .voiceGroup(2), provisionalLabel: "Participante 2",
        suggestion: Suggestion(
          name: "Bernardo Lima", votes: 6, totalVotes: 7, origins: [.caption, .speaking],
          isApplied: withAlternative))
      let voice3 = Speaker(id: "voz-3", kind: .voiceGroup(3), provisionalLabel: "Participante 3")

      func line(
        _ minute: Int, _ second: Int, _ speaker: SpeakerID, _ text: String,
        _ flags: Set<Utterance.Flag> = []
      ) -> Utterance {
        let start = TimeInterval(minute * 60 + second)
        let seconds = max(2.5, Double(text.count) / 14)
        return Utterance(
          start: start, end: start + seconds, text: text, speakerID: speaker, flags: flags)
      }

      return SessionDocument(
        sessionID: UUID(uuidString: "0A1B2C3D-4E5F-4A6B-8C7D-9E0F1A2B3C4D")!,
        title: "Reunião de 01-12-2026 14h03",
        startedAt: Date(timeIntervalSince1970: 1_796_133_780),
        duration: 8 * 60 + 40,
        sourceLabel: "Google Meet · Firefox",
        speakers: [.you(), voice1, voice2, voice3],
        utterances: [
          line(0, 12, "voce", "Bom dia, pessoal. Vamos começar pela agenda de hoje?"),
          line(
            0, 21, "voz-1",
            "Bom dia. Eu trouxe os números do trimestre, mas antes queria entender se o escopo da entrega mudou desde a última conversa."
          ),
          line(
            1, 5, "voz-2",
            "O escopo continua o mesmo que combinamos na terça, com a integração entre os dois sistemas e a migração dos dados antigos."
          ),
          line(1, 40, "voz-1", "Mudou pouco, só o prazo da segunda etapa."),
          line(
            2, 10, "voz-3",
            "Eu só tenho dúvida sobre a migração: quem valida os dados antigos depois que forem copiados?"
          ),
          line(2, 30, "voz-2", "Concordo, e acho que dá para fechar até sexta."),
          line(3, 15, "voz-2", "Sim.", [.uncertainVoice]),
          line(4, 2, "voz-1", "Posso compartilhar a tela?", [.overlap]),
          line(5, 20, "voz-3", "Certo. Então fica combinado assim.", [.uncertainVoice]),
          line(6, 1, "voz-3", "Pode ser.", [.overlap]),
          line(7, 45, "voz-3", "Ok, obrigado a todos.", [.uncertainVoice]),
        ],
        version: 1)
    }
  }

  extension ReviewWindowController {
    /// O conteúdo da janela, desenhado pelo próprio AppKit, sem mostrar a janela nem pedir a
    /// permissão de gravação de tela.
    func debugSnapshotPNG() -> Data? {
      let window = prepareWindow()
      // Sem isto, o PNG sai no perfil da tela desta máquina (Adobe RGB, por exemplo), e as cores
      // das pranchas (sRGB) mudam de valor.
      window.colorSpace = .sRGB
      guard let view = window.contentView else { return nil }
      view.layoutSubtreeIfNeeded()
      guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
      view.cacheDisplay(in: view.bounds, to: rep)
      return rep.representation(using: .png, properties: [:])
    }
  }
#endif
