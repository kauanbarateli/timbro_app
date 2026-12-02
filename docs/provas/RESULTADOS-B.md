# Prova B · Identificação · resultados

Registro da Prova B no modelo do [PROVAS.md](../PROVAS.md#modelo-de-registro). **Estado em 2026-12-01: só o B1 foi executado.** B2 a B9 dependem de calls com pessoas e estão preparados em [`spikes/meet-signals/ROTEIRO.md`](../../spikes/meet-signals/ROTEIRO.md). Nenhuma decisão de atribuição, legenda ou limiar está tomada: faltam dados, e este arquivo não inventa números.

## Prova B · 2026-12-01 · Mac M5 16 GB · macOS 27.2.1 · Firefox 161 · Xcode 27.2 · Swift 6.4.2 · Node 26.13

| Cenário | Método | Passou | Medida | Observação |
|---|---|---|---|---|
| B1 · hello e status | `web-ext run` em perfil limpo, dirigido por Marionette (`scripts/b1.mjs`) | sim | popup mostra "Pronto para vincular." com o app em `recording` | `hello` chega ao host com `receivedAt`; o host responde `status` |
| B1 · vínculo | idem, clique em **Vincular esta aba** | sim | `link.request` com `meetingCode`, `tabId` e `observedAt` no `sinais.jsonl`; `link.ack` volta; popup "Vinculada à gravação" | Meet com código fictício (`abc-defg-hij`), sem login, sem call |
| B1 · desvínculo | clique em **Desvincular** | sim | `link.close` com `reason: user` no host | |
| B1 · app ocioso | host em modo `idle` | sim | "Inicie a gravação no Timbro para vincular." | |
| B1 · app fechado | host em modo `app_closed` | sim | `bridge.error` com `app_closed`; popup "Abra o Timbro."; **Vincular** desabilitado | |
| B1 · ponte não instalada | manifesto renomeado | sim | Firefox derruba a porta com "No such native application"; popup "Instale a ponte em Timbro › Configurações › Integrações." | |
| B1 · recuperação | manifesto de volta | sim | **Reconectar** volta a "Pronto para vincular." | |
| B2 · censo do DOM | | pendente | | Precisa de call com 2 ou 3 pessoas e das quatro amostras (grade e destaque, com e sem legendas) |
| B3 · turnos roteirizados | | pendente | | 2 rodadas do roteiro falado, 26 turnos |
| B4 · legendas | | pendente | | 2 rodadas com legendas ligadas, 26 turnos. B3 + B4 passam dos 30 turnos do resultado mínimo |
| B5 · tela compartilhada | | pendente | | |
| B6 · nomes iguais | | pendente | | O `x.pid` do bloco é o candidato a distinguir homônimos |
| B7 · recarga | | pendente | | O vínculo é guardado em `storage.session` e retomado quando o script volta; falta medir o tempo sem sinal |
| B8 · aba em segundo plano | | pendente | | |
| B9 · background ocioso | | pendente | | A porta aberta com `connectNative` deve manter a página de eventos viva; falta confirmar em 10 min |

**Como o B1 rodou.** `scripts/install-host.sh`, depois o Firefox pelo `web-ext run --source-dir extension/dist` com `MOZ_REMOTE_ALLOW_SYSTEM_ACCESS=1` e `-marionette`, e `node scripts/b1.mjs`. A aba de Meet fica vazia (o perfil não tem login) e o popup abre numa aba com `?alvo=meet`, que mira essa aba. Resultado: **13 de 13 verificações**. O que o B1 **não** prova: nenhum sinal de fala, legenda ou participante foi lido de uma call de verdade, o seletor do Meet nunca viu um DOM real, e a extensão não rodou no seu perfil logado.

**Decisões (do que já se sabe):**

- **A ponte Firefox → host Swift funciona**, nas duas pontas do requisito: `hello` e `link.request` chegam ao host com `receivedAt`, e o caso sem app volta `app_closed`. Resultado mínimo do B1 atendido.
- **O host nativo não pode ficar em Desktop, Documentos nem Downloads.** Com o binário em `~/Desktop/…`, o Firefox iniciou o processo e ele ficou 75 s parado dentro do `dyld`, preso no `open()` do próprio executável (visto com `sample`). O popup ficou em "Conectando…". A causa mais provável é a proteção de pastas do macOS (TCC), já que o Firefox, e não o Terminal, é o processo pai; não confirmei o motivo exato. O que está confirmado: copiar o mesmo binário para `~/Library/Application Support/Timbro/spike/` e apontar o manifesto para lá fez a ponte conectar na hora. O instalador de prova faz essa cópia. **Vale para o ticket 11:** o executável da ponte nativa precisa morar no pacote do app em `/Applications` ou em `~/Library/Application Support/Timbro/`, e o instalador da ponte não pode apontar para Desktop, Documentos ou Downloads.
- **O estado "conectando" não pode parecer "pronto".** A primeira versão do popup mostrava "Pronto para vincular" enquanto o host ainda não tinha respondido. Agora há o estado "Conectando à ponte…", sem botão de vincular. Para o ticket 12: o popup só libera **Vincular** depois do `status` do app.
- **Quem manda no cenário é a extensão.** A extensão repete o cenário ao host a cada conexão, então o comando `cenario` do host só vale até a próxima mensagem dela. Só afeta a prova.
- **A mudança de estado do app não chega à extensão no contrato atual.** O `status` só sai em resposta a `hello`. Sem ele, o popup só descobre que a gravação começou ou acabou ao reabrir. Ver proposta P11 no [README do Protocol](../../Protocol/README.md).

**Pendente, e o que decide cada coisa quando os dados chegarem:**

| Decisão do PROVAS.md | Depende de | Como sai |
|---|---|---|
| Resultado mínimo: um tipo de sinal com 95% de precisão e p90 de até 2 s, em 30 turnos ou mais | B3 e B4 | `node score/cli.ts pontuar` com B3 e B4 somados. Linhas por tipo (`speaking`, `caption`) e por estratégia do adaptador (`x.src`) |
| Legenda muito melhor que o orador em destaque | B3 contra B4, com a mesma pessoa em cada | Diferença de precisão e cobertura no mesmo comando; o popup passa a recomendar as legendas **[Q3]** |
| Sinais param em segundo plano | B8 | Contagem de sinais e atraso em cada minuto, por `x.vis` |
| Background suspenso com a porta aberta | B9 | `exit` e novo `start` no `host.jsonl`; senão, `ping` de 25 s |
| Recarga sem retomada | B7 | Intervalo entre o último sinal antes da recarga e o primeiro depois |
| Precisão e cobertura **de sugestão** (95% e 80%) | Atribuição da especificação, seção 9, sobre a diarização da Prova A2 | Fora da Prova B sozinha: precisa dos sinais daqui e da diarização do ticket 04 |
| Atrasos e limiares iniciais da atribuição | B3, B4 e B8 | Mediana e p90 de atraso por tipo de sinal, já com a correção automática do indicador de fala |

**Muda a estimativa?** Não, por enquanto. O ticket 03 continua **em andamento**: o B1 está feito, e B2 a B9 e a decisão sobre legendas esperam as calls. O achado da pasta do host é um detalhe de empacotamento do ticket 11, não de arquitetura.

## O que existe para a rodada de calls

| Peça | Onde |
|---|---|
| Extensão MV3 de prova (Firefox, id `timbro-spike@kauanbarateli`) | `spikes/meet-signals/extension/` |
| Host Swift `com.kauanbarateli.timbro.spike`, com modos `normal`, `idle` e `app_closed` | `spikes/meet-signals/host/` |
| Instalação e remoção do host | `scripts/install-host.sh` e `scripts/uninstall-host.sh` |
| Pontuação (cobertura, precisão, atraso) e derivação do rascunho da referência | `node score/cli.ts pontuar` e `derivar` |
| Roteiro das calls | `spikes/meet-signals/ROTEIRO.md` |
| Contrato v1 (esquema, fixtures, cenários) | `Protocol/` |

## Seção para completar com os dados

Quando B2 a B9 existirem, esta seção recebe: a tabela acima preenchida; a saída de `pontuar` por cenário com o número de turnos; os seletores que funcionaram (e os que quebraram); as amostras de DOM revisadas em `spikes/meet-signals/fixtures/dom/`; os atrasos e limiares iniciais da atribuição; e a decisão sobre legendas, para a especificação.
