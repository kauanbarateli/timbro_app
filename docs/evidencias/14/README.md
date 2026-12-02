# Evidências do ticket 14 · Sugestão de nomes

O agente trabalhou **sem permissões do macOS e sem gravação real da Prova B**. O que está aqui prova o algoritmo da especificação, seção 9, com testes de tabela, a costura com a sessão (o nome sugerido entra no primeiro `.md`) e a estrutura do teste de replay. **Os números do replay vêm de reuniões inventadas e não são resultado da Prova B.** O replay com a gravação real é o que falta (como rodar, no fim).

## O que está aqui

| Arquivo | O que prova |
|---|---|
| `make-test.txt` | `make test` com exit 0: 574 testes do `TimbroKit` (Swift Testing) e 246 da extensão (vitest), mais os scripts da ponte. `make lint` e `make build` também saíram com 0. |
| `replay-sintetico.txt` | A saída do teste de replay sobre as reuniões sintéticas: precisão, cobertura e número de falas, no total e por condição. |
| `cenario-sintetico/` | Uma das reuniões sintéticas na **pasta de cenário**, o formato que a gravação real precisa ter (`documento.json`, `verdade.json` e `sinais.jsonl`). É inventada: nomes de teste, falas de lista de palavras. O `sinais.jsonl` não está aqui porque o `.gitignore` do repositório recusa esse nome de propósito (sinais de reunião não vão para o git); `TIMBRO_REPLAY_EXPORT_SYNTHETIC` o gera. |
| `Packages/TimbroKit/Tests/TimbroKitTests/Golden/reuniao-com-nomes-sugeridos.md` | O **arquivo-ouro** do primeiro `.md` com um nome sugerido pelos sinais: o mesmo arquivo de `reuniao-tres-participantes.md`, com o Participante 2 chamado **Ana Souza**. |

| `verificar-fluxo.sh`, `fluxo-com-falsos/` | O **app inteiro** com sinais do Meet inventados: 26 verificações, todas ok (`resultado.txt`), com os estados (`*.json`), os dois `.md` e o resumo do `sinais.jsonl`. Veja "O fluxo no app" abaixo. |
| `telas/` | A janela **Revisar falantes** com uma alternativa: da reunião inventada de `--render-review` (`01`) e do que o fluxo gravou (`02` a `04`). |
| `make-test-fluxo-falso.txt` | `make test`, `make lint` e `make build` depois do fluxo falso: 613 testes do `TimbroKit` e 258 da extensão, mais os scripts do host e da instalação. |

Nada aqui é áudio, transcrição ou sinal de reunião real.

## O algoritmo, passo a passo

Código em `Packages/TimbroKit/Sources/TimbroKit/Attribution/`. Entra o documento com os grupos de voz, o `sinais.jsonl` da sessão (seção 8.6), as pausas do manifesto e as regras; sai o documento com `Speaker.suggestion` preenchida. A `Session` chama `NameAttribution.apply` no fim do processamento, antes de gravar `documento.json` e exportar, e só com o arquivo de sinais presente e não vazio.

1. **Intervalos de evidência por nome** (`NameEvidence`).
   - Cada par `speaking` início e fim vira o intervalo `[início − 0,3 s, fim − 0,3 s]`.
   - Um início que a pausa deixou aberto (seção 8.6: sem `end`) fecha no começo da pausa, lida do manifesto. Um início aberto no fim da gravação fecha na duração.
   - Cada `caption` com texto vira o intervalo que termina em `timelineAt − 1,5 s` e dura `caracteres ÷ 14` segundos.
   - Sinais com o seu nome de exibição (o `ownName` das instruções, ou o nome confirmado do falante **Você**) ou com "Você" / "You" não entram: a faixa remota não os tem.
   - Nomes iguais se comparam sem caixa nem acento. Um nome que aparece duas vezes numa mesma lista `participants` é **homônimo**: são duas pessoas que os sinais não separam.
2. **Voto por fala** (`NameAttribution.votes`). Só falas remotas de pelo menos 1 s e sem a marca `uncertainVoice`.
   - **Pelo tempo:** para cada nome, a sobreposição é o tempo da fala coberto pela união dos intervalos dele (indicador e legenda do mesmo nome contam uma vez). O nome com pelo menos 60% da soma das sobreposições de todos os nomes recebe **1 voto**. Dois nomes em cima da mesma fala dividem 50/50, e ninguém vota.
   - **Pela legenda:** uma legenda cujo intervalo toca a fala e cujo texto tem similaridade de pelo menos 0,5 com ela (Dice sobre bigramas de letras, sem caixa nem acento) vale **2 votos** para o nome dela.
   - Por nome e por fala vale o **maior** dos dois votos, não a soma.
3. **Sugestão por grupo.** O nome com mais votos do grupo é sugerido quando tem votos em pelo menos 3 falas distintas e pelo menos 80% dos votos do grupo (votos com peso). Abaixo do limiar não há sugestão, nem na revisão: o grupo fica **Participante N** (história 23, **[Q2]**).
4. **Um nome por grupo.** Se o mesmo nome passa em dois grupos, só o de mais votos o recebe; com empate, nenhum. O resto fica com a sugestão como **alternativa fraca** (`isAlternative`). Um homônimo é alternativa em todos os grupos, mesmo com um só.
5. **Você.** Ver o passo 1.
6. **Chamada individual.** Um grupo com `confirmedName` (o campo **Nome da outra pessoa** do ticket 09, só com um grupo remoto) não recebe sugestão e os sinais não o tocam.
7. **Aplicação [Q2].** `isApplied` vale quando a sugestão passou, não é alternativa e a regra `appliesToDocument` está ligada. Só `isApplied` muda `Speaker.displayName`, e portanto o `.md`. O resto só aparece na revisão.

Rodar de novo recalcula tudo do zero: a sugestão anterior de cada grupo some e a nova entra.

### Regras (`AttributionRules`, valores padrão da especificação)

| Campo | Padrão | O que é |
|---|---|---|
| `speakingDelay` | 0,3 s | O indicador acende depois da voz. |
| `captionDelay` | 1,5 s | A legenda aparece depois da fala. |
| `captionCharactersPerSecond` | 14 | Para estimar quanto tempo a legenda cobre. |
| `minimumUtteranceDuration` | 1 s | Falas mais curtas não votam. |
| `coverageShare` | 60% | Fatia da sobreposição para o voto pelo tempo. |
| `captionSimilarity` | 0,5 | Similaridade para a legenda valer mais. |
| `timingVotes` / `captionVotes` | 1 / 2 | Pesos dos votos. |
| `minimumUtterances` | 3 | Falas distintas com voto. |
| `voteShare` | 80% | Fatia dos votos do grupo. |
| `appliesToDocument` | sim | Desligado, todas as sugestões ficam só na revisão (resultado da Prova B entre 80% e 95%). |
| `ownLabels` | Você, You | Como o Meet chama quem grava. |

A `SessionConfiguration` recebe `attributionRules`; sem ela valem os padrões.

### Na revisão

- A sugestão aparece como **Sugestão: Ana Souza · orador em destaque · 3 de 4 falas**, com o texto do ticket 10. O "3 de 4" conta falas: as do grupo com voto para o nome, de todas as falas do grupo com algum voto. Os pesos decidem; a contagem mostrada não os tem.
- Uma alternativa fraca aparece como **Alternativa: …**, e o VoiceOver lê "alternativa". **Return não a aceita** (`Review.confirm` a ignora, e o botão **Confirmar** só vale com sugestão aceitável): a pessoa a escolhe nas opções ou a digita. Aceitar de Return um nome que outro grupo levou, ou que dois participantes têm, juntaria duas pessoas sob o mesmo nome.
- As opções de nome já eram os participantes do Meet mais os nomes já usados (ticket 10, `ReviewNames`); isso não mudou.

## O que os testes provam

- **`NameEvidenceTests`, `TextSimilarityTests`** (23): atraso do indicador e da legenda, pausa que fecha o início aberto, nome próprio e "Você", homônimos, legenda vazia.
- **`NameAttributionTests`** (31), de tabela, com os casos do ticket:
  - **Falas curtas:** 0,9 s não vota, 1 s vota; respostas curtas não derrubam a sugestão.
  - **Sobreposição:** dois nomes na mesma fala se anulam; 60% de cobertura (6/4 vota, 5,5/4,5 não).
  - **Legenda atrasada:** com 1,5 s a legenda cai sobre a fala; com o atraso errado, não; sem o atraso, ela vaza para a resposta seguinte de outro grupo.
  - **Pesos:** a legenda parecida vale dois votos e vence um indicador que discorda (3 disputas em 4 já derrubam a sugestão); indicador e legenda do mesmo nome não se somam.
  - **Limiares:** 3 falas, 80% dos votos (3/0, 4/1, 5/1 passam; 3/1 e 3/3 não).
  - **Homônimos:** alternativa nos dois grupos, e nunca aplicada, nem com um grupo só.
  - **Um nome por grupo:** vence quem tem mais votos; empate deixa os dois como alternativa.
  - **Chamada individual**, **pausa** (o indicador aberto não vaza para as falas de depois), **regras configuráveis**, **idempotência** e a **grafia** do primeiro sinal.
- **`SessionAttributionTests`** (5): da gravação ao arquivo. Com sinais, o primeiro `.md` traz **Ana Souza** no lugar do Participante 2 (arquivo-ouro), o documento guarda a sugestão e continua pedindo revisão; sem sinais, o arquivo é o de sempre; o nome de quem grava é ignorado; `appliesToDocument` desligado mantém o `.md` com Participante N.
- **`ReviewTests`, `ReviewModelTests`**: o texto da alternativa, o rótulo do VoiceOver, e Return que não a aceita.
- **`AttributionReplayMetricsTests`** (5): precisão e cobertura calculadas como em `PROVAS.md`, com números conhecidos de uma tabela, e a pasta de cenário que vai e volta do disco.

## O fluxo no app (modo falso)

`timbro-debug.swift session meet-signals`, com `--fake-session` e a sessão gravando, "vincula" uma aba do Meet inventada e manda os sinais pelo `Link` de verdade, no formato da extensão (`hello`, `link.request` e 23 sinais, um a cada 70 ms por causa da regra 7 do contrato). O `Link` aplica as regras 2 a 7, a `Session` grava o `sinais.jsonl`, o `process()` chama `NameAttribution`, o exportador escreve o `.md` e a revisão lê o resultado. Sem a ação o modo falso continua sem sinais. O cenário está em `App/Sources/Timbro/DebugMeetScript.swift`: o transcritor e o diarizer falsos devolvem as falas e as três vozes da reunião só quando a pasta da sessão tem o `sinais.jsonl`.

A reunião é inventada. Duas pessoas de nome **Ana Souza** (a lista de participantes repete o nome; o Meet acende "Ana Souza" nas falas dos dois grupos) e **Bruno Lima**, em três vozes:

| Grupo | Falas | Sinais | Resultado |
|---|---|---|---|
| Participante 1 | 4 | indicador nas quatro, legenda em duas | passa no limiar com **Ana Souza**, mas é homônimo: **alternativa** |
| Participante 2 | 3 | indicador nas três | **Bruno Lima**, aplicado: entra no primeiro `.md` |
| Participante 3 | 3 | indicador nas três | passa no limiar com **Ana Souza**, mas é homônimo: **alternativa** |

O nome que passa em dois grupos é o caso da regra 4. Aqui ele é bloqueado pelo homônimo (a lista tem dois "Ana Souza"); a regra do "mais votos vence", com e sem empate, está em `NameAttributionTests`.

`verificar-fluxo.sh` percorre três gravações e confere 26 pontos (`fluxo-com-falsos/resultado.txt`):

- **A · controle.** Sem a ação: nenhum `sinais.jsonl`, painel "Sem extensão", nenhum grupo com sugestão, `.md` com Participante 1 e 2.
- **B · com sinais.** O `Link` aceita os 23 e o painel diz **Meet vinculado · Firefox**. O `sinais.jsonl` tem 1 lista, 20 do indicador e 2 legendas (`B1-sinais-resumo.txt`). O `documento.json` guarda Bruno Lima aplicado (3 de 3, orador em destaque) e Ana Souza como alternativa nos grupos 1 e 3, sem nenhum `confirmedName`. O primeiro `.md` traz `falantes: [Você, Participante 1, Bruno Lima, Participante 3]`, as três falas do Bruno com o nome e nenhum "Ana Souza" (`B1-primeiro-arquivo.md`).
- **C · revisão.** A janela abre com **Alternativa: Ana Souza · orador em destaque e legenda · 4 de 4 falas** no grupo 1 e **Sugestão: Bruno Lima · orador em destaque · 3 de 3 falas** no grupo 2; o VoiceOver lê "alternativa"; as opções de nome são os participantes do Meet (Ana Souza, Bruno Lima). **Return na alternativa não confirma nada** (`hasChanges` falso). Return na sugestão do grupo 2 a confirma. Digitar "Ana Souza" no grupo 1 e confirmar vale. **Salvar revisão** grava a versão 2: `falantes: [Você, Ana Souza, Bruno Lima, Participante 3]`, quatro falas com Ana Souza, e o grupo 3 segue Participante 3 (`C5-segundo-arquivo.md`).

As capturas de `telas/` vêm de `Timbro --render-review --review-session <pasta da sessão>`, que lê o `documento.json` e o `sinais.jsonl` do que o fluxo gravou: `02` (grupo 1: alternativa, **Confirmar** apagado e as duas opções de nome), `03` (grupo 2: sugestão aplicada, **Confirmar** ativo) e `04` (grupo 3). `01` é o caso da reunião inventada de `--render-review` (Bernardo Lima: o grupo 2 levou o nome, o grupo 1 o guarda como alternativa). Nas capturas o botão **Ouvir trecho** aparece apagado porque a janela é desenhada sem a faixa de áudio (`--render-review` não a tem).

Limites do que isto prova:

- O `Link`, a `Session`, o `NameAttribution`, o exportador, `ReviewModel` e a janela são o código de verdade. **Os sinais, as falas e as vozes não**: o diarizador falso decide os grupos, e o que ele devolve combina com os sinais por construção. O fluxo mostra que a costura funciona, não que o Meet traz nomes certos (isso é a Prova B).
- O `.md` diz `duracao: "00:00:05"` e tem falas até 00:00:37: como em todos os fluxos do modo falso, o transcritor combinado devolve falas além do que o tom gravou.
- As teclas de verdade (Return, setas) e o VoiceOver seguem para o Kauan: `session review-*` chama os mesmos métodos que as teclas.
- Na primeira rodada, o Timbro de outra sessão (ticket 19, `--preferences-suite …t19-pr…`) abriu no meio do fluxo, recebeu alguns comandos e escreveu em arquivos de estado deste. As verificações daquela rodada não valem; o script agora **aborta** se aparece um Timbro que não é o dele, e a rodada em `fluxo-com-falsos/` rodou sozinha.

## O replay

Precisão e cobertura como em [PROVAS.md](../../PROVAS.md#prova-b--identificação): **precisão** é grupos com sugestão correta sobre grupos com sugestão (a aplicada, a que iria ao primeiro `.md`); **cobertura** é o tempo de fala remota em grupos com sugestão sobre o tempo total. Sempre com o número de grupos e falas.

### Resultado sintético (não é resultado da Prova B)

`replay-sintetico.txt`. São 24 reuniões geradas com semente fixa (6 condições × 4), no formato do roteiro da Prova B: três pessoas remotas, turnos de 8 a 15 s, duas respostas curtas e um trecho de 3 s com duas pessoas juntas. O ruído (atraso do indicador de 0,15 a 0,55 s, 8% dos eventos perdidos, indicador que pisca, piscadas falsas em outra pessoa, legendas cortadas e com letra trocada, erros da diarização) é inventado.

| Condição | Grupos | Falas | Precisão | Cobertura |
|---|---|---|---|---|
| B3 · indicador de fala | 12 | 70 | 100% (11 de 11) | 90,4% |
| B4 · indicador e legenda | 12 | 67 | 100% (12 de 12) | 100% |
| B4 · só legenda | 12 | 72 | 100% (11 de 11) | 89,1% |
| B6 · nomes iguais | 12 | 70 | 100% (4 de 4) | 31,4% (8 alternativas) |
| Sinal perdido de uma pessoa | 12 | 71 | 100% (8 de 8) | 69,2% |
| Diarização ruim (15% das falas no grupo errado) | 12 | 68 | 100% (6 de 6) | 44,6% |
| **Total** | **72** | **418** | **100% (52 de 52)** | **70,8% (3 215 s de 4 542 s)** |

O teste trava regressão: precisão de pelo menos 95% (o alvo da especificação para aplicar direto no arquivo) e cobertura de pelo menos 65%. O que o resultado mostra é o comportamento, não a precisão do Meet: com nomes iguais e com diarização ruim o algoritmo prefere não sugerir (a cobertura cai, a precisão não).

### Com a gravação real

O teste `AttributionRealReplayTests` lê a pasta de `TIMBRO_REPLAY_DIR`, fora do git (`~/TimbroProvas/B`). A pasta é um cenário ou tem um por subpasta, cada um com:

- `sinais.jsonl`: o arquivo da sessão (seção 8.6), como o app o grava.
- `documento.json`: o documento que o app gravou na pasta da sessão (`~/Library/Application Support/Timbro/Sessoes/<id>/documento.json`), com os grupos de voz da diarização.
- `verdade.json`: `{"voce": "Nome de exibição", "grupos": {"participante-1": "Teste B", "participante-2": "Teste C"}}`. Um grupo que mistura duas pessoas vale pela que mais fala nele.
- `manifesto.json` (opcional): para as pausas.

```bash
TIMBRO_REPLAY_DIR=~/TimbroProvas/B swift test --package-path Packages/TimbroKit --filter AttributionRealReplayTests
```

Com `TIMBRO_REPLAY_WRITE_BASELINE=1` o teste grava `baseline.json` na pasta com a precisão e a cobertura dessa execução; nas seguintes, ele falha se qualquer das duas cair abaixo. Com `TIMBRO_REPLAY_EXPORT_SYNTHETIC=/pasta` o teste `exportSynthetic` grava as reuniões sintéticas nesse formato (foi assim que o `cenario-sintetico/` nasceu). Sem a variável, o teste de dados reais é pulado. O caminho inteiro (exportar, carregar, gravar a referência, travar e falhar quando a precisão ou a cobertura caem) foi percorrido com as reuniões sintéticas.

## O que não está provado

- **Nenhum número da Prova B.** Não há gravação real com sinais e diarização (`~/TimbroProvas/B/B3/sinais.jsonl` tem uma linha que não é sinal). O replay real, a decisão de aplicar ou não direto no arquivo (95%, **[Q2]**) e a calibração dos atrasos e limiares dependem dela.
- **A similaridade da legenda.** A especificação pede "similaridade de pelo menos 0,5" sem dizer qual. Usei Dice sobre bigramas de letras. Uma legenda que cobre só um terço da fala dá cerca de 0,5, e uma que cobre menos fica abaixo: o voto dela cai para o do tempo (1 voto). Se os dados reais mostrarem legendas curtas demais, a métrica (por exemplo, a fração da legenda contida na fala) ou o limiar mudam em `TextSimilarity` e `AttributionRules`, sem tocar no resto.
- **O app com a extensão de verdade.** O fluxo falso injeta os sinais pelo `Link`; a ponte, a extensão e o Meet reais, com a aba e as vozes de uma chamada, dependem da gravação da Prova B.

## Propostas para a especificação (não aplicadas)

- Seção 9, passo 2: dizer que a sobreposição total é a soma das sobreposições por nome (a união dos intervalos do nome), que indicador e legenda do mesmo nome valem o maior dos dois votos, que a similaridade é Dice sobre bigramas, e que falas com `uncertainVoice` não votam.
- Seção 9, passo 4: o empate entre grupos não dá o nome a nenhum, e o homônimo é alternativa mesmo com um só grupo.
- Seção 4.2: `Suggestion.isAlternative`, e que `votes` e `totalVotes` contam falas, com os pesos só na decisão.
- `AGENTS.md`: a linha do ticket 14 (o gancho `meet-signals` e o comando do replay real) já foi acrescentada, como o ticket pediu.

## Reunião real de 02/12: nomes que faltavam

Primeira reunião real com a extensão vinculada e a legenda ligada (10h00, 9 min 40 s, 7 pessoas na lista, 3 grupos de voz remotos). Só contagens aqui: os sinais, o documento e a referência (`verdade.json`) ficam em `~/TimbroProvas/reunioes-reais/2026-12-02-1000/`, fora do git, com o `baseline.json` que trava o resultado.

**O que os sinais mostraram** (319 sinais: 197 do indicador, 121 de legenda, 1 lista):

- O indicador de fala não lia fala: quatro nomes (um deles o do Kauan) mudavam no mesmo milésimo, 24 vezes, e outros três "começavam a falar" aos 5 s e nunca paravam. Como esses intervalos cobriam todas as falas, nenhum nome chegava aos 60% da regra 2, e o voto por tempo sumiu. É o seletor provisório do Meet (`meet-selectors.ts`), que a Prova B ainda vai corrigir.
- A legenda trouxe os nomes certos, mas o Meet reescrevia o bloco e a extensão reenviava o bloco inteiro, até 500 caracteres. Contra uma fala curta, o Dice ficava abaixo de 0,5.
- O nome do Kauan no Meet é o completo, e as instruções têm só o primeiro: os sinais dele contavam como de outra pessoa.
- A legenda foi ligada depois de uns 3 minutos: um dos grupos ficou com só 2 falas com legenda.

**O que mudou:**

| Onde | Mudança |
|---|---|
| `NameEvidence` | Descarta mudanças do indicador de 3 nomes ou mais dentro de 50 ms e intervalos acesos por mais de 2 minutos. O nome completo que começa pelo configurado é **Você**. |
| `TextSimilarity` | Pares de palavras, divididos pelos pares do texto menor, com o plural reduzido. Textos com menos de 3 pares seguem no Dice de letras. |
| `NameAttribution` | 2 falas bastam quando nas duas a legenda bate com o texto (`minimumCaptionUtterances`). |
| `meet-adapter.ts` | A legenda reescrita é alinhada ao último envio por palavras, sem caixa, acento nem pontuação, e só o trecho novo sai. Um texto novo acima de 500 caracteres guarda o fim. |

**Replay** (`TIMBRO_REPLAY_DIR=~/TimbroProvas/reunioes-reais/2026-12-02-1000`, `AttributionRealReplayTests`):

| | Grupos com nome | Precisão | Fala remota coberta |
|---|---|---|---|
| Antes | 2 de 3 | 100% | 71,6% |
| Depois | 3 de 3 | 100% | 100% |

Na simulação dos votos de legenda nessa reunião, o Dice dava 10 votos certos e 1 falso; os pares de palavras, 10 certos e nenhum falso.

**O que não foi verificado:** a reunião de 3h25 do mesmo dia (4 dos 6 grupos remotos sem nome) não tem mais a pasta da sessão, apagada no fim com **Manter áudio** desligado, então não entrou no replay. Uma reunião só não calibra os limiares: a call com 3 pessoas (Prova B) segue sendo a referência.
