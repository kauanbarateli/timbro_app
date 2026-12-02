import Testing
@testable import EnginesCore

@Suite("Normalização do texto")
struct NormalizerTests {
    @Test func minusculasSemPontuacaoEMantemAcentos() {
        #expect(TextNormalizer.words("Vamos começar, a revisão: do Protótipo!") == ["vamos", "começar", "a", "revisão", "do", "protótipo"])
    }
    @Test func numerosPequenosViramPalavras() {
        #expect(TextNormalizer.words("Participante 1 e Participante 2") == ["participante", "um", "e", "participante", "dois"])
        #expect(TextNormalizer.words("21 abas") == ["vinte", "e", "um", "abas"])
        #expect(TextNormalizer.words("quatro") == ["quatro"])
    }
    @Test func foldedTiraOsAcentos() {
        #expect(TextNormalizer.foldedWords("Aparência Integrações") == ["aparencia", "integracoes"])
    }
}

@Suite("WER")
struct WERTests {
    @Test func textoIgualTemWERZero() {
        let r = WER.compute(referenceText: "a ideia é gravar", hypothesisText: "A ideia é gravar.")
        #expect(r.errors == 0 && r.wer == 0)
    }
    @Test func contaSubstituicaoRemocaoEInsercao() {
        let r = WER.compute(reference: ["a", "b", "c", "d"], hypothesis: ["a", "x", "c", "d", "e"])
        #expect(r.substitutions == 1)
        #expect(r.deletions == 0)
        #expect(r.insertions == 1)
        #expect(abs(r.wer - 0.5) < 1e-9)
        let r2 = WER.compute(reference: ["a", "b", "c"], hypothesis: ["a", "c"])
        #expect(r2.deletions == 1 && r2.substitutions == 0 && r2.insertions == 0)
    }
    @Test func hipoteseVaziaEhTudoRemocao() {
        let r = WER.compute(reference: ["a", "b"], hypothesis: [])
        #expect(r.deletions == 2 && r.wer == 1)
    }
    @Test func numeroPorExtensoEDigitoNaoContamComoErro() {
        let r = WER.compute(referenceText: "arquivo sai com Participante 1", hypothesisText: "arquivo sai com participante um")
        #expect(r.errors == 0)
    }
}

@Suite("Acerto de nomes e termos")
struct TermScorerTests {
    @Test func reconheceSemAcentoENaoAceitaPalavraPartida() {
        let ref = "salvar em Markdown no Mac com Aparência e Integrações"
        let hyp = "salvar em mark down no mac com aparencia e integrações"
        let s = TermScorer.score(terms: ["Markdown", "Mac", "Aparência", "Integrações", "Firefox"], referenceText: ref, hypothesisText: hyp)
        #expect(s.total == 4)                                  // "Firefox" nem está na referência
        #expect(s.recognizedTotal == 3)
        #expect(s.missed == ["Markdown"])
    }
    @Test func termoComVariasPalavrasEOcorrenciasRepetidas() {
        let ref = "Participante 1 fala. Participante 1 volta."
        let s = TermScorer.score(terms: ["Participante 1"], referenceText: ref, hypothesisText: "participante um fala participante dois volta")
        #expect(s.total == 2 && s.recognizedTotal == 1)
    }
}

@Suite("Pontuação da diarização")
struct DiarizationScorerTests {
    private let reference = [
        SpeakerSegment(label: "A", start: 0, end: 10),
        SpeakerSegment(label: "B", start: 10, end: 20),
        SpeakerSegment(label: "C", start: 20, end: 30),
    ]

    @Test func tresGruposComNomesTrocadosPontuamCem() {
        let hyp = [SpeakerSegment(label: "spk2", start: 0, end: 10), SpeakerSegment(label: "spk0", start: 10, end: 20),
                   SpeakerSegment(label: "spk1", start: 20, end: 30)]
        let s = DiarizationScorer.score(reference: reference, hypothesis: hyp)
        #expect(s.clustersFound == 3)
        #expect(s.correctFraction > 0.999)
        #expect(s.assignment["A"] == "spk2")
    }
    @Test func doisFalantesNoMesmoGrupoPerdemUmTerco() {
        let hyp = [SpeakerSegment(label: "x", start: 0, end: 20), SpeakerSegment(label: "y", start: 20, end: 30)]
        let s = DiarizationScorer.score(reference: reference, hypothesis: hyp)
        #expect(s.clustersFound == 2)
        #expect(abs(s.correctFraction - 20.0 / 30.0) < 0.01)   // um dos dois falantes juntados fica sem grupo
    }
    @Test func faladoSemGrupoContaComoErro() {
        let hyp = [SpeakerSegment(label: "x", start: 0, end: 10), SpeakerSegment(label: "y", start: 10, end: 20)]
        let s = DiarizationScorer.score(reference: reference, hypothesis: hyp)
        #expect(abs(s.correctFraction - 20.0 / 30.0) < 0.01)
    }
    @Test func sobreposicaoFicaForaDaAvaliacao() {
        let ref = [SpeakerSegment(label: "A", start: 0, end: 10), SpeakerSegment(label: "B", start: 5, end: 15)]
        let hyp = [SpeakerSegment(label: "p", start: 0, end: 5), SpeakerSegment(label: "q", start: 10, end: 15)]
        let s = DiarizationScorer.score(reference: ref, hypothesis: hyp)
        #expect(abs(s.speechSeconds - 10) < 0.05)              // só 0-5 (A) e 10-15 (B)
        #expect(s.correctFraction > 0.99)
    }
    @Test func grupoPequenoDemaisNaoContaEmClustersOverOneSecond() {
        let hyp = [SpeakerSegment(label: "a", start: 0, end: 30), SpeakerSegment(label: "ruido", start: 12, end: 12.4)]
        let s = DiarizationScorer.score(reference: reference, hypothesis: hyp)
        #expect(s.clustersFound == 2 && s.clustersOverOneSecond == 1)
    }
}
