# 06 · Áudio da reunião em faixa separada

**Status:** feito, menos a chamada real de WhatsApp (último critério e a evidência), que o Kauan confere de manhã. Roteiro em [docs/evidencias/06](../evidencias/06/README.md).

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** Escolher a origem no painel, como Firefox, WhatsApp ou outro app com áudio. O app grava microfone e áudio da reunião em faixas alinhadas, e o seletor mostra o escopo real da captura. A permissão de áudio do sistema é tratada. No `.md`, as falas remotas aparecem como **Participante 1**, ainda sem diarização, intercaladas por tempo com as suas.

**Bloqueado por.** 02, 05. **Trilha 1 · AFK + call curta · 1 dia.** **Toca:** Captura, Sessão, painel.

- [x] Método de captura da Prova A atrás de `AudioSource`: tap de processo do app como padrão e ScreenCaptureKit como alternativa.
- [x] Faixas contínuas na linha do tempo, com teste de alinhamento usando fontes falsas (`SessionMeetingAudioTests`, `TrackPlacerTests`, `TrackRecorderTests`).
- [x] Indicadores das duas fontes no painel de gravação, como no quadro 03 (subtítulo "Microfone e áudio da reunião ativos", aviso "Sem áudio do Firefox").
- [ ] Uma chamada real no WhatsApp gera o `.md` com as duas pessoas, conferido por você.

**Evidência.** `.md` da chamada de WhatsApp com conteúdo de teste.
