# 11 · Ponte nativa e vínculo no app

**Status:** em andamento

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** `timbro-bridge` dentro do app. `make install-host` registra o host do Firefox. O app aceita o vínculo de uma aba (pedido sozinho pela extensão quando a gravação começa com o Firefox como origem, ou pelo clique), mostra "Meet vinculado · Firefox" no painel de gravação e envia `collect` na pausa e na retomada.

**Bloqueado por.** 03, 05. **Trilha 2 · AFK · 1,5 dia.** **Toca:** Protocolo (Swift), ponte, Vínculo (app), linha de vínculo no painel.

- [x] Testes de contrato com as fixtures compartilhadas e de enquadramento com leitura parcial e limite de tamanho.
- [x] Socket com permissão `0600` e conexão de outro uid recusada. (O teste injeta o uid esperado, porque o agente não abre conexão como outro usuário sem `sudo`.)
- [x] Com o app fechado, a ponte responde `app_closed`.
- [x] Regras de validação da especificação, seção 8.3, testadas na costura.
- [x] Um cliente de teste que fala Native Messaging vincula, e o painel muda.
- [x] Funciona com a extensão real, num Firefox de perfil novo, contra o app (e2e, 49 verificações).
- [x] Vínculo automático quando a gravação começa com o Firefox como origem (D8, revista em 02/12): testes do vínculo automático e `status.sourceBrowser` no contrato. E2e em [`docs/evidencias/11/vinculo-automatico/`](../evidencias/11/vinculo-automatico/).
- [ ] Captura do painel com "Meet vinculado" aprovada por você.
- [ ] Vínculo conferido no seu Firefox de verdade, com um Meet real (roteiro em `docs/evidencias/11/README.md`).

**Evidência.** Testes verdes e captura do painel com "Meet vinculado". Em [`docs/evidencias/11/`](../evidencias/11/): resultado do e2e, imagens do painel (sem gravação de tela, que o agente não tem), imagens do popup durante o e2e, saída de `make test`, `make lint` e `make build`, e o roteiro da manhã.
