# 12 · Extensão Firefox: vincular esta aba

**Status:** a fazer

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** A extensão MV3 instalada como temporária por `make ext-run`. O popup mostra todos os estados da especificação, seção 8.5. **Vincular esta aba** cria o vínculo pela ponte. Recarregar a aba retoma o vínculo, e fechar ou navegar encerra. Um selo no ícone da barra indica aba vinculada.

**Bloqueado por.** 03. **Trilha 3 · AFK + aprovação · 1,5 dia.** **Toca:** Extensão (background, popup, manifesto), Protocolo (TypeScript).

- [ ] Máquina de estados do vínculo testada com uma porta nativa falsa.
- [ ] Testes de contrato com as fixtures compartilhadas.
- [ ] `web-ext lint` sem erros.
- [ ] Funciona contra o host da Prova B e, depois do 11, contra o app.
- [ ] Captura de tela do popup aprovada por você.

**Evidência.** Testes verdes e gravação de tela curta do vínculo e da recarga.
