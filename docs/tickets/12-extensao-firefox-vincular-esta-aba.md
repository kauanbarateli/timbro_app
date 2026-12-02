# 12 · Extensão Firefox: vincular esta aba

**Status:** em andamento

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** A extensão MV3 instalada como temporária por `make ext-run`. O popup mostra todos os estados da especificação, seção 8.5. **Vincular esta aba** cria o vínculo pela ponte. Recarregar a aba retoma o vínculo, e fechar ou navegar encerra. Um selo no ícone da barra indica aba vinculada.

**Bloqueado por.** 03. **Trilha 3 · AFK + aprovação · 1,5 dia.** **Toca:** Extensão (background, popup, manifesto), Protocolo (TypeScript).

- [x] Máquina de estados do vínculo testada com uma porta nativa falsa.
- [x] Testes de contrato com as fixtures compartilhadas.
- [x] `web-ext lint` sem erros.
- [x] Funciona contra o host da Prova B.
- [ ] Funciona contra o app, depois do 11.
- [ ] Captura de tela do popup aprovada por você.

**Evidência.** Testes verdes e gravação de tela curta do vínculo e da recarga. Em [`docs/evidencias/12/`](../evidencias/12/): resultado do e2e contra o host da Prova B, imagens do popup em cada estado (sem gravação de tela, que o agente não tem) e o roteiro da manhã.
