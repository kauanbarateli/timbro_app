# Ticket 33 · Separação de vozes durante a gravação

Evidência de 04/12/2026, num MacBook Pro com Apple Silicon (M5, 10 núcleos), macOS 27.2. Nenhum som
foi tocado, nenhum microfone aberto e nenhuma sessão real aberta: o áudio é sintético
(`~/TimbroProvas/A2/sintetico` e as faixas de 30 min montadas por [gerar-faixas.py](gerar-faixas.py)
em `~/TimbroProvas/33`, tudo fora do git).

Havia outras sessões rodando testes pesados na mesma máquina: as medidas foram feitas em pares, uma
logo depois da outra, e a carga está anotada.

## Para onde ia o tempo, por etapa (Release)

`swift test -c release`, teste opcional `RealDiarizationStages`, faixa remota de 30 min, duas
rodadas (carga de 8,4 a 6,0).

| Etapa | `montada30` (1807 s) | `nova30` (1801 s) |
|---|---:|---:|
| Carga dos modelos | 0,31 e 0,16 s | 0,10 e 0,10 s |
| Carga do áudio | 0,04 e 0,03 s | 0,03 e 0,03 s |
| **Preparar** (segmentação e embeddings, juntos) | **12,27 e 10,98 s** | **10,99 e 10,45 s** |
| · segmentação | 10,62 e 9,18 s | 9,79 e 9,08 s |
| · embeddings | 12,27 e 10,98 s | 10,99 e 10,45 s |
| Agrupar (total) | 0,48 e 0,42 s | 0,37 e 0,36 s |
| · AHC e VBx | 0,40 e 0,35 s | 0,30 e 0,29 s |
| **Soma** | **13,10 e 11,59 s** | **11,50 e 10,94 s** |

- **A inferência é 94% do tempo** (segmentação e embeddings andam juntos dentro do `prepare`); o
  agrupamento custa menos de 0,5 s, e carregar o modelo e o áudio, quase nada.
- Os 23,4 s do ticket 28 eram do build Debug. Em Release, a separação de 30 min leva de 11 a 13 s.
  A conta de Debug contra Release é do ticket 32.

Logo, adiantar a inferência para a gravação é o que corta a espera: não adianta mexer no agrupamento.

## O desenho e por quê

O `OfflineDiarizerManager` não deixa juntar pedaços: os campos do `PreparedDiarization` são internos
e o `prepare` precisa saber o tamanho do áudio no começo. O que é público é o resultado de cada
chamada, com os turnos e a impressão (embedding) média de cada voz. Por isso:

1. A faixa remota, que já passa por uma fila ao vivo, é cortada em **janelas de 180 s que repetem
   30 s**. Cada janela passa pelo separador offline inteiro, num gerenciador novo (os modelos saem
   da memória entre uma janela e outra), com lotes de 8 em vez de 32 na segmentação e nos
   embeddings: menos memória, mesmos turnos (ver "CPU e memória").
2. Cada janela devolve os turnos e a impressão de cada voz. Tudo vai para `vozes-parciais.json` na
   pasta da sessão.
3. Ao parar, só falta a última janela (de 90 a 240 s), a **ligação das vozes** entre janelas
   (`VoiceLinker`: agrupamento hierárquico das impressões, pesado pela fala) e a divisa no meio de
   cada repetição. O resultado é a mesma lista de `VoiceTurn`.

| Peça | Onde |
|---|---|
| Formato das janelas, o separador de uma janela e o fatiador | `Processing/VoiceWindows.swift` |
| O ator que ouve a faixa remota e separa cada janela | `Processing/LiveDiarizer.swift` |
| A ligação das vozes ao parar | `Processing/VoiceLinker.swift` |
| `vozes-parciais.json` e o que ele precisa ter para valer | `Session/PartialVoices.swift` |
| Criação, salvamento, fim, recuperação e recuos | `Session/Session.swift` |
| Uma janela pelo FluidAudio | `Processing/FluidAudioDiarizer.swift` |
| Separador falso por janelas, `pedidos-de-vozes.jsonl`, ações | `App/Sources/Timbro/DebugFakes.swift` |

**As regras da ligação** (limiar 0,7 de distância entre impressões normalizadas; 0,5 para juntar
duas vozes que uma janela já separou; voz com menos de 8 s numa janela entra na mais parecida até
1,0). Na faixa de 6 vozes, a distância entre impressões da mesma pessoa vai até 0,67 (p90 0,44), e
entre pessoas diferentes o p10 é 0,74: o limiar fica no meio.

**O formato da janela**: 180/30/90 foi o menor sem nenhuma perda nas faixas de 3 vozes (120 s
perde 0,13 ponto; 90 s, 1,01). Janela maior ajuda um pouco com muitas vozes parecidas (ver abaixo),
mas aumenta a espera, a memória e o que se perde num `kill -9`.

**Sem fork e sem trocar a versão** do FluidAudio (0.18.5).

## Qualidade: em janelas contra a faixa inteira (Release)

Teste opcional `RealLiveDiarization`, pela régua do ticket 09 (`VoiceScore`: fração da fala de uma
pessoa sozinha que caiu no grupo dela, quadros de 10 ms). `montada30` é a faixa longa montada com
trechos das de 3 vozes; `nova30`, falas novas das mesmas vozes.

| Faixa | Faixa inteira | **Janelas 180/30/90 (as do app)** | Diferença |
|---|---:|---:|---:|
| 3 vozes (77 s) | 3 grupos, 89,84% | 3 grupos, 89,84% | 0,00 |
| 3 vozes com ruído | 3 grupos, 89,78% | 3 grupos, 89,78% | 0,00 |
| 3 vozes com sobreposição | 3 grupos, 89,89% | 3 grupos, 89,89% | 0,00 |
| `montada30` (30 min, 3 vozes) | 3 grupos, 88,58% | 3 grupos, 88,59% | +0,01 |
| `nova30` (30 min, 3 vozes) | 3 grupos, 93,73% | 3 grupos, 93,73% | 0,00 |

**O critério passa**: mesmo número de grupos e perda zero nas cinco. Nas faixas curtas há uma janela
só, e o resultado é o da faixa inteira. Medido de novo no código final (lotes de 8 nas janelas):
os mesmos números, em todas as faixas, inclusive a de 6 vozes abaixo.

Outros formatos, nas duas faixas de 30 min (faixa inteira: 88,58% e 93,73%):

| Janela / repetição / última | `montada30` | `nova30` |
|---|---:|---:|
| 90/20/60 | 87,57% | 93,14% |
| 120/30/90 | 88,45% | 93,73% |
| **180/30/90** | **88,59%** | **93,73%** |
| 300/30/120 | 88,58% | 93,73% |
| 600/60/120 | 88,58% | 93,73% |

A varredura de 104 combinações de regras de ligação ([resumir-calibracao.py](resumir-calibracao.py))
passa nas cinco faixas com as janelas de 180 s em todas elas: as faixas de 3 vozes não distinguem
uma regra da outra, porque as vozes são bem separadas.

### Onde o desenho perde: muitas vozes parecidas

Faixa de estresse `nova6vozes` (30 min, 6 vozes sintéticas, com dois pares parecidos). **Não está no
critério do ticket**, mas é o aviso que importa para reunião grande:

| `nova6vozes` | Grupos | No grupo certo | Diferença |
|---|---:|---:|---:|
| Faixa inteira | 5 (de 6 pessoas) | 76,01% | |
| Janelas 90/20/60 | 4 | 55,52% | −20,5 |
| Janelas 120/30/90 | 4 | 57,79% | −18,2 |
| **Janelas 180/30/90** | **5** | **69,25%** | **−6,8** |
| Janelas 300/30/120 | 5 | 62,89% | −13,1 |
| Janelas 600/60/120 | 5 | 71,98% | −4,0 |

- A perda vem em boa parte **de dentro de cada janela**: com pouco áudio, o separador mistura numa
  mesma voz duas pessoas parecidas (pureza de 45 a 75% em algumas janelas). Uma ligação perfeita das
  mesmas janelas chegaria a 75,63%, mas só sabendo quem é quem; as impressões dessas vozes
  misturadas ficam perto de duas pessoas ao mesmo tempo.
- Numa réplica da ligação fora do app, sobre as mesmas janelas, outras regras (ligação média ou
  completa, limiar de 0,3 a 1,0) não passaram de 70,72%.
- O escape, se uma reunião com muita gente sair pior: desligar a transcrição ao vivo
  (`defaults write com.kauanbarateli.timbro processing.liveTranscription -bool false`) volta a tudo
  só ao parar, na faixa inteira. Ele desliga junto a transcrição ao vivo.

## Espera depois de parar (Release)

Teste opcional `RealLiveWaitTests`: a `Session` de verdade grava uma reunião sintética de 30 min em
duas faixas (microfone da faixa de uma hora, reunião `montada30`), com o motor da Apple e o modelo
real de vozes, entregando o áudio 20 vezes mais depressa que o tempo real, e mede do `stop` ao
documento exportado. Cada rodada é o par antes e depois, um logo depois do outro. A primeira bateria
foi antes dos lotes de 8 (carga de 7 a 10); a segunda, no código final (carga caindo de 12 a 2).

| 30 min, duas faixas, transcrição ao vivo | Antes (vozes só ao parar) | **Vozes durante a gravação** |
|---|---:|---:|
| 1ª bateria, rodada 1 | 17,0 s (vozes 16,8 s) | **1,8 s** (vozes 1,5 s) |
| 1ª bateria, rodada 2 | 15,7 s (vozes 15,3 s) | **2,1 s** (vozes 1,8 s) |
| Código final, rodada 1 | 15,2 s (vozes 15,0 s) | **0,9 s** (vozes 0,7 s) |
| Código final, rodada 2 | 7,1 s (vozes 6,9 s) | **1,0 s** (vozes 0,8 s) |

Em todas, as mesmas vozes: 3 grupos, 88,58% antes e 88,59% depois no grupo certo.

- **De 7 a 17 s, conforme a carga, para 1 a 2 s.** O que sobra é a última janela (de 90 a 240 s de
  áudio) e a ligação das vozes, que não custa nada perto dela.
- A parte que sobra **não cresce com a reunião**: numa reunião mais longa há mais janelas, todas
  separadas durante a gravação. Antes, a espera crescia junto (por proporção, numa reunião de
  2 h 30, de 35 s a mais de um minuto; estimativa).
- Entregando o áudio 20 vezes mais depressa que numa reunião, uma janela de 180 s tem 7,5 s para
  ser separada antes da seguinte; ela levou de 1 a 3 s. Em tempo real sobra muito mais folga.

## CPU e memória durante a gravação

[`medir-cpu.sh`](medir-cpu.sh) grava duas faixas numa cópia isolada, com o motor da Apple e o modelo
de vozes **de verdade**, alimentados em tempo real por faixas sintéticas com fala o tempo todo (o
pior caso), com a transcrição ao vivo nas duas rodadas. Mede 360 s depois de 30 s (duas janelas
inteiras). Build Debug (o app não otimizado: vale como teto), em [cpu.txt](cpu.txt), % de um núcleo:

| Gravação de 6,5 min | App | Serviço de fala | Juntos | Pico de memória do app | Do parar ao arquivo |
|---|---:|---:|---:|---:|---:|
| Vozes só ao parar (antes) | 3,1% | 2,0% | 5,2% | 285 MB ¹ | 7,4 s |
| **Vozes durante a gravação** (código final) | 6,3% | 3,1% | **9,3%** | **709 MB** | **2,7 s** |
| Vozes durante a gravação, lotes de 32 (antes da mudança) | 7,1% | 3,0% | 10,1% | 1043 MB | 3,9 s |

¹ Pico (`phys_footprint`) até parar: a separação da faixa inteira, que vem depois, não entra.

- **O custo é de cerca de 4 pontos de um núcleo** durante a gravação: cada janela é separada em poucos
  segundos, uma vez a cada 2 min 30 s. O trabalho no Neural Engine não entra nesta conta.
- **Memória:** entre uma janela e outra o app volta a ocupar pouco (residente em 107 MB no fim), e
  separar uma janela o leva a **709 MB** por alguns segundos. A separação da faixa inteira ao parar,
  que as janelas substituem, passa disso (abaixo).
- A gravação não perde áudio por causa disso: o separador corre em prioridade baixa e recebe o áudio
  por uma fila própria, que nunca bloqueia o gravador.

Só o separador, em Release, numa faixa de 30 min ([`medir-memoria.sh`](medir-memoria.sh),
[memoria.txt](memoria.txt), código final):

| Separação de 30 min | Pico de `phys_footprint`, 2 rodadas |
|---|---:|
| Faixa inteira, ao parar (antes) | 810 e 820 MB |
| Janelas de 180 s com os lotes do arquivo (32), mesmo roteiro, antes da mudança | 964 e 963 MB |
| **Janelas de 180 s com lotes de 8 (o do app)** | **534 e 530 MB** |

De onde vinha o pico: um teste temporário (não ficou no repositório) separou 6 janelas seguidas, uma
variante por processo, duas rodadas. Gerenciador novo por janela com lote 32: 829 e 823 MB. Um
gerenciador só, reaproveitado: 856 e 985 MB. Gerenciador novo com **lote 8 na segmentação e nos
embeddings: 555 e 560 MB, no mesmo tempo por janela (1,5 a 3 s) e com turnos idênticos** nas três
variantes. A faixa inteira continua com os lotes de antes: a mudança é só das janelas.

## Voltar à faixa inteira

Sempre que a parte ao vivo não serve, a separação lê o arquivo, como antes:

- a fila ao vivo perdeu blocos;
- uma janela falhou (inclusive sem o modelo instalado);
- a parte final não terminou em 3 minutos;
- a transcrição ao vivo está desligada (`processing.liveTranscription`);
- a sessão foi recuperada sem janelas salvas, ou o `vozes-parciais.json` não vale (corrompido,
  outro formato de janela, fora da grade, depois do fim da faixa).

Depois de um `kill -9` com janelas salvas, elas valem: só o que vem depois delas é separado, lido do
arquivo. Testes no `make test`: `SessionLiveDiarizationTests` (com a suíte do que a recuperação
aceita do arquivo), `LiveDiarizerTests` e `VoiceLinkerTests`.

O `vozes-parciais.json` guarda as impressões das vozes: some da pasta da sessão assim que o
documento fica pronto, aproveitado ou não. Um [exemplo](fluxo-com-falsos/exemplo-vozes-parciais.json)
com as vozes falsas.

## Fluxo no app (cópia isolada)

[`verificar-fluxo.sh`](verificar-fluxo.sh) roda numa cópia do Timbro com outro executável,
identificador e prefixo de depuração, `--fake-session`, o separador falso (janelas de 12 s que
repetem 2) e `kill -9` pelo PID. Resultado em
[fluxo-com-falsos/resultado.txt](fluxo-com-falsos/resultado.txt): **todos passaram, sem falha**.

| Cenário | O que o app pediu ao separador |
|---|---|
| A · ao vivo | Duas janelas durante a gravação; ao parar, só a do fim (de 6 s). A faixa inteira nunca |
| B · `kill -9` com 2 janelas salvas | Ao recuperar, uma janela com o resto do arquivo. A faixa inteira nunca |
| C · `kill -9` antes da 1ª janela | A faixa inteira |
| D · uma janela falha | `janela`, depois a faixa inteira ao parar |
| E · `processing.liveTranscription` desligado | Nada em janelas; a faixa inteira, como antes |
| F · `vozes-parciais.json` corrompido | A faixa inteira; o arquivo ruim some depois |
| G · log | Diz o caminho tomado; o erro do separador é privado, sem texto das falas nem impressões |

## Testes

- `make test` e `make lint` passam ([make-test.txt](make-test.txt), [make-lint.txt](make-lint.txt)):
  1080 testes do `TimbroKit` em 135 suítes (28 novos em 4 suítes), 392 da extensão e os dois
  roteiros de instalação.
- Os testes dos tickets 09, 14 e 28 continuam passando. O opcional do ticket 09 com o modelo real
  (`RealDiarizationTests`) também. O replay com a gravação real do ticket 14
  (`AttributionRealReplayTests`) não roda nesta máquina: `~/TimbroProvas/B` não tem um cenário
  completo, e a falha é a da lista de cenários vazia, antes de qualquer código deste ticket. O replay
  sintético, no `make test`, passa, e a atribuição não mudou.
- **Dois testes antigos sensíveis a tempo ganharam folga, sem mudar o que verificam.** Os testes de
  `Session` disputam a thread principal, e com mais testes a suíte inteira estourava o prazo curto
  de "disco abaixo de 200 MB" (ticket 07, espera de 3 s) e de "quando o transcritor não acompanha"
  (ticket 28, menos de 4 s). O primeiro passou a esperar até 30 s; no segundo, o prazo do motor
  travado foi a 60 s e o limite a 30 s, de modo que o teste ainda falha se parar esperar o motor. As
  gravações dos testes novos também foram encurtadas.
- Depois da folga: cinco pares de rodadas da suíte inteira, com e sem os testes novos, passaram nas
  dez (5,3 a 6,1 s com eles, 4,1 a 4,3 s sem). Numa outra rodada, com outra sessão compilando ao
  mesmo tempo, falhou uma vez o teste da ponte "o app fecha com a ponte ligada" (ticket 03, prazos
  de 3 s com socket de verdade), que este ticket não toca e que passou em todas as outras.

Para repetir os testes opcionais deste ticket (modelo real, em Release):

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
TIMBRO_LIVEDIAR_MODELS="$HOME/Library/Application Support/FluidAudio/Models" \
TIMBRO_LIVEDIAR_AUDIO="$HOME/TimbroProvas/33/montada30.caf:$HOME/TimbroProvas/33/nova30.caf" \
swift test -c release -Xswiftc -enable-testing --package-path Packages/TimbroKit --filter RealLiveDiarization
```
