# 39 · Corte de silêncio antes do motor

**Status:** feito

Contexto: [especificação](../ESPECIFICACAO.md) (seções 4.1 e 7) · [estudo do VoxtMini](../estudos/voxtmini.md) (seções 2.2 e 4) · [ticket 28](28-transcricao-durante-a-gravacao.md) · [ticket 33](33-separacao-de-vozes-durante-a-gravacao.md) · [ticket 34](34-motor-na-nuvem-opcional.md) · [ticket 40](40-filtro-e-nivelamento.md) · [backlog](../BACKLOG.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** Numa reunião, a faixa do microfone fica em silêncio boa parte do tempo, enquanto os outros falam. O Parakeet lê esse silêncio depois de parar, e a nuvem cobra por hora de áudio enviado.

**O que entrega.** Antes do motor de arquivo, as pausas longas saem de uma cópia da faixa. Um **mapa de tempo** devolve cada palavra e cada fala ao instante original. Uma faixa sem fala nenhuma não vai ao motor nem à nuvem.

## Desenho

- **Detecção de voz** pelo Silero VAD (`VadManager` do FluidAudio 0.18.5), com limiares baixos (entra em 0,3, sai em 0,15). Com o filtro do 40 ligado, a detecção roda no áudio filtrado e no original, e vale o que qualquer uma achar. Se a medida mostrar fala perdida, entra também um detector de energia na união: **não mostrou** (veja [medições](../evidencias/39/medicoes.md#fala-perdida-na-faixa-com-pausas-turno-a-turno)).
- **Corte, como o `Compact` do VoxtMini:** 300 ms antes do começo da fala e depois do fim; pausa de mais de 1 s vira 400 ms (200 ms de cada lado); pausa curta fica; rampas de 4 ms em cada emenda; menos de 500 ms de economia no total não corta. Nunca corta perto da fala.
- **Sem fala nenhuma** (as detecções concordam), a faixa não vai ao motor.
- **Grade do motor:** as partes removidas são múltiplos de 80 ms, o quadro do Parakeet, para o texto e os tempos saírem como sem corte.
- **Mapa de tempo:** os pedaços mantidos, em quadros da faixa. Cada palavra fica no pedaço em que passa mais tempo, e o fim não atravessa a parte cortada: o motor puxa o começo de uma palavra para dentro da pausa que sobrou. Uma fala que o motor juntou por cima de uma pausa cortada **se divide de volta nela**: sem a pausa, ele escreve numa fala só o que se disse antes e depois; devolvida inteira, ela cobriria o que o outro lado disse no meio.
- **Onde vale:** no caminho por arquivo (Parakeet, nuvem, o resto depois do ao vivo, a recuperação e **Transcrever de novo**) e na Apple por arquivo. O ao vivo não passa por aqui. A separação de vozes continua na faixa original.
- **Modelo:** o Silero (1.063.427 bytes) fica na pasta `Modelos` do app, em `silero-vad/`, e só sai da rede por ação explícita. Sem ele, não há corte, e o processamento nunca baixa (veja **O modelo**, abaixo).
- **Ligação:** `processing.audioPrep.silenceCut` (desligado por padrão).

**Bloqueado por.** 36 e 40 no [backlog](../BACKLOG.md); o 36 anda em outra sessão (mesma decisão do 40). **Trilha 1 · AFK · 1,5 dia.** **Toca:** `TimbroKit/Processing`, `Session.swift` (o ponto que entrega a faixa ao motor e o caminho da nuvem), `Processing/Cloud` (só o que vai ao serviço), `Preferences`, `DebugFakes.swift` e `dump-state`.

## O modelo

Os pesos de vozes (tickets 09 e 33) chegam por um botão em Configurações. O corte vem desligado, e este ticket não mexe na seção **Transcrição** (outra sessão a muda nos tickets 37 e 38). Por isso a ação explícita é um comando, que **é do Kauan**:

```bash
make modelos-preparo
```

Ele compila e roda `Timbro --baixar-modelos-de-preparo`, que baixa o Silero pela API do FluidAudio para a pasta `Modelos` do app e encerra sem abrir a interface. Agentes não o rodam. Se um dia o corte for ligado por padrão, o lugar natural é um botão com progresso na seção **Transcrição**, como o do modelo de vozes. Licença do Silero VAD: MIT.

## Medição (antes de construir) e regra, fixadas antes de medir

- **Material:** só sintético: as faixas da A2, as de `~/TimbroProvas/39/` (vozes novas, degradadas, faixas de microfone com minutos de silêncio, faixa calada) e faixas com pausas.
- **Medidas:** % de áudio poupado por tipo de faixa; tempo depois de parar com o Parakeet (preparo mais motor, A/B intercalado no mesmo processo, 3 repetições); variação do WER; erro de tempo; minutos de nuvem poupados (estimativa pela duração, sem chamar a nuvem).
- **Erro de tempo:** nas palavras que casam entre a transcrição cortada (já levada de volta) e a sem corte, o **percentil 95** da diferença de início, por motor; o máximo é relatado. A exatidão do mapa em si é testada à amostra.
- **Regra:** liga por padrão se o WER **não piora mais que 0,5 ponto em nenhum conjunto** e o erro de tempo fica **em até 50 ms**. Senão, fica construído e desligado.

## Critérios de aceite

- [x] As medições ficam em [docs/evidencias/39/medicoes.md](../evidencias/39/medicoes.md).
- [x] O corte e o mapa têm testes: pausas longas e curtas, margens, rampas, economia mínima, faixa sem fala, volta exata à amostra, falas e palavras mapeadas, a fala dividida na parte cortada.
- [x] Parakeet, nuvem, resto depois do ao vivo e recuperação usam o corte quando ligado; vozes na faixa original.
- [x] Faixa sem fala não vai ao Parakeet nem à nuvem.
- [x] Sem o modelo, não há corte nem download.
- [x] Modo falso, roteiros, `dump-state` e `pedidos-ao-motor.jsonl` dizem o que o corte poupou.
- [x] `make test` e `make lint` passam.

## Resultado (05/12)

- **Medida:** não passou. O WER piora 0,7 ponto no conjunto limpo com o Parakeet Ultra e 1,0 ponto no microfone com a Apple (o limite era 0,5), e o erro de tempo no percentil 95 é de 80 ms nos dois motores (o limite era 50 ms, abaixo do ruído deles: só empurrar o áudio, sem cortar, já dá 80 ms no Ultra e 140 ms na Apple). **Construído e desligado por padrão.**
- **Quanto poupa:** no microfone de quem quase só ouve, cerca de 80 % do áudio; faixa calada, tudo; faixa da reunião com pausas, 34 a 40 %; fala quase contínua, 0 a 2 %. Fala perdida do corte: quase nenhuma (0,18 s em 12 turnos na pior faixa, e é silêncio anotado como fala).
- **Tempo depois de parar (Ultra):** cai de 4 a 8 s para 1,2 a 1,5 s numa faixa de 9 min de microfone quieto; numa de fala contínua, aumenta pelo custo do detector (1 a 1,9 ms por segundo de áudio).
- **Nuvem (estimativa pela duração, sem chamada):** cerca de US$ 0,13 por hora de microfone de quem só ouve, e US$ 0,16 por hora de faixa calada, que nem sai.
- **Correção achada pela medida:** o mapa levava para antes da parte cortada a palavra que o motor puxava para dentro da pausa (até 96 s de erro); corrigido, com teste.
- **Segunda correção, achada pelo `make eval` (ticket 36):** a fala que a Apple juntava por cima de uma pausa cortada voltava inteira, e a voz certa caía de 531 para 436 de 603 falas; dividida na parte cortada, fica em 541. No corpus, o WER total melhora (Apple 22,9 → 21,3; Ultra 11,7 → 10,8), mas há conjuntos que pioram mais que 0,5 ponto (Ultra: misto +1,4, numeros +0,7, limpo e degradado +0,6): **continua desligado** ([números](../evidencias/39/medicoes.md#no-make-eval-corpus-do-ticket-36)).
- **Faixa calada:** lida inteira, nenhum dos motores inventou palavra neste material; o ganho é de tempo e custo.
- **Para o `make eval` (ticket 36):** a coluna "com corte" é um `EvalPreparation` que chama `AudioPreparation(speechDetector: SileroSpeechDetector(model:)).prepare(track:in:)` por faixa, entrega `prepared.url` (ou nada, se a faixa não tem fala) e leva as falas de volta com `prepared.restore(_:)`.

## Evidência

`docs/evidencias/39/`: [medições](../evidencias/39/medicoes.md) e `verificar-fluxo.sh`, que roda uma cópia isolada do app com `--fake-session` e o detector falso (fala é o que passa de −50 dBFS): desligado, o motor lê as faixas gravadas; ligado sem pausa, também; a faixa remota muda não vai ao motor; e uma pausa de 12 s no microfone sai da cópia, com o horário do texto nos instantes da faixa gravada (`fluxo-com-falsos/resultado.txt`). Nenhum áudio de reunião real.

**Não verificado:** a primeira reunião real com o corte ligado e o download do modelo pelo `make modelos-preparo`, que são do Kauan; nenhuma chamada à nuvem.
