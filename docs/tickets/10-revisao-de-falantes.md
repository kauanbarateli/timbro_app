# 10 · Revisão de falantes

**Status:** em andamento

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** **Revisar falantes** no painel salvo abre a janela de revisão. Cada grupo mostra nome, sugestão, número de falas e um trecho para ouvir. Renomear ou confirmar aplica ao grupo. Uma fala isolada pode ir para outro falante. **Salvar revisão** gera nova versão. **Sair sem revisar** mantém o arquivo.

**Bloqueado por.** 09. **Trilha 1 · AFK + aprovação · 1,5 dia.** **Toca:** Revisão, Exportação (versões), janela de revisão.

- [x] Operações de revisão testadas como funções puras sobre o Documento da sessão. (`ReviewTests`, com o arquivo-ouro `revisao-antes.md` e `revisao-depois.md`)
- [ ] Teclado: setas, Espaço, Return, ⌘S e Esc. (Implementado e testado no `ReviewModel` e no fluxo com falsos; falta apertar as teclas numa janela de verdade, no roteiro.)
- [ ] VoiceOver lê grupo, nome e número de falas. (Rótulos definidos e testados; falta ouvir o VoiceOver, no roteiro.)
- [ ] Captura de tela aprovada por você. (`docs/evidencias/10/telas/`)

**Evidência.** Arquivo antes e depois da revisão e captura aprovada. Em [`docs/evidencias/10/`](../evidencias/10/README.md): o arquivo antes e depois (do fluxo com falsos e o arquivo-ouro), as capturas da janela, o fluxo completo e o roteiro das teclas e do VoiceOver, que ainda não foram conferidos.
