# 08 · Recuperação, pasta indisponível e versões

**Status:** feito, menos o `kill -9` com captura real (último critério), que o Kauan confere de manhã. O mesmo teste com o modo falso passou. Roteiro em [docs/evidencias/08](../evidencias/08/README.md).

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** Ao reabrir depois de uma queda, o painel **Gravação interrompida** oferece **Processar o que foi gravado** e **Descartar**. Com a pasta indisponível, **Escolher outro local** salva sem reprocessar. Arquivo editado por fora faz a revisão sair como nova versão. Sessões e áudio são limpos conforme a retenção **[Q4]**.

**Bloqueado por.** 07. **Trilha 2 · AFK · 1 dia.** **Toca:** Sessão (persistência), Exportação, painel.

- [x] Teste que encerra a sessão no meio e recupera manifesto e faixas (`SessionRecoveryTests`: a gravação cai com uma pausa e uma lacuna registradas, o app reabre, **Processar o que foi gravado** gera o `.md` do arquivo-ouro `recuperada-com-pausa-e-lacuna.md`).
- [x] Testes de pasta removida (`SessionExportPendingTests`), hash diferente gerando nova versão (`ExportVersionTests`) e limpeza após 7 dias com relógio falso (`SessionStoreTests`, `SessionExportPendingTests`).
- [ ] Verificação manual: `kill -9` no app durante a gravação e recuperação ao reabrir. Feita com o modo falso (`verificar-fluxo.sh`, cenários A e B); **falta com captura real**, pelo roteiro de `docs/evidencias/08/README.md`.

**Evidência.** Testes verdes e captura do painel de recuperação (`docs/evidencias/08/telas/20-interrompida.png`).
