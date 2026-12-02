# 04 · Prova A2 · motor local

**Status:** em andamento

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** A comparação dos motores locais em pt-BR e da diarização sobre as gravações das provas, com o motor escolhido.

**Bloqueado por.** 02. Usa também a faixa remota da 03, quando existir. **Trilha 2 · AFK + aprovação · 1 dia.** **Toca:** `spikes/engines`.

- [ ] WER, fator de tempo real, memória, tamanho e licença por motor. Feito com voz sintética para WhisperKit (3 modelos) e Parakeet v3, com as licenças. Falta o SpeechTranscriber da Apple (comando pronto no [roteiro](../../spikes/engines/ROTEIRO.md), exige você diante do Mac) e as faixas reais.
- [ ] Diarização avaliada na call de 3 pessoas. Com 3 vozes sintéticas: 3 grupos e 89,8% no grupo certo. Falta a call real.
- [ ] Amostra da transcrição vencedora conferida por você.
- [ ] Escolha registrada na especificação, seção 7. Recomendação provisória em [RESULTADOS-A2.md](../provas/RESULTADOS-A2.md).

**Evidência.** [docs/provas/RESULTADOS-A2.md](../provas/RESULTADOS-A2.md). Executável em `spikes/engines`; resultados brutos em `~/TimbroProvas/A2/`, fora do git.
