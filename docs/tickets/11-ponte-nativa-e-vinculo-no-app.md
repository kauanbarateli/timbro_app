# 11 · Ponte nativa e vínculo no app

**Status:** em andamento

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** `timbro-bridge` dentro do app. `make install-host` registra o host do Firefox. O app aceita o vínculo de uma aba, mostra "Meet vinculado · Firefox" no painel de gravação e envia `collect` na pausa e na retomada.

**Bloqueado por.** 03, 05. **Trilha 2 · AFK · 1,5 dia.** **Toca:** Protocolo (Swift), ponte, Vínculo (app), linha de vínculo no painel.

- [ ] Testes de contrato com as fixtures compartilhadas e de enquadramento com leitura parcial e limite de tamanho.
- [ ] Socket com permissão `0600` e conexão de outro uid recusada.
- [ ] Com o app fechado, a ponte responde `app_closed`.
- [ ] Regras de validação da especificação, seção 8.3, testadas na costura.
- [ ] Um cliente de teste que fala Native Messaging vincula, e o painel muda.

**Evidência.** Testes verdes e captura do painel com "Meet vinculado".
