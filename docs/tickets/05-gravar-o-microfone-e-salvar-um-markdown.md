# 05 · Gravar o microfone e salvar um Markdown

**Status:** em andamento

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** A primeira fatia ponta a ponta. No painel, **Iniciar gravação** grava o microfone e o contador corre. **Encerrar gravação** mostra **Preparando transcrição** e salva `Reunião de 01-12-2026 14h03.md` em Documentos/Reuniões com as falas como **Você**. O painel **Transcrição salva** oferece **Ver destino**.

**Bloqueado por.** 01. **Trilha 1 · AFK · 1,5 dia.** **Toca:** Sessão, Captura (microfone), Transcrição, Exportação, painel.

- [ ] Sessão com os estados `ready`, `recording`, `processing`, `saved`, `failed` e `needsPermission`, testada pela costura Sessão → Markdown com fonte, relógio e transcritor falsos.
- [ ] Renderizador de Markdown com testes de arquivo-ouro: acentos, front matter e linha em branco entre falas.
- [ ] Gravação atômica. Conflito de nome vira "(2)".
- [ ] Motor de transcrição atrás da interface `Transcriber`. Motor provisório documentado até o 04 escolher.
- [ ] Microfone negado leva ao painel de permissão.

**Evidência.** `.md` gerado de 1 min de fala real e testes verdes.
