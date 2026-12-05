# 36 · Avaliação de transcrição versionada

**Status:** em andamento.

Contexto: [estudo do VoxtMini](../estudos/voxtmini.md) (seções 2.7 e 4) · [especificação](../ESPECIFICACAO.md) (seções 6 e 7) · [ticket 23](23-motor-parakeet.md) · [ticket 28](28-transcricao-durante-a-gravacao.md) · [ticket 31](31-parakeet-ultra-com-termos-preferidos.md) · [ticket 33](33-separacao-de-vozes-durante-a-gravacao.md) · [backlog](../BACKLOG.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** As medidas de transcrição estão espalhadas por ticket (Prova A2, `RealParakeetTests`, `RealVocabularyBoostTests`, `RealLiveTranscriptionTests`), cada uma com a sua faixa, quase sempre de uma faixa só, e nenhuma roda junto. Os tickets 37 a 43 precisam de números comparáveis antes de decidir o que fica ligado. O VoxtMini mostra o valor disso: cada ajuste dele saiu de uma linha da tabela (estudo, seção 2.7).

**O que entrega.** `make eval` mede cada motor num conjunto fixo de reuniões sintéticas em pt-BR, gravadas em duas faixas como o app grava, e escreve a tabela de linha de base. `make eval-rapido` roda um clipe de cada conjunto e confere pisos versionados.

## Desenho

- **Corpus** em `Eval/roteiros/`: o roteiro de cada clipe é também a referência (quem fala, em que faixa, o texto e os termos). `Eval/gerar.py` monta o áudio com `say -o` (nunca toca som) em `~/TimbroProvas/36/`, fora do git, de forma determinística, com a verdade dos tempos de cada fala (`verdade.json`).
- **Duas faixas** por clipe: `microphone.caf` com **Você** e `meeting.caf` com 2 ou 3 outras vozes, na mesma linha do tempo.
- **Conjuntos:** limpo; termos (nomes e produtos inventados, em três clipes de vozes diferentes); números e datas; misto português/inglês; degradado, derivado do limpo (fala a −35 dBFS, zumbido de 60 Hz, ruído a −45 dBFS); sem fones, derivado do limpo (a faixa remota vazando no microfone com atraso de 30 a 60 ms, −15 dB e reverberação simples); silêncio longo (microfone calado por minutos); longa (cerca de 30 min). Quando existem, as faixas sintéticas dos tickets 04 e 31 entram como "reaproveitado".
- **Métricas:** WER normalizado em pt-BR (minúsculas, sem pontuação, números por extenso iguais aos em dígitos, "hum", "é", "né", "tipo" e "ah" fora), por faixa; termos escritos certo e termos que entraram sem ter sido ditos; tempo e fator de tempo real; falas na faixa e na voz certas, pelo documento que a montagem do app produz, com o separador de vozes de verdade.
- **Motores:** Apple por arquivo e ao vivo (pelo caminho do app: `TrackRecorder` e `LiveTranscriber`), Parakeet v3, Ultra sem termos e com termos. Os pesos vêm do cache do spike, lidos por atalhos. Nada de nuvem.
- **Variante de preparo.** A avaliação aceita, como parâmetro, um preparo do áudio antes do motor (`EvalPreparation`), com mapa de tempo de volta; a variante "cru" é a de hoje. Os tickets 39 a 41 acrescentam as deles.
- **Comandos:** `make eval` (completo: escreve `docs/evidencias/36/resultados.md` e `resultados.json`) e `make eval-rapido` (um clipe de cada conjunto, conferido contra `Eval/pisos.json`). Os dois ficam fora do `make test`, porque precisam dos modelos. O normalizador e a pontuação têm testes no `make test`.

**Bloqueado por.** 31 e 33 (feitos). **Trilha 2 · AFK · 1,5 dia.** **Toca:** `Eval/` (novo), `Packages/TimbroKit/Tests/TimbroKitTests/Eval/` (novo), `Makefile`, `AGENTS.md`, a especificação (uma linha na seção 7) e a evidência. **Não toca** o app.

## Critérios de aceite

- [ ] Os roteiros, as referências e o gerador estão no git; o áudio sai de `say -o` para `~/TimbroProvas/36/`, e duas gerações dão os mesmos arquivos.
- [ ] Os oito conjuntos existem, com duas faixas e verdade de quem fala.
- [ ] O normalizador (números por extenso e em dígitos, palavras de preenchimento) tem testes no `make test`.
- [ ] `make eval` mede os cinco motores em todos os conjuntos, com WER, termos, tempo, fator de tempo real e falas na faixa e na voz certas, e escreve a tabela e o JSON.
- [ ] `make eval-rapido` roda um clipe de cada conjunto e falha quando algum piso é furado.
- [ ] A variante de preparo é um parâmetro, com mapa de tempo, e há o caminho para os tickets 39 a 41 acrescentarem as deles.
- [ ] A tabela de linha de base está commitada.
- [ ] `make test` e `make lint` passam.

## Evidência

`docs/evidencias/36/`: `medicoes.md` (método, máquina, números e decisões), `resultados.md` e `resultados.json`, e a saída do `make eval-rapido`. Nenhum áudio no git, nenhuma reunião real.
