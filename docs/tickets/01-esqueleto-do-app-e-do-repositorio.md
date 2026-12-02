# 01 · Esqueleto do app e do repositório

**Status:** feito

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** `make run` abre o Timbro com o ícone Redondo flutuando sobre todas as janelas, inclusive em tela cheia e em outros Spaces. O ícone é arrastável e lembra a posição. Existe um item na barra de menus. O clique no ícone abre o painel **Gravar reunião** do quadro 02, ainda sem ação real. `make test` roda os testes do pacote Swift e da extensão.

**Bloqueado por.** Nenhum. **Trilha 1 · AFK · 1 dia.** **Toca:** estrutura do repositório inteira.

- [x] Projeto do app gerado por XcodeGen a partir de `project.yml`, com `.xcodeproj` fora do git.
- [x] Pacote TimbroKit com um teste passando. Projeto TypeScript da extensão com um teste passando em vitest.
- [x] `make test`, `make run` e `make ext-run` funcionam com `DEVELOPER_DIR` apontando para o Xcode.
- [x] O painel é um `NSPanel` que não ativa o app: abrir o painel não tira o foco do Firefox.
- [x] Assinatura lida de um xcconfig local fora do git. Sem identidade, o build assina ad-hoc e avisa que as permissões vão ser pedidas a cada build.
- [x] Info.plist com as descrições de uso de microfone e de áudio do sistema. Ícone do app gerado a partir de `Timbro.icns`.
- [x] AGENTS.md atualizado com os comandos reais.

**Evidência.** Captura de tela do ícone sobre o Firefox em tela cheia e saída do `make test`.

Registrada em [docs/evidencias/01](../evidencias/01/README.md): saída do `make test`, assinatura, verificação de foco com ícone e painel sobre apps em tela cheia, e a comparação do painel com o quadro 02. A captura de tela real do ícone sobre o Firefox em tela cheia **está pendente do Kauan**: o agente não tem gravação de tela. Os passos estão no README da pasta.
