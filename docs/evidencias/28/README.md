# Ticket 28 · Transcrição durante a gravação

Evidência de 03/12/2026, num MacBook Pro com Apple Silicon, macOS 27.2, build Debug.
Nenhum som foi tocado, nenhum microfone aberto e nenhuma sessão real aberta: o áudio é sintético
(`~/TimbroProvas/A2/sintetico`, fora do git) e entra direto no código.

## O que mudou

Com o motor da Apple, cada faixa é transcrita enquanto grava. Ao parar, só faltam o fim da última
janela, a separação de vozes, a montagem e a exportação.

| Peça | Onde |
|---|---|
| O gravador entrega o que escreveu, com a posição de cada trecho | `Capture/TrackRecorder.swift` (`TrackAudio`) |
| Fila limitada que nunca bloqueia, descarta o mais antigo e marca a perda | `Processing/LiveAudio.swift` |
| Um ator por faixa: trechos finais, marca, prazos | `Processing/LiveTranscriber.swift` |
| `SpeechAnalyzer.start(inputSequence:)` | `Processing/AppleSpeechTranscriber.swift` |
| Recorte do resto da faixa e emenda sem repetir | `Processing/TrackTail.swift` |
| `transcricao-parcial.json` | `Session/PartialTranscript.swift` |
| Criação, ponto de salvamento, fim, recuperação | `Session/Session.swift` |
| Interruptor `processing.liveTranscription` | `Settings/Preferences.swift` |
| Ganchos do modo falso (`TIMBRO_FAKE_LIVE`, `TIMBRO_FAKE_AUDIO`) | `App/Sources/Timbro/DebugFakes.swift` |

## APIs conferidas no SDK instalado

Do `.swiftinterface` do Speech: `SpeechAnalyzer.start(inputSequence:)`,
`finalizeAndFinishThroughEndOfInput()`, `cancelAndFinishNow()`, `AnalyzerInput(buffer:)`,
`SpeechTranscriber.Result.resultsFinalizationTime`, e os formatos compatíveis (8 e 16 kHz, Int16
mono).

**Diferença para o desenho do ticket:** o `AnalyzerInputConverter` só existe no macOS 27
(`anyAppleOS 27`), e o app roda no 26. A conversão de Float32 para Int16 é um `AVAudioConverter`
próprio, amostra por amostra (`convert(to:from:)`). Pela API de blocos, o conversor segurava áudio
entre uma chamada e outra e o motor recusava a entrada ("Audio input timestamp overlaps or precedes
prior audio input"). Os buffers vão sem horário explícito: o motor os conta em sequência, como o
arquivo.

## Achado: áudio sem nenhum quadro prendia o motor para sempre

Uma rodada deste teste travou com 0% de CPU: a recuperação tinha recortado um resto vazio. Isolando,
o `SpeechAnalyzer` **nunca termina** quando não recebe nenhum quadro de áudio, tanto pelo arquivo
(o código que já estava na `main`) quanto ao vivo. Com um quadro já termina.

- **Onde podia acontecer no app:** uma faixa em que nada chegou, como uma queda nos primeiros
  instantes da gravação. A recuperação ficaria em "transcrevendo" para sempre. É raro, e já era
  assim antes deste ticket.
- **Correção:** uma faixa com zero quadros sai sem fala, sem chamar o motor; ao vivo, se a gravação
  acaba antes do primeiro trecho, o motor recebe 10 ms de silêncio. Testes:
  `EmptyTrackTests` (no `make test`) e `emptyAudioEnds` (opcional, motor de verdade). Os dois
  estouravam o limite de 1 minuto antes da correção.

## Achado: a faixa que alcançava depois ficava fora do ponto de salvamento

O `make test` inteiro, com a máquina cheia, reprovou a recuperação depois de `kill -9`. A regra de
quando gravar a parte salva olhava a faixa **mais adiantada**: quando uma faixa alcançava depois da
outra, o avanço dela não contava, e só o tempo de gravação (15 s) a levava ao disco. Numa reunião de
verdade o tempo sempre anda, então a perda possível ficava em até 15 s a mais; no teste, com o
relógio parado, nunca era salva. Agora cada faixa conta a própria parte. Teste que reprovava antes
(a reunião parava coberta aos 15 s): `aTrackThatCatchesUpLaterIsSavedToo`. Depois da correção, a
suíte da sessão passou 6 vezes seguidas em menos de 2 s (antes, a recuperação gastava os 30 s de
folga quando falhava).

## Qualidade: ao vivo contra por arquivo

O teste opcional `RealLiveTranscriptionTests` grava cada faixa sintética pelo `TrackRecorder` (em
pedaços de 100 ms, como o gravador entrega), com o ao vivo ligado no mesmo gravador, e depois
transcreve o CAF gravado pelo caminho de antes.

| Faixa sintética | WER ao vivo | WER por arquivo | Palavras diferentes | Maior desvio de tempo |
|---|---:|---:|---:|---:|
| 1 voz (79 s) | 7,69% | 7,69% | 0 | 0 ms |
| 1 voz com ruído | 10,06% | 10,06% | 0 | 0 ms |
| 3 vozes (77 s) | 17,16% | 17,16% | 0 | 0 ms |
| 3 vozes com ruído | 20,12% | 20,12% | 0 | 0 ms |
| longa (625 s) | 7,10% | 7,10% | 0 | 0 ms |

Texto e tempos idênticos, palavra por palavra. O WER é o do motor da Apple (o mesmo da Prova A2,
17,2% e 20,1% nas de 3 vozes): o ticket não melhora nem piora o motor, só muda quando ele trabalha.

As medidas de qualidade, emendas, espera e CPU são de antes da correção do ponto de salvamento
(acima), que só muda quando a parte salva vai ao disco. Os testes, o lint e o fluxo no app rodaram
depois dela.

**O ruído do motor.** Com a máquina quieta, um `SpeechAnalyzer` de cada vez, o resultado é
determinístico: o caminho por arquivo duas vezes, e o ao vivo, deram o mesmo texto byte a byte. Dois
analisadores ao mesmo tempo, em qualquer combinação (arquivo com arquivo, ao vivo com ao vivo), ou
outro trabalho pesado ao lado, mudam até 2% das palavras e alguns tempos, **também no caminho por
arquivo** (o WER por arquivo da faixa de uma voz foi de 7,7% a 8,9% entre rodadas). Numa faixa de
625 s, duas leituras do arquivo em paralelo diferiram em 18 a 21 palavras de 1.340, e o ao vivo do
arquivo, em 13 a 18. O WER não anda para um lado só. Por isso o teste lê o arquivo duas vezes e
registra o que as duas leituras mudam entre si, e a suíte é serializada: rodadas em que dois testes
caíram em paralelo reprovaram por isso e foram descartadas.

**Em tempo real, as duas faixas ao mesmo tempo** (spike descartável, a faixa longa entregue duas
vezes em paralelo no ritmo de uma reunião, 625 s): WER 8,14% e 7,84%, contra 7,99% do caminho por
arquivo sozinho, com 16 e 17 palavras diferentes. Cai dentro da variação de dois analisadores por
arquivo.

No teste, as duas faixas ao vivo ao mesmo tempo (a longa e a de 3 vozes) deram, somadas, o mesmo WER
das leituras por arquivo uma de cada vez: 8,22%. Por faixa, 7,17% contra 7,10% (10 palavras
diferentes) e 16,57% contra 17,16% (4).

## Pausa e queda

200 s da faixa longa pelo gravador, com pausa de 60 a 90 s e queda da fonte de 120 a 135 s: a faixa
gravada tem 170,0 s, e o ao vivo e o caminho por arquivo dão o mesmo texto, com 0 palavra diferente e
0 ms de desvio em 333 palavras.

Na `Session`, com o transcritor roteirizado: pausar, retomar e uma queda de fonte deixam os mesmos
tempos nos dois caminhos (`SessionLiveTranscriptionTests`).

## Recuperação: a emenda

Depois de um `kill -9`, a faixa é a parte salva mais a transcrição de um recorte que começa 1 s
antes da marca, sem as palavras que caem antes dela (`TrackTail`). O teste simula a queda em 21
marcas da faixa longa (cada segundo ponto de salvamento do motor, mais uma a 0,3 s do fim), com
recuos de 0, 1 e 2 s, e compara com a leitura do arquivo inteiro:

| Recuo | Emendas limpas | Repetida, perdida ou trocada na costura | WER pior da recuperação (arquivo inteiro: 7,10%) |
|---|---:|---:|---:|
| 0 s | 21 de 21 | 0 | 7,99% |
| 1 s (o do app) | 21 de 21 | 0 | 7,54% |
| 2 s | 21 de 21 | 0 | 7,40% |

- **Na costura:** em todas as marcas, a parte salva é o começo exato da leitura do arquivo inteiro,
  e as primeiras palavras que o resto traz são as que o arquivo inteiro tem depois da marca. Nada se
  repete nem se perde.
- **No meio do resto:** o motor muda cerca de 4% a 6% das palavras quando começa a ouvir de outro
  ponto, mesmo com áudio idêntico (o recorte é cópia exata, amostra por amostra). Com a marca aos
  18 s, são 80 palavras diferentes em 1.340; aos 599 s, 2. O WER fica a no máximo 0,44 ponto do
  arquivo inteiro com o recuo de 1 s, dentro do critério. Não há como um recorte repetir letra por
  letra o que a leitura inteira teria dito.

## Espera depois de parar

`waitAfterStopping` grava 30 min em duas faixas pela `Session` de verdade (faixa sintética de 1 h),
com o motor da Apple e o modelo real de vozes, entregando o áudio 40 vezes mais depressa que o tempo
real, e mede do `stop` ao documento exportado. Build Debug de teste.

| 30 min, duas faixas | Do parar ao documento | Transcrição | Separação de vozes | Montar e exportar | Faixas lidas do disco |
|---|---:|---:|---:|---:|---:|
| Antes (só ao parar) | 49,4 s | 25,0 s | 24,3 s | 0,1 s | 2 |
| **Ao vivo (padrão)** | **23,5 s** | **0,1 s** | 23,4 s | 0,1 s | 0 |

Uma segunda rodada deu 48,1 s e 23,9 s.

- **A espera pela transcrição acabou** (25 s para 0,1 s). O que sobra é quase só a separação de
  vozes, que continua depois de parar porque precisa da faixa remota inteira. Ela não está neste
  ticket.
- **Em reunião longa, a espera não cai para segundos.** A separação de vozes levou 23 a 24 s para
  30 min de faixa e cresce com a reunião. As reuniões reais de antes levaram 17 s (9 min 40 s),
  2 min 2 s (1 h 30) e 3 min 42 s (2 h 35). Pela proporção desta medida (metade transcrição, metade
  vozes), a de 1 h 30 deve passar a cerca de 1 min, e a de 2 h 35, a cerca de 2 min. **É uma
  estimativa**: a primeira reunião real é que mede.
- No build Release a separação pode ser mais rápida (a Prova A2 mediu 12 s por hora, com outra
  ferramenta). Não medi.

## CPU

`medir-cpu.sh` grava duas faixas numa cópia isolada com o motor da Apple **de verdade**, alimentado
em tempo real por faixas sintéticas com fala o tempo todo (o pior caso), e mede o tempo de CPU numa
janela de 60 s depois de 30 s de aquecimento. Resultado em [cpu.txt](cpu.txt), em % de um núcleo
(Apple M5, 10 núcleos, build Debug):

| Gravação | App | Serviço de fala do sistema | Juntos |
|---|---:|---:|---:|
| Ao vivo desligado (antes), 1ª e 2ª rodadas | 4,7% e 4,9% | não abre | 4,7% e 4,9% |
| **Ao vivo (padrão)**, 1ª e 2ª rodadas | 5,2% e 3,8% | 3,2% e 2,8% | **8,4% e 6,6%** |

- **O custo do ticket é de 2 a 4 pontos de um núcleo**, bem abaixo dos 15% do critério. A diferença
  do app sozinho fica dentro do ruído; o que aparece a mais é o serviço de reconhecimento
  (`localspeechrecognition`), um processo, com 93 a 171 MB residentes.
- O trabalho no Neural Engine não entra nessa conta (veja "Não verificado").

## Fluxo no app (cópia isolada)

`verificar-fluxo.sh` roda numa cópia do Timbro com outro executável, identificador e prefixo de
depuração, `--fake-session` e o motor ao vivo falso. Resultado em
[fluxo-com-falsos/resultado.txt](fluxo-com-falsos/resultado.txt):

Todos os cenários passaram, sem falha:

| Cenário | O que o app fez |
|---|---|
| A · ao vivo, com pausa | A parte salva aparece durante a gravação; pausar guarda o que já está finalizado; ao parar, nenhuma faixa é lida do disco, o `.md` sai com os trechos ao vivo e a parte salva some |
| B · `kill -9` | Reabre oferecendo **Recuperar**; lê do disco só o resto (`microfone-restante.caf`, `remota-restante.caf`); cada trecho salvo sai uma vez; recortes e parte salva somem |
| C · interruptor desligado | Nada ao vivo; ao parar, as duas faixas inteiras, como antes |
| D · o motor ao vivo falha | As duas faixas inteiras |
| E · parte salva corrompida | As duas faixas inteiras |
| F · interruptor desligado antes de reabrir | A parte salva é ignorada; as duas faixas inteiras |
| G · log | Diz o caminho de cada faixa; o texto das falas não aparece, e o erro do motor é privado |

O motor por arquivo do modo falso devolve sempre as mesmas frases inventadas, com horários fixos
dentro do recorte. Por isso o exemplo da recuperação
([exemplo-recuperada.md](fluxo-com-falsos/exemplo-recuperada.md)) tem falas além dos 10 s gravados.

## Testes

- [`make-test.txt`](make-test.txt): `make test` inteiro, com 981 testes Swift em 123 suítes (os
  opcionais ficam pulados) e 392 da extensão (2 pulados). Antes do ticket eram 950 em 117.
- [`make-lint.txt`](make-lint.txt): `make lint`.
- `SessionLiveTranscriptionTests` cobre ao parar, pausa, queda, atraso da fila, falha e motor que não
  termina, o interruptor, o motor congelado, os pontos de salvamento e a recuperação depois de
  `kill -9` (parte salva, corrompida, de outro idioma ou esquema, com a marca além do áudio, e o
  resto que não transcreve).
- `LiveAudioTests` cobre a fila, a emenda e o recorte; `EmptyTrackTests`, a faixa sem áudio.
- Opcionais, com o motor de verdade (`RealLiveTranscriptionTests`):

  ```bash
  DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer TIMBRO_LIVE_AUDIO=~/TimbroProvas/A2/sintetico TIMBRO_LIVE_OUT=<pasta> TIMBRO_LIVE_DIARIZATION_MODELS=~/Library/Application\ Support/FluidAudio/Models swift test --package-path Packages/TimbroKit --filter RealLive
  ```

## Interruptor

```bash
defaults write com.kauanbarateli.timbro processing.liveTranscription -bool false
```

Volta exatamente ao caminho de antes (testado na `Session` e no app, cenários C e F).
`defaults delete com.kauanbarateli.timbro processing.liveTranscription` religa.

## Parakeet: fica para depois

O Parakeet continua transcrevendo o arquivo ao parar. Motivos para não entrar neste ticket:

- **O ganho é pequeno.** Na Prova A2 ele faz 1 hora de áudio em 8 s, contra 26 s da Apple. A espera
  que motivou o ticket é a da Apple.
- **É outro algoritmo.** O `SlidingWindowAsrManager` do FluidAudio 0.18.5 corta e emenda janelas de
  um jeito diferente do `ChunkProcessor` que o caminho por arquivo usa e que a Prova A2 mediu. Sem
  repetir a medição de WER e emendas em pt-BR para ele, não há como prometer a mesma qualidade.
- **Fila sem limite.** A entrada dele é um `AsyncStream` sem política de descarte: o Timbro teria de
  pôr a sua antes, e o modelo ficaria carregado na memória durante a reunião inteira.

Se entrar, o desenho é o mesmo: um `StreamingTranscriber` sobre ele, `tokenUpdates` com
`stableTokenCount` como "final", e o `ParakeetSegmenter` nos tokens estáveis.

## Não verificado

- **A primeira reunião real com o recurso ligado é do Kauan:** o tempo depois de parar e a qualidade
  do texto.
- CPU e memória no build Release (o `--fake-session` só existe no Debug), uso do Neural Engine
  (`powermetrics` pede `sudo`) e consumo de bateria.
- Uma gravação de várias horas em tempo real. Os 30 min foram entregues 40 vezes mais depressa.

## Possíveis próximos passos

- **A separação de vozes passou a ser quase toda a espera.** Antes de mexer, medir no Release. Se
  continuar alta, o caminho é adiantar a segmentação e os *embeddings* durante a gravação e deixar só
  o agrupamento para depois de parar.
- O Parakeet ao vivo, como acima.
- O motor da Apple ainda ignora **Nomes e termos preferidos**, ao vivo e por arquivo (é assim desde
  antes deste ticket).
