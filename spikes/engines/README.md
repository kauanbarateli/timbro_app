# spikes/engines · Prova A2 (motor local)

Executável descartável do ticket [04](../../docs/tickets/04-prova-a2-motor-local.md). Recebe uma faixa CAF e roda um candidato de transcrição ou a diarização, medindo tempo, memória e tamanho do modelo. Os resultados e a recomendação estão em [RESULTADOS-A2.md](../../docs/provas/RESULTADOS-A2.md). O que rodar com você diante do Mac e nas calls reais está em [ROTEIRO.md](ROTEIRO.md).

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift build -c release
swift test        # núcleo de pontuação (EnginesCore): 14 testes
.build/release/timbro-engines help
```

| Comando | O que faz |
|---|---|
| `transcribe --engine whisperkit --model <nome> --audio <faixa.caf> --out <pasta>` | Roda o motor (duas passadas por padrão: a primeira é a de aquecimento) e grava `<faixa>.<motor>-<modelo>.json` e `.txt`. |
| `transcribe --engine parakeet --model v3\|ultra …` | Parakeet TDT 0,6B v3 (ou a variante `ultra`) pelo FluidAudio. |
| `transcribe --engine apple … --confirmo-permissao` | SpeechTranscriber da Apple. **Recusa rodar sem a bandeira**, porque pode abrir o pedido de Reconhecimento de Fala. |
| `diarize --engine offline --audio <faixa.caf> --out <pasta>` | Diarização offline do FluidAudio (segmentação Pyannote Community-1, embeddings WeSpeaker, agrupamento VBx). |
| `score <resultado.json>… --roteiro fixtures/roteiro.json` | Tabela com WER normalizado, S/D/I, acerto de nomes e termos, fator de tempo real, memória e tamanho. A referência é o `.txt` ao lado do áudio. |
| `score-diar --hyp <faixa.diar-*.json> --truth <verdade.json>` | Grupos achados e tempo de fala no grupo certo, sobreposição fora da conta. |

`scripts/rodar-tudo.sh` percorre todos os motores e faixas, um por vez, e pula o que já tem resultado.

## Áudio sintético

`scripts/gerar-audio.py` monta as faixas a partir do roteiro falado de [PROVAS.md](../../docs/PROVAS.md) com as vozes `say` em pt-BR (Luciana, Eddy e Grandma): 1 voz, 3 vozes em turnos alternados, uma faixa longa (10 min) para tempo e memória, uma de sobreposição, e uma variante com ruído de cada. Ficam em `~/TimbroProvas/A2/sintetico/`, fora do git, junto com a transcrição de referência e o gabarito de quem falou quando. `fixtures/roteiro.json` guarda o roteiro e a lista de nomes e termos que a prova conta.

Voz sintética é um piso otimista. Serve para eliminar candidatos e medir custo, não para decidir.

## Modelos fora do repositório

| Motor | Onde ficam os pesos |
|---|---|
| WhisperKit | `~/TimbroProvas/modelos/whisperkit` |
| FluidAudio (Parakeet e diarização) | `~/Library/Application Support/FluidAudio/Models` |

## Swift 6 e dependências

O alvo executável compila em modo Swift 5 (`swiftLanguageMode(.v5)`): é um spike descartável e os tipos do WhisperKit e do FluidAudio não são todos `Sendable`. O núcleo de pontuação (`EnginesCore`) segue Swift 6 estrito.

A dependência do FluidAudio usa o trait `Diarizer`, que corta os backends de voz (TTS), mas o SwiftPM ainda baixa o binário `NemoTextProcessing`, e nesta máquina esse download trava em 0 byte (o `curl` baixa em 3 s). Contorno que funcionou, tudo fora do repositório:

1. `git clone --depth 1 --branch 0.18.5 https://github.com/FluidInference/FluidAudio ~/TimbroProvas/modelos/codigo/FluidAudio`.
2. `swift package config set-mirror --original https://github.com/FluidInference/FluidAudio --mirror ~/TimbroProvas/modelos/codigo/FluidAudio` (grava em `.swiftpm/`, ignorado pelo git).
3. Baixar `NemoTextProcessing.xcframework.zip` da release v0.3.4 de `FluidInference/text-processing-rs` com `curl`, conferir o SHA-256 (`fdfebc5c…be851`) e descompactar em `.build/artifacts/fluidaudio/NemoTextProcessing/`.
4. Registrar esse artefato em `.build/workspace-state.json` (`artifacts`, com `kind: {"xcframework": {}}`, `source` remoto com URL e checksum, `targetName` e `path`) para o SwiftPM não tentar baixar de novo.

Num Mac em que o download funciona, nada disso é preciso: `swift build -c release` basta.
