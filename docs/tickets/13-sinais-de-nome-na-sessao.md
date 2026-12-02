# 13 · Sinais de nome na sessão

**Status:** em andamento

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** Com a aba vinculada, o adaptador do Meet envia orador em destaque, legenda (com texto conforme **[Q3]**) e participantes. O app valida, descarta duplicados, pausas e outras abas e grava os sinais da sessão. O popup mostra **Sem sinal de nomes** quando nada chega em 60 s.

**Bloqueado por.** 11, 12. **Trilha 3 · AFK · 1 dia.** **Toca:** Adaptador do Meet, Vínculo (app), sinais da sessão.

- [x] Testes do adaptador com as fixtures de DOM da Prova B. (`Extension/test/meet-adapter.test.ts` e `names-observer.test.ts`; as fixtures são sintéticas e espelham os seletores provisórios de `Extension/src/content/meet-selectors.ts`, que só a call de verdade confirma.)
- [x] Testes na costura com sinais em pausa, de outra aba e com `seq` repetido. (`SignalFlowTests.swift`, comparando o `sinais.jsonl` com `Golden/sinais-reuniao.jsonl`; e o e2e com a extensão real em [`docs/evidencias/13`](../evidencias/13/README.md).)
- [ ] Call curta real com os sinais gravados na sessão. (Roteiro em [`docs/evidencias/13/README.md`](../evidencias/13/README.md); é do Kauan.)

**Evidência.** `sinais.jsonl` de uma call curta e testes verdes. Já há o `sinais.jsonl` sintético do e2e, os testes verdes e o roteiro da call; falta o arquivo da call de verdade.
