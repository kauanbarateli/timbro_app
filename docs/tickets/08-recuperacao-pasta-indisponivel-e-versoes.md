# 08 · Recuperação, pasta indisponível e versões

**Status:** a fazer

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** Ao reabrir depois de uma queda, o painel **Gravação interrompida** oferece **Processar o que foi gravado** e **Descartar**. Com a pasta indisponível, **Escolher outro local** salva sem reprocessar. Arquivo editado por fora faz a revisão sair como nova versão. Sessões e áudio são limpos conforme a retenção **[Q4]**.

**Bloqueado por.** 07. **Trilha 2 · AFK · 1 dia.** **Toca:** Sessão (persistência), Exportação, painel.

- [ ] Teste que encerra a sessão no meio e recupera manifesto e faixas.
- [ ] Testes de pasta removida, hash diferente gerando nova versão e limpeza após 7 dias com relógio falso.
- [ ] Verificação manual: `kill -9` no app durante a gravação e recuperação ao reabrir.

**Evidência.** Testes verdes e captura do painel de recuperação.
