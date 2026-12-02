# 17 · Ícones flutuantes e Aparência

**Status:** feito, menos o Instruments, a gravação de tela e a aprovação da comparação com os quadros por você (critérios 1 e 3 e a evidência). Os quadros, a CPU medida com o `top` e o roteiro estão em [docs/evidencias/17/README.md](../evidencias/17/README.md).

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** Pílula, Quadrado, Orbe e Timbro com amplitude real, com poses de pausa, processamento, conclusão e falha. Com **Reduzir Movimento**, poses fixas. Aba Aparência com prévia, usando amplitude simulada só ali, e aplicação persistente.

**Bloqueado por.** 07. **Trilha 2 · AFK + aprovação · 2 dias.** **Toca:** ícones, aba Aparência.

- [ ] A amplitude redesenha apenas a camada do ícone (feito: o nível mora fora do `@Observable` e só o `Canvas` do glifo o lê, com teste de `IconAmplitude`/`IconMotion` e o contador de quadros do `dump-state`). CPU medida no Instruments e registrada (falta: o `top` mediu 3,7 a 5 pontos de um núcleo gravando e zero em repouso; o Instruments fica para você).
- [x] Prévias param quando saem de vista (janela fechada, minimizada, outra aba, ou em repouso: `docs/evidencias/17/verificar-fluxo.sh`, bloco C).
- [ ] Comparação com os quadros 04, 05, 08, 09 e 10 aprovada por você.
- [x] Skills: `impeccable`, `emil-design-eng`, `animate` e `animation-performance`, adaptadas ao nativo (como, em `docs/evidencias/17/README.md`).

**Evidência.** Gravação de tela dos cinco estilos gravando e da pose com Reduzir Movimento (falta: um agente não grava a tela; no lugar há quadros em PNG, capturas da janela de verdade e a verificação ao vivo, e o roteiro da gravação está no README da evidência).
