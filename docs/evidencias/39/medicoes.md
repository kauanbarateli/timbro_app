# Ticket 39 · Medidas do corte de silêncio

Medido em 05/12/2026, antes de ligar qualquer coisa, num MacBook com Apple M5, 16 GB, macOS 27.2.1, em Release (`swift test -c release -Xswiftc -enable-testing`). **Ao mesmo tempo, outras três sessões compilavam e mediam no mesmo Mac** (carga média entre 7 e 12): os tempos valem para comparar lados medidos juntos, não como absolutos. WER, quanto sai e erro de tempo são do mesmo áudio e não dependem da carga.

## Método

- **Material, só sintético:** o do ticket 40 ([método](../40/medicoes.md#método)), mais faixas feitas para o corte: `mic-reuniao` (o microfone de quem quase só ouve, 531 s, com variantes com ruído e com fala baixa), `mic-uma-frase` (uma frase em 360 s), `pausas` (127 s, pausas de 0,3 a 8 s), `mic-calado` (300 s só de ruído de sala) e `mic-mudo` (180 s em zero).
- **Detector:** Silero VAD (`silero-vad-unified-256ms-v6.2.1`, do FluidAudio), em janelas de 256 ms, com dois limiares de entrada e saída: 0,5/0,35 e 0,3/0,15.
- **Corte:** o `SilenceCut` do app: margem de 300 ms antes da primeira fala e depois da última; pausa maior que 1 s vira 400 ms (200 ms de cada lado); o que sai é múltiplo de 80 ms (o quadro do Parakeet); rampas de 4 ms nas emendas.
- **União:** com o filtro do ticket 40 ligado, vale o que o detector achar no som filtrado ou no original.
- **Erro de tempo:** as palavras da transcrição do inteiro e do cortado (já levado ao tempo original pelo mapa), casadas pela maior subsequência comum; a diferença é a do começo de cada palavra. O máximo inclui pares casados errado pela subsequência, por isso a regra usa o percentil 95.
- **Reproduzir:** `--filter RealSilenceCutTests` e `--filter RealCutTimesTests`, com as variáveis de `RealPrep`.

## Quanto sai de cada tipo de faixa

Limiar 0,3/0,15, o escolhido. A fala perdida é a parte dos turnos da verdade que caiu fora da cópia.

| faixa | duração | sai | fala perdida (0,3/0,15) | fala perdida (0,5/0,35) |
|---|---|---|---|---|
| microfone de quem quase só ouve (`mic-reuniao`, 3 variantes) | 531 s | 81,6 a 81,9 % | 0,00 s | 0,00 s |
| uma frase em 6 min (`mic-uma-frase`) | 360 s | 98,8 % | 0,00 s | 0,00 s |
| microfone calado ou mudo (`mic-calado`, `mic-mudo`) | 300 e 180 s | **tudo: não vai ao motor** | — | — |
| fala com pausas longas (`pausas`) | 127 s | 37,2 % | 0,18 s | 0,41 s |
| faixa da reunião sem eco (`eco/r-remota`, `eco/n-remota`) | 77 e 51 s | 33,6 a 40,0 % | 0,03 a 0,13 s | 0,09 a 0,13 s |
| fala quase contínua (`a2/longa`, `a2/hora`, `filtro/*`) | 52 s a 63 min | 0 a 2,1 % | 0,00 a 0,07 s | 0,00 a 0,24 s |

O limiar 0,3/0,15 perde menos fala que o 0,5/0,35 e corta quase o mesmo. A união com o som filtrado quase não muda nada: só importa se o filtro estiver ligado.

## WER

Soma dos erros sobre a soma das palavras de cada conjunto.

| motor | conjunto | inteiro | cortado | cortado com união |
|---|---|---|---|---|
| Ultra | microfone | 4,4 % (30/684) | 4,1 % (28/684) | 4,1 % |
| Ultra | uma frase | 11,1 % (1/9) | 11,1 % | 11,1 % |
| Ultra | pausas | 7,7 % (13/169) | 7,7 % | 7,7 % |
| Ultra | longa | 3,1 % (42/1352) | 2,9 % (39/1352) | 2,9 % |
| Ultra | limpo | 3,3 % (19/574) | **4,0 % (23/574)** | 4,0 % |
| Ultra | degradado | 5,4 % (143/2634) | 5,5 % (144/2634) | 5,5 % |
| Apple | microfone | 4,7 % (32/684) | **5,7 % (39/684)** | 5,7 % |
| Apple | uma frase | 0,0 % (0/9) | 0,0 % | 0,0 % |
| Apple | pausas | 17,8 % (30/169) | 15,4 % (26/169) | 16,6 % |
| Apple | longa | 7,1 % (96/1352) | 7,0 % (94/1352) | 7,0 % |
| Apple | limpo | 15,0 % (86/574) | 13,9 % (80/574) | 13,9 % |
| Apple | degradado | 17,2 % (454/2634) | 17,4 % (457/2634) | 17,2 % |

Faixas caladas e mudas: lendo-as inteiras, nenhum dos dois motores escreveu palavra alguma neste material. O ganho delas é de tempo e de custo, não de invenção evitada.

## Erro de tempo depois do mapa

Nas faixas do WER (os seis conjuntos), depois da correção abaixo:

| motor | corte | palavras casadas | p50 | p95 | p99 | máximo |
|---|---|---|---|---|---|---|
| Ultra | silero | 5374 | 0 ms | **80 ms** | 160 ms | 240 ms |
| Apple | silero | 5063 | 20 ms | **80 ms** | 500 ms | 3,66 s |

A união com o som filtrado dá os mesmos percentis.

**O que a medida achou e a construção corrigiu.** Na primeira medida, o máximo era 17,4 s no Ultra e 96,4 s na Apple. Os saltos eram do mapa: o motor puxa o começo de uma palavra para dentro da pausa de 400 ms, ela caía no pedaço anterior e o começo voltava à fala de antes do corte. Exemplo: em `mic-reuniao`, “certo”, lido na cópia de 17,16 a 18,36 s, virava 34,84 s em vez de 44,34 s. Agora cada palavra fica no pedaço em que passa mais tempo e não atravessa a parte cortada (teste “a palavra que o motor puxa para dentro da pausa não salta a parte cortada”). Os percentis 95 e o WER são os mesmos antes e depois.

**O resto é do motor.** Em sete faixas (`RealCutTimesTests`), empurrar o áudio 1,28 s, sem cortar nada, já muda os tempos:

| motor | lado | palavras casadas | p50 | p95 | p99 | máximo |
|---|---|---|---|---|---|---|
| Ultra | cortado | 2473 | 0 ms | 80 ms | 160 ms | 240 ms |
| Ultra | só empurrado, sem corte | 2493 | 0 ms | 80 ms | 80 ms | 240 ms |
| Apple | cortado | 2339 | 20 ms | 220 ms | 572 ms | 3,66 s |
| Apple | só empurrado, sem corte | 2340 | 20 ms | 140 ms | 740 ms | 1,94 s |

O limite de 50 ms da regra está abaixo do ruído dos dois motores (o Ultra tem quadros de 80 ms). Sobraram cinco pares da Apple a mais de 1 s, todos em palavras que ela estica por vários segundos ou casadas com outra ocorrência.

## Fala perdida na faixa com pausas, turno a turno

A única perda que não era zero em `pausas` com o limiar 0,3/0,15 são 0,18 s em 12 turnos (0,10 s no turno 5, um “Sim.” de 0,84 s). A energia da faixa mostra que a fala do “Sim.” vai de 53,20 a 53,70 s e que o resto do turno anotado é silêncio a −65 dBFS: **o que o corte tira ali é silêncio**. O Ultra deixa de escrever esse “Sim.” na cópia (com o Silero e com a união), com o áudio dele inteiro na cópia: é o motor, não o corte. **Não entra um segundo detector por energia.**

## Tempo depois de parar (Ultra)

Inteiro contra preparo mais motor na cópia, A/B intercalado no mesmo processo, três vezes (a ordem se inverte na segunda). Carga média entre 5,5 e 9,7.

| faixa | duração | sai | inteiro (s) | preparo + motor na cópia (s) |
|---|---|---|---|---|
| `mic-reuniao` | 531 s | 81,9 % | 4,06 · 8,19 · 5,77 | **1,28 · 1,51 · 1,20** |
| `pausas` | 127 s | 37,2 % | 0,70 · 1,24 · 0,82 | 0,80 · 1,09 · 0,52 |
| `a2/longa` | 625 s | 1,2 % | 2,51 · 3,10 · 2,07 | 3,24 · 5,40 · 2,87 |
| `a2/hora` | 3753 s | 1,2 % | 12,7 · 14,9 · 21,3 | 23,5 · 19,5 · 23,4 |

O preparo (o Silero na faixa inteira) custa de 1 a 1,9 ms por segundo de áudio, de CPU quase igual ao tempo: cerca de 4 a 5 s por hora de faixa. O corte só paga quando a faixa é quase toda silêncio (o microfone de quem ouve: de 6 s para 1,3 s). Numa faixa de fala contínua, o tempo depois de parar **aumenta** pelo custo do detector.

## Nuvem (só pela duração)

Nenhuma chamada real. A AssemblyAI cobra pela duração do áudio, então a economia é a parte que sai:

| faixa de uma hora | sai | minutos poupados | a US$ 0,16 por hora de faixa (ticket 34, sem termos) |
|---|---|---|---|
| microfone de quem quase só ouve | cerca de 82 % | cerca de 49 min | cerca de US$ 0,13 |
| microfone calado ou mudo | 100 % (nem sai um pedido) | 60 min | cerca de US$ 0,16 |
| faixa da reunião com pausas (`eco/*-remota`) | 34 a 40 % | 20 a 24 min | cerca de US$ 0,06 |
| fala quase contínua | 1 a 2 % | cerca de 1 min | menos de US$ 0,01 |

## No `make eval` (corpus do ticket 36)

Feito depois da decisão, quando o `make eval` entrou na `main`: a variante `corte` usa o mesmo `AudioPreparation` do app no corpus sintético inteiro (cerca de 57 min de reunião), 1 repetição, Parakeet Ultra e Apple por arquivo, Release. A rodada completa, com todos os preparos, entra com o ticket 41, em `docs/evidencias/41/eval/`.

| | Ultra sem corte | Ultra com corte | Apple sem corte | Apple com corte, antes da correção | Apple com corte |
|---|---|---|---|---|---|
| WER das duas faixas (microfone) | 11,7 (18,7) | 10,8 (17,7) | 22,9 (16,3) | 21,3 (15,1) | 21,3 (15,1) |
| falas na faixa certa, de 603 | 590 | 600 | 575 | **474** | 584 |
| falas na voz certa, de 603 | 541 | 550 | 531 | **436** | 541 |
| termos certos, de 347 | 94 | 100 | 37 | 37 | 37 |
| `longa`: voz certa, de 379 | 343 | 345 | 334 | **261** | 342 |

- **O que a medida achou:** o ticket media o WER e o erro de tempo por palavra, e não a atribuição das falas. Sem a pausa, a Apple escreve numa fala só o que se disse antes e depois dela; levada de volta inteira, a fala cobria o que o outro lado disse no meio. Agora ela se divide na parte cortada, pelo tempo das palavras; a que não atravessa o corte mantém o texto do motor. As palavras e os tempos delas não mudam, e o WER saiu igual.
- **WER por conjunto, contra sem corte:** pior no Ultra, `misto` +1,4, `numeros` +0,7, `limpo` e `degradado` +0,6; na Apple, `degradado` e `silencio` +0,6. Melhor: Apple, `misto` −7,4, `termos` −6,1, `limpo` −3,7. Pela mesma regra de antes (nenhum conjunto pior que 0,5 ponto), **continua desligado**.

## Decisão

Regra, fixada antes de medir: liga por padrão se o WER não piora mais que 0,5 ponto em nenhum conjunto **e** o erro de tempo (percentil 95 da diferença de começo) fica em até 50 ms.

| critério | resultado | passa? |
|---|---|---|
| WER, pior conjunto | Ultra, limpo: +0,7 ponto; Apple, microfone: +1,0 ponto | **não** |
| erro de tempo p95 | 80 ms no Ultra e na Apple | **não** |

**Construído e desligado por padrão** (`processing.audioPrep.silenceCut`). Quem ligar poupa, no microfone de quem quase só ouve, cerca de 80 % do áudio, com o Ultra e a nuvem; numa faixa de fala contínua o tempo depois de parar aumenta pelo custo do detector. A segunda medida do WER e dos tempos rodou com carga de 3 a 5.
