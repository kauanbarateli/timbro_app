# 18 · Configurações: Arquivos, Instruções e Integrações

**Status:** feito, menos a aprovação das capturas das quatro abas por você (último critério). As capturas e o roteiro de aprovação estão em [docs/evidencias/18/README.md](../evidencias/18/README.md).

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** A janela de Configurações com as quatro abas dos quadros 06 e 07. Arquivos: escolher pasta e prévia do Markdown. Instruções no modo Local: idioma, nome próprio, nomes e termos preferidos e formato, congelados no início de cada sessão. Integrações: Local ativo, bloco **Extensão do navegador** com estado, **Instalar ponte**, **Testar** e **Remover**, e API e Harness como "em breve".

**Bloqueado por.** 05, 11. **Trilha 3 · AFK + aprovação · 1,5 dia.** **Toca:** janela de Configurações, preferências.

- [x] Preferências persistem depois de fechar e abrir o app (`PreferencesTests`, `SettingsModelTests` e `docs/evidencias/18/verificar-fluxo.sh`, que fecha e reabre o app de verdade).
- [x] Instruções congeladas no manifesto da sessão, com teste (`SessionInstructionsTests`, e o mesmo no app de verdade em `verificar-fluxo.sh`).
- [ ] Captura de tela das quatro abas aprovada por você.

**Evidência.** Capturas aprovadas e testes verdes.

## Depois da entrega: decisões do Kauan de 02/12

- [x] A janela segue a aparência do macOS, clara ou escura; o painel e o ícone flutuante continuam escuros. Capturas nos dois temas em [docs/evidencias/18/abas/](../evidencias/18/abas/).
- [x] **Abrir ao iniciar sessão** (aba **Geral**), ligado por padrão no primeiro uso do Timbro instalado (`LoginItemSettingTests`).
- [ ] No Timbro de `/Applications`: conferir o item em Ajustes do Sistema e reiniciar o Mac. Só você faz (o agente não roda `make install`).
