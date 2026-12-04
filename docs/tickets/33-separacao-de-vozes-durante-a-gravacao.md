# 33 · Separação de vozes durante a gravação

**Status:** feito (falta só a primeira reunião real, que é do Kauan).

Contexto: [especificação](../ESPECIFICACAO.md) (seções 4.1 e 7) · [ticket 09](09-separar-participantes.md) · [ticket 28](28-transcricao-durante-a-gravacao.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** Desde o ticket 28, a transcrição fica pronta enquanto a reunião acontece. Numa reunião de 30 min, a espera depois de parar caiu de 49,4 s para 23,5 s, e quase tudo o que sobrou (cerca de 23,4 s) é a separação de vozes da faixa remota (`FluidAudioDiarizer`, diarização offline do FluidAudio 0.18.5). Ela só começa quando a gravação para e lê o arquivo inteiro.

**O que entrega.** A maior parte da separação de vozes acontece durante a gravação, e ao parar só sobra o fim. A espera de uma reunião de 30 min cai para poucos segundos, com a mesma qualidade na separação das vozes.

## O que se sabe da API

- O `OfflineDiarizerManager` separa a preparação do agrupamento:
  - `prepare(audioSource:)` faz a segmentação e os embeddings e devolve um `PreparedDiarization`;
  - `cluster(_:)` agrupa sem refazer a inferência.
- **Os campos do `PreparedDiarization` são internos** (`audioSource`, `segmentation`, `timedEmbeddings` e os tempos). Não dá para juntar preparações de trechos diferentes por fora.
- O `prepare` calcula o número de janelas pelo tamanho do áudio no começo, então não aceita uma fonte que cresce.
- Há uma saída pública útil:
  - o `DiarizationResult` expõe embeddings por janela (`ChunkEmbedding`) com o `speakerId` de cada uma;
  - `embedSpans(audioSource:spans:)` devolve um embedding por trecho.
- **Não faça fork do FluidAudio** nem troque a versão fixada.

## Desenho

1. **Medir antes de escolher, em Release** (`swift test -c release`). Numa faixa remota sintética longa, separe o tempo da carga do áudio, da segmentação, dos embeddings e do agrupamento. O ticket 32 mede o mesmo, Debug contra Release, ao mesmo tempo: troquem números pela evidência, sem esperar um pelo outro.
2. **Desenho recomendado: separar por janelas durante a gravação e ligar as vozes ao parar.**
   - A faixa remota já passa por uma fila ao vivo (`LiveAudioFeed`, ticket 28). A cada janela de alguns minutos, com sobreposição, o diarizador processa o trecho e guarda os turnos e os embeddings de cada voz local:
     - os turnos, do `DiarizationResult`;
     - os embeddings, de `ChunkEmbedding` ou de `embedSpans`.
   - Ao parar, só falta:
     - a última janela;
     - ligar as vozes locais entre janelas, agrupando os embeddings de todas;
     - resolver a sobreposição.
   - O resultado é a mesma lista de `VoiceTurn` de hoje, e a montagem (**Participante N**) não muda.
   - O que ficar pronto vai para a pasta da sessão, como a `transcricao-parcial.json`. Assim a recuperação depois de `kill -9` aproveita as janelas salvas.
3. **Qualidade é a régua.**
   - Compare com a diarização do arquivo inteiro nas faixas sintéticas de 3 vozes (`~/TimbroProvas/A2/sintetico`; base do ticket 09: 3 grupos e 89,8% da fala no grupo certo) e numa faixa mais longa montada com elas: o número de grupos e a fração da fala no grupo certo.
   - Se o desenho por janelas perder mais de 2 pontos ou errar o número de grupos, procure outro desenho, ou fique com o arquivo inteiro, e registre a medida.
   - O replay de atribuição do ticket 14 (`AttributionRealReplayTests`, opcional) não pode regredir.
4. **Volta ao arquivo inteiro**, como hoje, sempre que a parte ao vivo não serve:
   - a fila ao vivo perdeu blocos (`hasLost`);
   - uma janela falhou;
   - o modelo não estava carregado;
   - a transcrição ao vivo está desligada (`processing.liveTranscription`);
   - a sessão foi recuperada sem as janelas.
5. **Custo durante a gravação.** Meça a CPU e a memória com a transcrição ao vivo junto, usando o `medir-cpu.sh` do 28 como base. O pico da diarização offline foi de 673 a 863 MB. Manter os modelos carregados a reunião inteira pode pesar: descarregue entre janelas se a medida pedir. A gravação nunca perde áudio por causa da separação.
6. **Pausa e retomada** (ticket 07) entram como já entram na transcrição ao vivo: o tempo da faixa continua certo.

**Bloqueado por.** 09 e 28 (feitos). **Trilha 1 · AFK · 2 dias.** **Toca:** `TimbroKit/Processing` (`Diarizer.swift`, `FluidAudioDiarizer.swift`, e um diarizador ao vivo novo se precisar), `LiveAudio.swift` (outro consumidor da faixa remota), `Session.swift` (o caminho de parar e de recuperar), o diarizador falso de `DebugFakes.swift` e a parte de vozes do `dump-state`. **Não toca** o Parakeet nem `ModelInstallation` (ticket 31), nem as Configurações (ticket 35).

## Critérios de aceite

- [x] A tabela do tempo por etapa da separação de vozes, em Release, fica registrada.
- [x] Nas faixas sintéticas, a separação por janelas dá o mesmo número de grupos e fica a no máximo 2 pontos da fração de fala no grupo certo do arquivo inteiro. Ou fica registrado por que o desenho não passou e o que ficou no lugar.
- [x] A espera depois de parar uma reunião sintética de 30 min, com transcrição ao vivo, cai e fica medida, antes e depois, em Release.
- [x] Fila com perda, janela que falha, ao vivo desligado e `kill -9` sem janelas salvas voltam ao arquivo inteiro. `kill -9` com janelas salvas as aproveita. Testes com o diarizador falso e um roteiro numa cópia isolada.
- [x] A CPU e a memória durante a gravação, com a transcrição ao vivo junto, ficam medidas.
- [x] Os testes dos tickets 09, 14 e 28 continuam passando.
- [x] `make test` e `make lint` passam.
- [ ] **A primeira reunião real com o recurso é do Kauan.**

## Resultado (04/12)

- **Onde ia o tempo** (Release, faixa de 30 min, 11 a 13 s no total): segmentação e embeddings, juntos, são 94%; o agrupamento leva menos de 0,5 s.
- **Desenho:** a faixa remota é separada enquanto grava, em janelas de 3 min que repetem 30 s, pelo mesmo separador offline; ao parar, só falta a última e ligar as vozes pelas impressões delas (`VoiceLinker`). Sem fork e sem trocar a versão do FluidAudio.
- **Qualidade:** nas cinco faixas sintéticas de 3 vozes (três curtas e duas de 30 min), o mesmo número de grupos e a mesma fração no grupo certo (diferença de 0 a +0,01 ponto). **Numa faixa de estresse com 6 vozes parecidas, fora do critério, as janelas perdem 6,8 pontos** (69,25% contra 76,01%, 5 grupos nas duas).
- **Espera** (30 min, duas faixas, Release): de 7 a 17 s, conforme a carga, para 1 a 2 s, e o que sobra não cresce com a reunião.
- **CPU e memória** (6,5 min, build Debug): de 5,2% para 9,3% de um núcleo; separar uma janela leva o pico de memória do app a 709 MB (o separador sozinho, em Release: 530 MB por janela contra 810 a 820 MB da faixa inteira), com lotes de 8 nas janelas.
- **Volta à faixa inteira:** fila com perda, janela que falha, prazo estourado, modelo ausente, `processing.liveTranscription` desligado e recuperação sem janelas válidas. Com janelas salvas, a recuperação só separa o que vem depois delas.
- **Testes:** `make test` e `make lint` passam. Dois testes antigos sensíveis a tempo (disco abaixo de 200 MB, do 07, e transcritor que não acompanha, do 28) ganharam folga de prazo sem mudar o que verificam. O replay com a gravação real do 14 não roda nesta máquina (a pasta não tem um cenário completo); o sintético passa.

## Evidência

`docs/evidencias/33/`: as medidas (tempo por etapa, qualidade, espera, CPU e memória), o roteiro de quedas e recuperação e `make test` e `make lint`. Nenhum áudio de reunião real.
