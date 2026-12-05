# Ticket 41 · Medidas do cancelamento de eco e da regra pelo texto

## Método

- **Máquina:** Apple M5, 16 GB, macOS 27.2.1. Outras sessões de agentes rodavam ao mesmo tempo (carga de 5 a 11).
- **Quando:** 05/12/2026.
- **Compilação:** Release (`swift build -c release --build-tests -Xswiftc -enable-testing`). Teste opcional `RealEchoTests`.
- **Material:** só sintético, de `docs/evidencias/40/gerar-material.py` (`~/TimbroProvas/39/eco/`). Dois conjuntos de reunião inventada, `r` (as três vozes do A2) e `n` (vozes novas do `say`). A faixa remota vaza no microfone com resposta de sala sintética (RT60 de uns 0,35 s), passa-banda de alto-falante pequeno, −15 dB abaixo da fala remota e 30, 45 ou 60 ms de atraso, com ruído de sala a −65 dBFS. Casos: fala própria **calada**, **alternada** e **sobreposta** (cada fala própria começa 0,6 s depois de uma remota longa, por cima dela); **fones** (sem vazamento, com a referência ligada); e os limites, atrasos de **120 e 250 ms** e vazamento a **−6 dB**.
- **Motores:** Parakeet Ultra e Apple, por arquivo.
- **Modelos:** LocalVQE v1.3 (4,8 M de parâmetros) e v1.2 (1,3 M), blocos de 256 ms, na CPU; a v1.3 também com o filtro do ticket 40 depois.
- **Vazamento:** das palavras da fala remota ditas, quantas aparecem na transcrição do microfone **fora** das palavras reconhecidas como fala própria (a fala própria é procurada nas palavras ditas durante os turnos próprios, com 0,5 s de folga).
- **Fala própria:** das palavras próprias ditas, quantas se perdem (trocadas ou apagadas). O WER do microfone conta também as palavras a mais.
- **Regra pelo texto:** a da especificação (descarta a fala do microfone com texto parecido, similaridade de pelo menos 0,6, com a remota no mesmo instante), nunca implementada antes, e três versões por palavra, descritas abaixo. As transcrições de cada faixa ficam salvas (`41/segmentos/`), e as regras são comparadas sobre as mesmas.
- **Alinhamento:** correlação cruzada entre a entrada e a saída do LocalVQE nos primeiros 20 s das faixas com fones, com atrasos de até 0,5 s para os dois lados.
- **Custo:** uma faixa de 10,3 min de microfone e referência, A/B intercalado, 3 repetições.

## Cancelamento de eco: vazamento e fala própria

Totais por grupo, sem a regra pelo texto. Palavras remotas no microfone sobre as ditas; fala própria, o erro das palavras próprias.

| motor | grupo | microfone | vazamento | fala própria: erro | WER do microfone |
|---|---|---|---|---|---|
| Ultra | sem fones, calado | cru | 92,9 % (144/155) | — | — |
| Ultra | sem fones, calado | v1.3 | 0,0 % (0/155) | — | — |
| Ultra | sem fones, calado | v1.2 | 0,0 % (0/155) | — | — |
| Ultra | sem fones, alternado | cru | 91,0 % (423/465) | 3,4 % | 134,2 % |
| Ultra | sem fones, alternado | v1.3 | 1,3 % (6/465) | 1,7 % | 1,7 % |
| Ultra | sem fones, alternado | v1.2 | 1,3 % (6/465) | 2,5 % | 2,5 % |
| Ultra | sem fones, sobreposto | cru | 19,8 % (92/465) | 3,1 % | 36,2 % |
| Ultra | sem fones, sobreposto | v1.3 | 1,5 % (7/465) | 2,8 % | 5,6 % |
| Ultra | sem fones, sobreposto | v1.2 | 0,9 % (4/465) | 3,1 % | 4,0 % |
| Ultra | fones | cru | 1,9 % (6/310) | 1,7 % | 3,0 % |
| Ultra | fones | v1.3 | 1,3 % (4/310) | 2,5 % | 3,0 % |
| Ultra | fones | v1.2 | 1,3 % (4/310) | 3,4 % | 3,8 % |
| Apple | sem fones, calado | cru | 80,6 % (125/155) | — | — |
| Apple | sem fones, calado | v1.3 | 1,9 % (3/155) | — | — |
| Apple | sem fones, calado | v1.2 | 0,0 % (0/155) | — | — |
| Apple | sem fones, alternado | cru | 69,7 % (324/465) | 14,1 % | 127,4 % |
| Apple | sem fones, alternado | v1.3 | 1,3 % (6/465) | 10,2 % | 11,0 % |
| Apple | sem fones, alternado | v1.2 | 1,3 % (6/465) | 11,6 % | 14,1 % |
| Apple | sem fones, sobreposto | cru | 11,2 % (52/465) | 8,5 % | 25,1 % |
| Apple | sem fones, sobreposto | v1.3 | 0,9 % (4/465) | 5,9 % | 6,8 % |
| Apple | sem fones, sobreposto | v1.2 | 0,6 % (3/465) | 9,6 % | 10,7 % |
| Apple | fones | cru | 1,6 % (5/310) | 9,7 % | 11,9 % |
| Apple | fones | v1.3 | 1,0 % (3/310) | 9,7 % | 11,0 % |
| Apple | fones | v1.2 | 1,3 % (4/310) | 11,4 % | 13,6 % |

**Sem fones, somando calado, alternado e sobreposto:** o vazamento cai de 60,7 % para 1,2 % no Ultra (659 → 13 palavras de 1085: tira 98 %) e de 46,2 % para 1,2 % na Apple (501 → 13: tira 97 %). O filtro do ticket 40 depois da v1.3 não ajuda (e ele vem desligado).

**Limites** (não entram na regra de ligar):

| motor | grupo | microfone | vazamento | fala própria: erro |
|---|---|---|---|---|
| Ultra | atraso 120 e 250 ms | cru | 18,4 % | 3,8 % |
| Ultra | atraso 120 e 250 ms | v1.3 | 1,3 % | 3,8 % |
| Ultra | vazamento a −6 dB | cru | 23,9 % | 5,1 % |
| Ultra | vazamento a −6 dB | v1.3 | 0,0 % | 2,5 % |
| Apple | atraso 120 e 250 ms | cru | 12,9 % | 8,9 % |
| Apple | atraso 120 e 250 ms | v1.3 | 1,3 % | 9,3 % |
| Apple | vazamento a −6 dB | cru | 11,6 % | 7,6 % |
| Apple | vazamento a −6 dB | v1.3 | 0,0 % | 9,3 % |

**Alinhamento:** o melhor atraso entre a entrada e a saída do LocalVQE é de **0 amostras** nas duas faixas com fones. O modelo aguentou até 250 ms de atraso do alto-falante sem alinhar a referência antes: **não há alinhamento por correlação**.

## A regra pelo texto

Medida sobre as transcrições do microfone **sem** cancelamento (com a v1.3 antes, nenhuma versão muda nada: sobram as mesmas 13 palavras). Regra fixada antes de medir as versões por palavra: não piorar a fala própria mais que 1 ponto em nenhum grupo; entre as que cumprem, vale a que tira mais vazamento.

| versão | sobra sem fones, Ultra | sobra sem fones, Apple | fala própria, pior piora |
|---|---|---|---|
| nenhuma regra | 60,7 % (659/1085) | 46,2 % (501/1085) | — |
| a da especificação (a fala inteira com texto parecido) | 10,5 % (114) | 14,7 % (160) | **+33,1** (Apple, alternado) |
| por palavra, 1 s, fala inteira sai com 60 % de eco | 6,6 % (72) | 5,5 % (60) | **+6,2** (Apple, alternado) |
| por palavra, 0,6 s, fala inteira sai com 60 % de eco | 6,6 % (72) | 5,5 % (60) | **+6,2** (Apple, alternado) |
| por palavra, 1 s, a fala inteira nunca sai | 7,6 % (82) | 7,3 % (79) | +0,9 (Apple, fones) |
| **por palavra, 1 s, a fala inteira sai só sem uma sequência própria** | **7,1 % (77)** | **7,0 % (76)** | **+0,9** (Apple, fones) |
| a mesma, com 0,6 s | 7,3 % (79) | 7,0 % (76) | 0,0 |

- **Por que as duas primeiras versões por palavra reprovaram:** a Apple junta numa fala só o eco e o que a pessoa disse no meio dele ("…amanhã de manhã. **Ótimo. E a documentação, quem fecha?** Eu fecho a parte…"). Com 60 % ou mais de eco, descartar a fala inteira levava a fala própria junto. As duas primeiras linhas por palavra são a primeira rodada; as três últimas, a segunda, com o mesmo critério. A regra escolhida só descarta a fala inteira se não sobrarem 3 palavras seguidas fora do eco: um resto de uma ou duas palavras mal ouvidas sai junto.
- **Escolhida:** por palavra, folga de 1 s. Sozinha, tira 88 % do vazamento no Ultra e 85 % na Apple. A versão de 0,6 s também cumpre e não toca na fala própria, mas deixa 2 palavras a mais.
- **O +0,9 ponto:** na faixa com fones em que as duas pessoas dizem "o nome de" no mesmo instante, a regra tira essas três palavras da fala própria. É o limite de uma regra pelo texto.

**Aviso de gravação sem fones** (para ler de novo o microfone depois do ao vivo): a regra vê de 4 a 78 palavras de eco em cada faixa sem fones de 1 minuto e de 0 a 3 nas faixas com fones. O limiar é de **12 palavras na faixa inteira**. Nas faixas sintéticas sobrepostas curtas, em que quase todo o eco está por baixo da fala própria, fica abaixo dele; numa reunião de verdade sem fones, o eco se acumula muito acima. Um alarme falso custa só ler o microfone de novo.

## Custo

| repetição | modelo | duração (s) | tempo (s) | RTF | CPU (s) | CPU por s de áudio | carga |
|---|---|---|---|---|---|---|---|
| 1 | v1.3 | 618 | 18,18 | 0,0294 | 21,54 | 0,0348 | 6,8 |
| 1 | v1.2 | 618 | 10,00 | 0,0162 | 12,60 | 0,0204 | 5,8 |
| 2 | v1.2 | 618 | 15,57 | 0,0252 | 18,32 | 0,0296 | 5,3 |
| 2 | v1.3 | 618 | 29,53 | 0,0478 | 32,93 | 0,0532 | 8,4 |
| 3 | v1.3 | 618 | 19,24 | 0,0311 | 22,83 | 0,0369 | 10,7 |
| 3 | v1.2 | 618 | 16,65 | 0,0269 | 19,33 | 0,0313 | 8,6 |

RTF mediano: v1.3 0,031 (pior 0,048), v1.2 0,025. A carga de fora pesa: a repetição 2 da v1.3 é a pior.

## A porta pelo som

Acrescentada depois que o `make eval` mostrou o cancelador piorando a fala própria com fones (veja abaixo). Regra fixada no [ticket](../../tickets/41-cancelamento-de-eco.md) antes de medir: apontar vazamento em todas as faixas sem fones (material do 41 e o `sem-fones` do corpus do 36) e em nenhuma com fones; o limiar no meio do intervalo. Teste opcional `RealEchoTests/gate`, em Release, com `TIMBRO_EVAL_AUDIO` no corpus do 36; [todas as gravações](porta.md).

| detector | com fones, maior | sem fones, menor | decisão |
|---|---|---|---|
| curva de energia em dB (quadros de 20 ms) | 0,294 | 0,175 | **reprovou**: não separa a fala sobreposta |
| **forma de onda** (passa-altas de 300 Hz, janelas de 1 s, blocos de 20) | 0,031 | 0,071 | **passou**, limiar 0,05 |

- Sem fones: calado e alternado de 0,44 a 0,57; sobreposto de 0,071 a 0,40; `sem-fones` do corpus, 0,72.
- Com fones: `fones-*` do 41 de 0,013 a 0,031; corpus, até 0,026, inclusive o `degradado`, que tem o mesmo zumbido nas duas faixas.
- `a2` do corpus: 0,49. Os dois roteiros dele repetem o mesmo áudio nas duas faixas; é artificial e fica fora da regra.
- Custo: 0,0004 a 0,0006 s por segundo de áudio lido por inteiro; com vazamento, para no primeiro bloco.
- A margem é menor na fala toda sobreposta com o eco 15 dB abaixo (0,071): abaixo disso, a porta deixa passar e fica a regra pelo texto.

## No `make eval` (corpus do ticket 36)

O `make eval` ganhou os preparos do app ([como rodar](../../../Eval/README.md#medir-um-preparo-de-áudio)). Rodada completa do corpus sintético (cerca de 57 min de reunião), 1 repetição, Parakeet Ultra e Apple por arquivo, Release; [tabela completa](eval/resultados.md). WER das duas faixas e, entre parênteses, o do microfone; `sem-fones` e `degradado`, só o microfone.

| preparo | Ultra: tudo | Ultra: sem fones | Ultra: degradado (com fones) | Apple: tudo | Apple: sem fones | Apple: degradado (com fones) |
|---|---|---|---|---|---|---|
| nenhum | 11,7 (18,7) | 277,9 | 1,2 | 22,9 (16,3) | 212,8 | 5,8 |
| regra da especificação | 10,9 (15,5) | 34,9 | 1,2 | 23,5 (19,0) | 95,3 | 5,8 |
| regra por palavra | 9,6 (9,7) | 18,6 | 1,2 | 21,4 (9,8) | 20,9 | 5,8 |
| cancelamento **sem** a porta (primeira rodada) | 8,9 (6,9) | 0,0 | **5,8** | 20,7 (6,9) | 3,5 | **11,6** |
| cancelamento com a porta | 8,8 (6,4) | 0,0 | 1,2 | 20,8 (7,0) | 3,5 | 5,8 |
| cancelamento e regra (o padrão do app) | 9,4 (9,0) | 0,0 | 1,2 | 21,3 (9,3) | 3,5 | 5,8 |

- **Sem nada** (a regra pelo texto nunca tinha existido), a reunião sem fones sai com 68 a 74 % de erro: o microfone repete a reunião inteira.
- **Cancelamento com a porta:** sem fones, o microfone fica como no conjunto limpo (0,0 e 3,5 %). Nos conjuntos com fones, o texto é o mesmo de sem preparo; a exceção é o `a2`, em que o microfone repete o áudio da reunião e a porta abre (no conjunto `reaproveitado`, +0,9 ponto no Ultra e +0,8 na Apple).
- **Sem a porta**, o cancelador piorava o microfone do conjunto degradado em 4,6 (Ultra) e 5,8 (Apple) pontos: foi o que a trouxe.
- **Regra por palavra:** só mexe no `sem-fones` e no `a2`. No `a2` as duas faixas dizem o mesmo texto ao mesmo tempo, e ela tira umas 55 palavras da fala "própria" (Ultra e Apple): pelo texto, é eco. É um clipe montado assim, não uma conversa; a regra fica ligada.
- **Regra da especificação:** pior em tudo o que a regra por palavra faz.
- A atribuição das falas (**voz**) não muda com o cancelamento nem com a regra (531 a 532 de 603 na Apple, 541 no Ultra). Tempo somado no Ultra: 24 s sem preparo, 32 s com cancelamento e porta (119 s sem a porta).

## Modelos baixados (só para medir, no cache do spike)

`~/Library/Application Support/FluidAudio/Models`, nunca na pasta `Modelos` do app:

- `localvqe/localvqe-v1.3-4.8M-256ms.mlmodelc`: 19.635.331 bytes;
- `localvqe/localvqe-v1.2-1.3M-256ms.mlmodelc`: 5.547.677 bytes.

## Decisão

Regra: tirar pelo menos 80 % do vazamento, não piorar a fala própria mais que 1 ponto e RTF de até 0,05 por arquivo.

| critério | v1.3 | v1.2 |
|---|---|---|
| vazamento tirado sem fones | 98 % (Ultra), 97 % (Apple) | 98 % (Ultra), 98 % (Apple) |
| fala própria, pior grupo | +0,8 ponto (Ultra, fones) | +1,7 ponto (Ultra e Apple, fones) |
| RTF por arquivo (pior de 3) | 0,048 | 0,027 |

**O cancelamento liga por padrão com a v1.3**, quando há as duas faixas com som e o modelo está no disco (`processing.audioPrep.echoCancel`). A v1.2 é mais barata e reprova na fala própria com fones. **A regra pelo texto, por palavra, age sempre**, como rede de segurança.

## Reproduzir

```bash
python3 -I docs/evidencias/40/gerar-material.py
```

Depois, com `TIMBRO_PREP_MODELS`, `TIMBRO_PREP_AUDIO`, `TIMBRO_PREP_MATERIAL` e `TIMBRO_PREP_OUT` (veja `RealPrepSupport.swift`), em Release, `--filter RealEchoTests/segments`, e então `/alignment`, `/leakage` e `/cost`. Nada toca som nem usa a rede.
