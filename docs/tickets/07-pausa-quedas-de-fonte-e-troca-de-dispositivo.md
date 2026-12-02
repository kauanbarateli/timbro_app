# 07 · Pausa, quedas de fonte e troca de dispositivo

**Status:** feito, menos a verificação manual de desconectar o headset (último critério), que o Kauan confere de manhã. Roteiro em [docs/evidencias/07](../evidencias/07/README.md).

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** **Pausar** e **Continuar gravação** sem contar a pausa. Aviso quando uma fonte para de chegar, com a lacuna anotada no `.md`. Troca de microfone no meio da gravação. O repouso do Mac pausa a sessão. Disco quase cheio encerra preservando o que foi gravado. O fluxo de amplitude fica disponível para os ícones.

**Bloqueado por.** 06. **Trilha 1 · AFK · 1 dia.** **Toca:** Captura, Linha do tempo, Sessão, painel.

- [x] Testes na costura: três pausas, lacuna, disco cheio simulado e repouso simulado (`SessionPauseTests`, `TrackRecorderPauseTests`, arquivos-ouro `tres-pausas.md` e `disco-cheio.md`).
- [x] Correção de deriva no gravador, se a Prova A pedir: a prova mediu menos de 0,1 ms por minuto e a regra de 20 ms já estava no `TrackPlacer`; nada a acrescentar.
- [ ] Verificação manual: desconectar o headset no meio da gravação.

**Evidência.** Testes verdes e `.md` com lacuna anotada.
