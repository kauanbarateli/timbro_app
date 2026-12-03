# 28 · Transcrição durante a gravação

**Status:** em andamento

Contexto: [especificação](../ESPECIFICACAO.md) (seções 5, 6, 7 e 12) · [ticket 07](07-pausa-quedas-de-fonte-e-troca-de-dispositivo.md) (pausa e quedas) · [ticket 08](08-recuperacao-pasta-indisponivel-e-versoes.md) (recuperação) · [ticket 23](23-motor-parakeet.md) (motor congelado) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** Hoje a transcrição só começa quando a pessoa para a gravação: `Session.stop` fecha as faixas e `process()` transcreve cada arquivo inteiro, uma faixa depois da outra (`Session.swift`, `transcribeTracks`). Nas reuniões reais de 02 e 03/12, todas com o motor da Apple, o tempo entre o fim da gravação e o documento pronto foi:

| Áudio | Do fim da gravação ao documento | Proporção |
|---|---:|---:|
| 9 min 40 s | 17 s | 0,03 |
| 1 h 30 min | 2 min 2 s | 0,023 |
| 2 h 35 min | 3 min 42 s | 0,024 |

A espera cresce com a reunião, e a organização pelo Claude só começa depois dela. O Kauan pediu que a transcrição aconteça enquanto a gravação corre.

**O que entrega.** Com o motor da Apple, o padrão e o que o Kauan usa, cada faixa é transcrita enquanto grava. Ao parar, só faltam o fim da última janela, a separação de vozes da faixa remota, a montagem do documento e a exportação. Numa reunião longa, a espera depois de parar cai de minutos para segundos, e a organização começa logo.

## Desenho

- **Um transcritor ao vivo por faixa** (`LiveTranscriber`, um ator novo em `TimbroKit/Processing`). O `TrackRecorder` o alimenta por uma derivação (*tap*) depois do filtro de pausa e da inserção de silêncio das quedas, com a posição de cada trecho na linha do tempo. Assim os tempos ao vivo batem com os do arquivo, e pausa e queda continuam iguais.
- **A fila entre o gravador e o transcritor é limitada e nunca bloqueia a thread de áudio.** Quando o transcritor atrasa, ela descarta o mais antigo e conta o atraso. Uma faixa que perdeu trechos é transcrita do jeito de hoje, a partir do arquivo, ao parar. O `.caf` continua sendo a fonte da verdade.
- **Motor da Apple:** `SpeechAnalyzer.start(inputSequence:)` com `AnalyzerInput`, convertido pelo `AnalyzerInputConverter`. Ao parar, `finalizeAndFinishThroughEndOfInput()`. Só os resultados finais entram no documento; os voláteis são ignorados.
- **Parakeet:** se couber neste ticket, o mesmo desenho com o `SlidingWindowAsrManager` do FluidAudio 0.18.5. Se não couber, fica registrado como próximo passo, e o Parakeet continua transcrevendo o arquivo ao parar. Os motores de streaming que pedem modelos novos (`StreamingAsrManager`, Nemotron, Sortformer) ficam fora.
- **Ponto de salvamento.** A cada cerca de 15 s de linha do tempo, os segmentos finais vão para `transcricao-parcial.json` na pasta da sessão, com a marca de até onde cobrem. Depois de um `kill -9`, **Processar** (`recover`) aproveita a parte salva e transcreve do arquivo só o que falta, da marca ao fim. Uma parte salva ausente ou corrompida volta ao caminho de hoje, que transcreve o arquivo inteiro.
- **Ao parar,** `process()` usa os segmentos ao vivo quando eles cobrem a faixa inteira, e transcreve do arquivo só o que faltar. A separação de vozes (diarização offline do FluidAudio, que precisa da faixa remota inteira), a atribuição de nomes, a montagem, a exportação e a organização continuam como hoje.
- **O motor continua congelado ao iniciar** (ticket 23).
- **Pode desligar:** `defaults write com.kauanbarateli.timbro processing.liveTranscription -bool false` volta ao comportamento de hoje. O padrão é ligado, desde que os critérios de qualidade e de recuperação abaixo passem. Se não passarem, o padrão fica desligado, e o relatório diz por quê.

**Bloqueado por.** 07, 08 e 23 (feitos). **Trilha 1 · AFK, mais a primeira reunião real (HITL) · 2 dias.** **Toca:** `TimbroKit/Capture` (`TrackRecorder`), `TimbroKit/Processing` (o `LiveTranscriber` novo, `AppleSpeechTranscriber` e `ParakeetTranscriber`), `TimbroKit/Session` (`Session.swift`: início, fim, `process()`, `recover`; `SessionManifest` e `SessionStore`), `TimbroKit/Settings/Preferences.swift` (só a chave nova), `App/Sources/Timbro/DebugFakes.swift` (um transcritor ao vivo falso) e a especificação (5, 7 e 12). Não toca `TimbroKit/Organization`, `OrganizationQueue.swift`, Configurações nem o ícone.

## Critérios de aceite

- [ ] **Qualidade igual à de hoje.** Com as faixas sintéticas de `~/TimbroProvas/A2/sintetico` entregues ao transcritor ao vivo em trechos, como o gravador entrega (sem tocar som), o WER fica a até 1 ponto do caminho por arquivo, sem palavras repetidas nem perdidas nas emendas, e com tempos a até 100 ms dos do arquivo.
- [ ] **Pausa e queda.** Pausar, retomar e uma queda de fonte no meio deixam os tempos ao vivo iguais aos do arquivo. Teste na `Session` com o transcritor roteirizado.
- [ ] **Recuperação.** Um `kill -9` no meio da gravação é recuperado com a parte salva mais o resto do arquivo, sem repetir nem perder trecho. Uma parte salva corrompida cai no caminho de hoje.
- [ ] **Atraso.** Quando o transcritor não acompanha, a gravação não perde áudio: a faixa atrasada é transcrita do arquivo ao parar.
- [ ] **Espera menor.** Numa gravação falsa de 30 min, alimentada mais rápido que o tempo real, o tempo entre parar e o documento pronto fica em segundos. Registre os números.
- [ ] **CPU.** O custo de CPU durante a gravação, com o transcritor ao vivo ligado, fica medido e registrado (`medir-cpu.sh`, como no ticket 17). Se a média passar de 15% de um núcleo, o relatório diz isso.
- [ ] **Interruptor.** `processing.liveTranscription` desligado volta exatamente ao comportamento de hoje.
- [ ] `make test` e `make lint` passam.
- [ ] **A primeira reunião real com o recurso ligado é do Kauan:** ele confere o tempo depois de parar e a qualidade do texto.

## Evidência

`docs/evidencias/28/`: as tabelas de WER ao vivo contra por arquivo, a espera depois de parar antes e depois, a CPU, os testes de pausa, queda e `kill -9`, `make test` e `make lint`. Nenhum áudio, transcrição ou sinal de reunião real entra no git; as faixas sintéticas ficam em `~/TimbroProvas/`.
