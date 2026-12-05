# 41 · Cancelamento de eco

**Status:** feito

Contexto: [especificação](../ESPECIFICACAO.md) (seções 6 e 7) · [estudo do VoxtMini](../estudos/voxtmini.md) (seção 4) · [provas](../PROVAS.md) (A2 sem fones) · [ticket 09](09-separar-participantes.md) · [ticket 28](28-transcricao-durante-a-gravacao.md) · [ticket 39](39-corte-de-silencio.md) · [ticket 40](40-filtro-e-nivelamento.md) · [backlog](../BACKLOG.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** Sem fones, a voz remota sai do alto-falante e entra no microfone, e vira fala de **Você**. A especificação (7) previa uma regra pelo texto na montagem (descartar a fala do microfone parecida com uma remota no mesmo instante, similaridade de pelo menos 0,6), mas **ela nunca foi implementada**: o [ticket 09](09-separar-participantes.md) a deixou esperando a Prova A. O **LocalVQE** do FluidAudio (Apache-2.0) cancela o eco no sinal, e a referência de que precisa, o que o alto-falante tocou, é a faixa da reunião que o Timbro já grava.

**O que entrega.** Quando há as duas faixas, a cópia do microfone que vai ao motor sai sem o vazamento, se a medição passar. A regra pelo texto passa a existir como rede de segurança.

## Desenho

- **Só com vazamento no som** (veja [Porta pelo som](#porta-pelo-som-0512-problema-e-regra-fixada-antes-de-medir)).
- **LocalVQE** (`LocalVqeManager`), com a faixa remota como referência, no começo da cadeia (antes do passa-altas). Medidas a v1.3 (4,8 M de parâmetros) e a v1.2 (1,3 M), em blocos de 256 ms, na CPU. Escolhida a **v1.3** pela medida.
- **Alinhamento:** as duas faixas já dividem a linha do tempo, e o modelo aguenta o atraso do alto-falante medido (até 250 ms). Não há correlação antes.
- **Onde vale:** na cópia do microfone que vai ao motor por arquivo (Parakeet, Apple por arquivo, nuvem, o resto de uma faixa recuperada e **Transcrever de novo**), quando a sessão tem a faixa da reunião com som.
- **Ao vivo:** o cancelamento não entra no caminho ao vivo, que precisaria alinhar as duas faixas enquanto gravam. Em vez disso, se o que o microfone ouviu ao vivo mostrar vazamento (a regra pelo texto vê pelo menos 12 palavras de eco), ao parar a faixa do microfone é lida de novo do arquivo, pela cópia sem eco. Com fones, nada muda e não há custo.
- **Regra pelo texto**, rede de segurança em qualquer caso, na montagem e em **Transcrever de novo**. A regra da especificação (a fala inteira com texto parecido) apagava a fala própria na Apple, que junta numa fala o eco e o que a pessoa disse (erro da fala própria de 14 % para 47 % na fala alternada; veja [medições](../evidencias/41/medicoes.md#a-regra-pelo-texto)). Por isso a regra é **por palavra**: saem as sequências de pelo menos 3 palavras iguais às da reunião, no mesmo instante (folga de 1 s), com até uma diferente entre duas iguais; se isso for 60 % ou mais da fala e não sobrarem 3 palavras seguidas fora do eco, a fala inteira sai. Uma resposta de uma ou duas palavras nunca sai. Só age em falas com o tempo de cada palavra, que os três motores dão. A transcrição bruta guardada na sessão não muda.
- **Modelo:** fica na pasta `Modelos` do app, em `localvqe/`, e só sai da rede por ação explícita. Sem ele, só a regra pelo texto.
- **Ligação:** `processing.audioPrep.echoCancel` (ligado por padrão pela medida).

**Bloqueado por.** 36 e 40 no [backlog](../BACKLOG.md); o 36 anda em outra sessão. **Trilha 1 · AFK · 1,5 dia.** **Toca:** `TimbroKit/Processing`, `Session.swift` (o ponto que entrega a faixa ao motor), `Session/DocumentBuilder.swift` e `Attribution/Relinking.swift` (a regra pelo texto), `Processing/Cloud` (só o que vai ao serviço), `Preferences`, `DebugFakes.swift` e `dump-state`.

## O modelo

Os pesos de vozes (tickets 09 e 33) chegam por um botão em Configurações. Este ticket não mexe na seção **Transcrição** (outra sessão a muda nos tickets 37 e 38), então a ação explícita é o mesmo comando do ticket 39, que **é do Kauan** e **precisa ser rodado uma vez para o cancelamento valer**:

```bash
make modelos-preparo
```

Baixa o LocalVQE v1.3 (19.635.331 bytes) e o Silero (1.063.427 bytes) pela API do FluidAudio, do repositório oficial da FluidInference, para a pasta `Modelos` do app, e encerra sem abrir a interface. Depois, vale na próxima gravação processada. Licença do LocalVQE: Apache-2.0. Sugestão para depois: um botão com progresso na seção **Transcrição**, junto do modelo de vozes.

## Medição (antes de construir) e regra, fixadas antes de medir

- **Cenário sem fones, sintético** (`~/TimbroProvas/39/eco/`): a faixa remota vaza no microfone com 30, 45 e 60 ms de atraso, −15 dB e uma resposta de sala sintética, com a fala própria calada, sobreposta e alternada; e o caso com fones (fala própria sem vazamento, com a referência ligada). Atrasos de 120 e 250 ms e vazamento a −6 dB mostram o limite.
- **Vazamento:** as palavras remotas que aparecem na transcrição do microfone sobre as palavras remotas ditas, antes e depois, com a regra pelo texto, com o LocalVQE e com os dois. Parakeet Ultra e Apple por arquivo.
- **Fala própria:** com fones, o erro com e sem; na fala sobreposta, o erro das palavras próprias (trocas e apagadas) com e sem.
- **Custo:** RTF e CPU por arquivo (Release, A/B intercalado, 3 repetições); tamanho dos modelos.
- **Regra do cancelamento:** liga por padrão (com as duas faixas) se tira **pelo menos 80 % do vazamento**, **não piora a fala própria mais que 1 ponto** e tem **RTF de até 0,05** por arquivo. Senão, fica construído e desligado. A regra pelo texto continua em qualquer caso.
- **Regra da regra pelo texto** (fixada antes de medir a versão por palavra): sobre as transcrições do microfone, com e sem o cancelamento, **não pode piorar a fala própria mais que 1 ponto em nenhum grupo**; entre as versões que cumprem (folga de 1 s e de 0,6 s), vale a que tira mais vazamento. As duas primeiras versões por palavra, que descartavam a fala inteira com 60 % de eco, reprovaram (+6,2 pontos na Apple); com o mesmo critério foram medidas mais três, que não descartam a fala própria junto, e vale a de 1 s que só descarta a fala inteira sem uma sequência própria.

## Porta pelo som (05/12): problema e regra, fixada antes de medir

- **Problema, achado pelo `make eval`** no corpus do ticket 36: com fones e áudio degradado, o cancelador piora a fala própria (microfone do conjunto degradado: Parakeet Ultra de 1,2 % para 5,8 %, Apple de 5,8 % para 11,6 %), acima do limite de 1 ponto. Com fones não há o que cancelar: ele só pode piorar.
- **Mudança:** antes de cancelar, o preparo confere no som se há vazamento. Sem vazamento, o microfone segue como foi gravado.
- **Primeiro detector (reprovou):** a energia das duas faixas em quadros de 20 ms (com pré-ênfase, contra zumbido); em blocos de 20 s de reunião com som, a correlação entre as curvas em dB do microfone e da reunião, com o microfone atrasado de 0 a 500 ms. Não separou: com fones chegou a 0,29, e sem fones, na fala sobreposta, caiu a 0,17.
- **Segundo detector (escolhido), com a mesma regra:** a correlação das **formas de onda** (passa-altas de 300 Hz), nas janelas de 1 s em que a reunião passa de −60 dBFS, para atrasos do microfone de −50 a 500 ms, somada em blocos de 20 janelas e normalizada pela energia das duas; vale o maior bloco, e blocos de menos de 10 janelas não contam. É o que o próprio cancelador explora: o eco se corresponde com a reunião num atraso fixo, mesmo com a pessoa falando por cima.
- **Medida:** com fones, de 0,000 a 0,031; sem fones, de 0,071 (fala sobreposta) a 0,72. **Limiar: 0,05.** O `a2` dá 0,49: as duas faixas dele repetem o mesmo áudio. Custo: 0,0004 a 0,0006 s por segundo de áudio (menos de 1 s numa reunião de 30 min com fones; sem fones, para no primeiro bloco). [Números](../evidencias/41/porta.md).
- **Regra:** o limiar tem de (1) apontar vazamento em **todas** as faixas sem fones do material do 41 (conjuntos `r` e `n`, inclusive 120 e 250 ms e −6 dB) e no clipe `sem-fones` do corpus do 36; (2) **não apontar em nenhuma** faixa com fones (`fones-*` do 41 e os clipes do 36 sem vazamento); o `a2`, que diz o mesmo roteiro nas duas faixas ao mesmo tempo, é artificial e só é relatado. O limiar fica no meio do intervalo entre o maior valor com fones e o menor sem fones. Se os dois grupos não se separarem, o cancelamento fica desligado por padrão.

## Critérios de aceite

- [x] As medições ficam em [docs/evidencias/41/medicoes.md](../evidencias/41/medicoes.md).
- [x] Com as duas faixas, o cancelamento ligado e vazamento no som, o motor lê a cópia do microfone sem o eco, inclusive ao transcrever de novo; o CAF não muda.
- [x] Sem vazamento no som (fones), o motor lê o microfone como foi gravado.
- [x] Ao vivo com vazamento, o microfone é lido de novo do arquivo sem o eco.
- [x] A regra pelo texto funciona na montagem e na nova transcrição, com testes (sai o eco, fica a fala própria sobreposta e a resposta curta).
- [x] Só uma faixa, reunião sem som, modelo ausente ou falha do modelo: o texto sai como antes, com a regra pelo texto.
- [x] Modo falso, roteiros, `dump-state` e `pedidos-ao-motor.jsonl` dizem o que rodou.
- [x] `make test` e `make lint` passam.

## Resultado (05/12)

- **Cancelamento de eco: passou e fica ligado, com o LocalVQE v1.3, atrás da porta pelo som.** Sem fones, tira 98 % do vazamento no Parakeet Ultra e 97 % na Apple; a fala própria piora no máximo 0,8 ponto (com fones) e melhora na fala alternada e sobreposta; RTF mediano de 0,031 por arquivo (pior de 3: 0,048). A v1.2, mais leve, reprova na fala própria com fones. Não precisa alinhar a referência (atraso de saída 0, e aguenta 250 ms de atraso do alto-falante).
- **O custo na prática:** sem fones, cerca de 2 s a mais por minuto de reunião (uns 2 min numa reunião de 1 h) depois de parar, nos motores por arquivo e na nuvem. Com fones, só a conferência (cerca de 2 s numa reunião de 1 h).
- **Regra pelo texto, por palavra, sempre ligada.** A da especificação (fala inteira parecida) reprovou: piorava a fala própria 33 pontos na Apple. A escolhida, sozinha, tira 85 a 88 % do vazamento e piora a fala própria no máximo 0,9 ponto (duas pessoas dizendo "o nome de" no mesmo instante). Depois do cancelamento, não tira mais nada. No `make eval`, só mexe na reunião sem fones e no `a2`, cujas faixas dizem o mesmo texto ao mesmo tempo (ali tira fala "própria").
- **Ao vivo:** o cancelamento não entra ao vivo; quando a regra vê pelo menos 12 palavras de eco no que foi ouvido ao vivo, o microfone é lido de novo do arquivo pela cópia sem eco.
- **O que ainda precisa do Kauan:** rodar `make modelos-preparo` uma vez. Sem o modelo no disco, vale só a regra pelo texto.
- **No `make eval` (ticket 36):** entraram as variantes `eco`, `regra`, `regra-especificacao` e `eco+regra` (e `filtro` e `corte`). Sem fones, o microfone vai de 213 a 278 % de erro para 0,0 % (Ultra) e 3,5 % (Apple); com fones, nada muda ([medições](../evidencias/41/medicoes.md#no-make-eval-corpus-do-ticket-36)).

## Evidência

`docs/evidencias/41/`: as medidas, a porta pelo som ([porta.md](../evidencias/41/porta.md)), a rodada do `make eval` com os preparos (`eval/`) e `verificar-fluxo.sh`, que roda uma cópia isolada do app com `--fake-session` e um cancelador falso: sem o modelo, o motor lê as faixas gravadas; com ele, a cópia do microfone sem eco, inclusive ao **Transcrever de novo**; desligado por preferência, só com o microfone ou sem vazamento no som, a faixa gravada (`fluxo-com-falsos/resultado.txt`). Testes: a porta pelo som, a regra pelo texto, a montagem, a sessão (por arquivo, ao vivo com e sem vazamento, recuperação, nuvem) com um cancelador falso. Nenhum áudio de reunião real.

**Não verificado:** a primeira reunião real sem fones com o modelo de verdade no app, que é do Kauan; o download pelo `make modelos-preparo`.
