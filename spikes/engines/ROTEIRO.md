# Prova A2 · Roteiro para rodar de manhã e nas calls reais

Para o ticket [04](../../docs/tickets/04-prova-a2-motor-local.md). O que a prova pede está em [PROVAS.md](../../docs/PROVAS.md#prova-a2--motor-local) e o que já foi medido de madrugada, com voz sintética, está em [RESULTADOS-A2.md](../../docs/provas/RESULTADOS-A2.md).

**Voz sintética é otimista.** Ela é limpa, lenta e regular, sem sotaque, sem gagueira e sem eco. Os números da madrugada servem para eliminar o que claramente não serve e para medir tempo e memória. **A decisão do motor e da diarização sai das faixas das calls reais** (cenários A1 a A8 da Prova A), com a transcrição de referência corrigida à mão.

Os resultados ficam em `~/TimbroProvas/A2/`, fora do git. Nada de áudio, transcrição ou sinais de reunião real vai para o repositório.

## 1. Preparo

```bash
cd /Users/kauanbarateli/Desktop/Aplicativos/Timbro/.claude/worktrees/t02-prova-captura-70283a/spikes/engines
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift build -c release
```

O SwiftPM desta máquina trava ao baixar o binário `NemoTextProcessing` do FluidAudio. O [README](README.md) explica o contorno (mirror local e `workspace-state.json`). Se o `swift build` ficar parado em "Downloading binary artifact", siga lá.

## 2. O que já foi rodado (sem você)

```bash
scripts/rodar-tudo.sh
```

Roda WhisperKit (`large-v3-turbo`, a versão quantizada de 632 MB e `small`), Parakeet v3 e a diarização offline do FluidAudio nas faixas sintéticas. É retomável: pula o que já tem resultado. **Não roda o motor da Apple.**

## 3. O motor da Apple (SpeechTranscriber), só com você diante do Mac

Ele não foi rodado de madrugada porque pode abrir o pedido de **Reconhecimento de Fala** do macOS. Quem aceita é você. O pt-BR está instalado, então talvez nem apareça o pedido. O executável se recusa a rodar sem a bandeira `--confirmo-permissao`.

```bash
.build/release/timbro-engines transcribe --engine apple --model speechtranscriber --audio ~/TimbroProvas/A2/sintetico/1voz.caf --out ~/TimbroProvas/A2/resultados --confirmo-permissao
```

```bash
.build/release/timbro-engines transcribe --engine apple --model speechtranscriber --audio ~/TimbroProvas/A2/sintetico/3vozes.caf --out ~/TimbroProvas/A2/resultados --confirmo-permissao
```

Se o macOS pedir a permissão, aceite. Se aparecer uma segunda vez, rode de novo.

Sobre a memória: o pico do **processo** subestima o custo, porque o Core ML carrega parte do modelo fora do processo (nos motores da Apple, o trabalho pode rodar em serviços do sistema). Compare pela coluna **Variação do sistema** do relatório, que soma a memória em uso no Mac inteiro, e lembre que ela é indicativa: some o ruído de outros apps abertos. Feche o que puder antes. O tamanho do modelo da Apple fica em 0 MB, porque os pesos são do sistema.

Para o relatório (fator de tempo real, WER, termos):

```bash
.build/release/timbro-engines score ~/TimbroProvas/A2/resultados/*.json --roteiro fixtures/roteiro.json
```

## 4. Repetir nas faixas reais (a decisão)

Use as faixas gravadas na Prova A (`~/TimbroProvas/A/<cenário>/<método>/remota.caf` e `microfone.caf`). O pipeline do Timbro processa uma faixa por vez, então cada uma entra sozinha. Para cada faixa:

1. Converta para 16 kHz mono, se precisar (`afconvert -f caff -d LEI16@16000 -c 1 entrada.caf saida.caf`).
2. Rode os motores, trocando `--audio` e gravando em `--out ~/TimbroProvas/A2/reais`.
3. Escreva a **transcrição de referência** do trecho lido do roteiro (turnos de PROVAS.md) como `<faixa>.txt` ao lado da faixa. O `score` procura o `.txt` com o mesmo nome do áudio.
4. Confira o WER dos trechos lidos e a contagem dos nomes e termos.

```bash
.build/release/timbro-engines transcribe --engine whisperkit --model large-v3-v20240930_turbo --audio FAIXA.caf --out ~/TimbroProvas/A2/reais
.build/release/timbro-engines transcribe --engine parakeet --model v3 --audio FAIXA.caf --out ~/TimbroProvas/A2/reais
.build/release/timbro-engines transcribe --engine apple --model speechtranscriber --audio FAIXA.caf --out ~/TimbroProvas/A2/reais --confirmo-permissao
.build/release/timbro-engines diarize --engine offline --audio REMOTA.caf --out ~/TimbroProvas/A2/reais
```

Para a diarização, o gabarito é quem falou em cada intervalo (um `.json` com `[{ "pessoa": "...", "inicio": 0.0, "fim": 0.0 }]`). Com 3 pessoas na call real, rode `score-diar --hyp <faixa>.diar-offline.json --truth gabarito.json`.

## 5. O que decide

Critérios mínimos da Prova A2, em ordem de decisão (o motor mais simples que passar leva): Apple, WhisperKit, Parakeet.

| Critério | Mínimo |
|---|---|
| WER normalizado no trecho lido | ≤ 15% |
| Fator de tempo real | ≤ 0,3 |
| 3 vozes em 3 grupos | ≥ 85% do tempo de fala no grupo certo |

Se nenhum motor passar no WER, vale o WhisperKit com o maior modelo que caiba em fator de tempo real 0,5. Se a diarização falhar, a faixa remota inteira fica como "Participante 1" no piloto, com revisão por fala, e a estimativa do ticket 09 é refeita.
