# 13 · Sinais de nome na sessão

**Status:** a fazer

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** Com a aba vinculada, o adaptador do Meet envia orador em destaque, legenda (com texto conforme **[Q3]**) e participantes. O app valida, descarta duplicados, pausas e outras abas e grava os sinais da sessão. O popup mostra **Sem sinal de nomes** quando nada chega em 60 s.

**Bloqueado por.** 11, 12. **Trilha 3 · AFK · 1 dia.** **Toca:** Adaptador do Meet, Vínculo (app), sinais da sessão.

- [ ] Testes do adaptador com as fixtures de DOM da Prova B.
- [ ] Testes na costura com sinais em pausa, de outra aba e com `seq` repetido.
- [ ] Call curta real com os sinais gravados na sessão.

**Evidência.** `sinais.jsonl` de uma call curta e testes verdes.
