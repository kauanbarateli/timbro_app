# 30 · Organização mais rápida

**Status:** feito, menos a medida com o Claude de verdade, que é sua. Evidência em [docs/evidencias/30/README.md](../evidencias/30/README.md).

Contexto: [especificação](../ESPECIFICACAO.md) (seção 11.1) · [ticket 24](24-organizar-com-o-claude.md) · [ticket 21](21-modo-api.md) · [ticket 26](26-organizacao-de-reunioes-longas.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** A organização de uma reunião longa vai em uma visão geral e várias partes, e todas as chamadas rodam uma depois da outra (`MeetingOrganizer.organizeInParts`, um `for` simples). As partes não usam o resultado da visão geral. A única ligação entre elas é a dica `continuing`, o título do último assunto da parte anterior. Nos logs públicos de 03/12 (metadados, sem texto):

| Reunião | Chamadas | Soma das chamadas | Total |
|---|---|---:|---:|
| 1 h 30 min (81 mil caracteres) | visão geral 47 s + partes de 65, 61, 64 e 30 s | 267 s | 4 min 27 s |
| 2 h 35 min | 3 blocos de cerca de 30 s + junção de 8 s + 8 partes de cerca de 60 s | cerca de 8 min | 8 min |

Quase todo o tempo está nas chamadas ao Claude, que andam a cerca de 140 tokens de saída por segundo. Cada parte reescreve as suas falas, então a saída é grande. O intervalo entre uma chamada e outra é de cerca de 1 s, e os argumentos do `claude` já estão enxutos (`--tools ""`, `--safe-mode`, `--strict-mcp-config`, `--no-session-persistence`), então quase não há sobra de partida a cortar.

**O que entrega.** As chamadas independentes de uma reunião rodam ao mesmo tempo, até um limite: a visão geral, ou os seus blocos, junto com as partes. A reunião de 1 h 30 min sai em cerca de 1,5 min em vez de 4,5 min, e a de 2 h 35 min em cerca de 2,5 min em vez de 8. O texto pedido ao Claude não muda, então a qualidade não muda.

## Desenho

- **Concorrência limitada**, padrão 3 chamadas ao mesmo tempo, com `TaskGroup` em `organizeInParts`. A visão geral (ou os seus blocos) e as partes entram na mesma fila. A junção dos blocos espera os blocos.
- **A ordem do documento não muda.** As partes saem na ordem da transcrição, qualquer que seja a ordem em que terminam. Sem a dica `continuing`, assuntos vizinhos com o mesmo título continuam sendo juntados (`append`), como hoje.
- **O progresso de cada chamada vai para o `organizacao.json` assim que ela termina** (ticket 26), com escrita serializada. **Tentar de novo** e a retomada depois de fechar o app ou de um `kill -9` no meio de chamadas paralelas não refazem o que já passou.
- **Repetições e divisões** continuam por chamada, como hoje, dentro do mesmo limite de concorrência.
- **Falhas que encerram** (limite do plano, sem login, sem Claude Code, as da API sem repetição): as outras chamadas em andamento são canceladas, o progresso fica e o aviso é o de hoje. Um 429 de limite de pedidos não encerra por si: a reunião volta a ir uma chamada de cada vez.
- **Modo API:** o mesmo limite. O `AnthropicAPI` já usa streaming.
- **Ajustes por `defaults`, sem tela:**
  - `organize.concurrency` (1 volta ao comportamento de hoje);
  - `organize.partModel`, o modelo das partes, que por padrão é o mesmo de `organize.model`.

  O segundo deixa o Kauan experimentar o Sonnet 5.5 (`claude-sonnet-5-5`) nas partes, que só reescrevem falas, mantendo o Opus na visão geral. Isso exige um modelo por pedido no `ClaudeRequest`, no `ClaudeCLI` e no `AnthropicAPI`.
- **Log público por chamada e da reunião inteira:** tipo, parte, tentativa, duração, tokens e concorrência, sem texto.
- **Fora do recorte:** cache de prompt na API (ganho pequeno, porque o texto muda a cada chamada), saída em streaming no `claude` para detectar mais cedo uma chamada travada (é confiabilidade, não velocidade), mudar o esforço ou encurtar a visão geral (mexe na qualidade) e mudar o texto das instruções (é do ticket 29).

**Bloqueado por.** 26 (feito). **Trilha 2 · AFK · 1 dia.** **Toca:** `TimbroKit/Organization` (`MeetingOrganizer`, `ClaudeRunning` com o `ClaudeRequest`, `ClaudeCLI`, `AnthropicAPI`, `OrganizationProgress` e o diário de eventos), a leitura de `defaults` do organizador e o Claude falso do modo de depuração (`App/Sources/Timbro/DebugClaude.swift`, com demora por chamada para medir). **Não toca** `OrganizationInstructions.swift`, `OrganizationResponse.swift`, `OrganizedMarkdown.swift` nem Configurações: o ticket 29 muda esses arquivos e começa depois deste.

## Critérios de aceite

- [x] Com um Claude roteirizado que demora o mesmo tempo por chamada, a reunião de 4 partes termina em cerca de 2 chamadas de tempo, e nunca há mais de 3 chamadas ao mesmo tempo. Teste com relógio controlado ou com um contador de chamadas simultâneas.
- [x] O documento organizado é igual, byte a byte, ao da execução em série, com o mesmo Claude roteirizado (`organize.concurrency` 1 contra 3).
- [x] Uma parte recusada em paralelo é repetida e, se precisar, dividida, sem atrapalhar as outras. Os testes dos tickets 24 e 26 continuam passando.
- [x] Um limite do plano no meio cancela as outras chamadas, guarda o progresso, e **Tentar de novo** continua de onde parou.
- [x] Um `kill -9` com chamadas em andamento: ao reabrir, só o que faltava é pedido.
- [x] A reunião de mais de três horas do modo falso (`TIMBRO_FAKE_CLAUDE=very-long`) faz os blocos da visão geral em paralelo e a junção depois deles.
- [x] `organize.partModel` chega ao `claude` (`--model`) e à API (`model`) só nas partes.
- [x] O tempo total antes e depois, com o Claude falso lento, fica registrado.
- [x] `make test` e `make lint` passam.
- [ ] **A medida com o Claude de verdade gasta o plano e é do Kauan:** `docs/evidencias/24/verificar-real.sh --gastar-o-plano`, com a reunião inventada, `organize.concurrency` 1 e 3. Com `organize.partModel` Sonnet, se ele quiser comparar.

## Como ficou

- **No Claude falso**, com um décimo das demoras de 03/12: a reunião de 1 h 30 min saiu em 11,2 s em vez de 26,8 s, e a de 2 h 35 min (inventada, 6 partes) em 15,9 s em vez de 46,5 s. Em escala real, perto de 1 min 50 s e de 2 min 40 s. As estimativas do ticket eram menores: veja a conta na evidência.
- **Sem a dica `continuing` em paralelo.** Com uma chamada de cada vez, o pedido é o de antes. O que foi guardado de um jeito é aproveitado no outro.
- **429.** A volta a uma chamada de cada vez vale para o limite de pedidos da API. O Claude Code entrega qualquer 429 como limite do plano, que encerra.
- **Padrão três só no app.** Um `MeetingOrganizer` montado direto vai uma chamada de cada vez; quem lê os `defaults` é o `MeetingOrganizer.chosen`.
- **Para medir com o Claude de verdade**, a reunião do `verificar-real.sh` é curta, uma chamada só: ele ganhou `TIMBRO_FAKE_SPEECHES`, `ORGANIZE_CONCURRENCY` e `ORGANIZE_PART_MODEL`, ainda não exercitadas.

## Evidência

`docs/evidencias/30/`: tempos antes e depois com o Claude falso, os testes, o log público de uma execução e `make test` e `make lint`. Nenhum texto de reunião real.
