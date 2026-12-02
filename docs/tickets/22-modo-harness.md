# 22 · Modo Harness

**Status:** feito, menos o primeiro critério, que é seu: instalar o conector no seu Claude Desktop e pedir o resumo de uma reunião de teste. Roteiro em [docs/evidencias/22/README.md](../evidencias/22/README.md#o-que-é-seu).

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega (Q6, decidida em 02/12/2026).** Um servidor MCP local do Timbro, que o Claude Desktop ou o Claude Code, logados na conta do Kauan, consomem. A IA é que vem ao Timbro: o app não guarda chave nem login, e nada sai do Mac sem um pedido feito no app da IA. O uso conta no plano do Kauan.

- Executável pequeno dentro do `Timbro.app` (como o `timbro-bridge`), por stdio, só leitura no começo: listar reuniões, ler uma reunião (front matter e falas) e buscar texto nas reuniões da pasta de destino.
- Instalação em um clique no Claude Desktop (pacote `.mcpb`) e por `claude mcp add` no Claude Code. Configurações › Integrações troca o "em breve" do Harness pelo estado do conector e pelos botões de instalar e remover.
- Escrever de volta (por exemplo, um resumo como seção do `.md`) fica para depois, com confirmação no app da IA.

Fora daqui: chamar o `claude -p` logado (só serve para uso pessoal, e a documentação proíbe oferecer o login do claude.ai num produto de terceiros) e o modo API com chave (Q5, ticket 21).

**Bloqueado por.** 18. **Trilha 3 · AFK · 1,5 dia.**

- [ ] O Claude Desktop lista e lê uma reunião de teste pelo conector, e responde a um pedido de resumo. **Seu:** um agente não instala no seu Claude nem gasta o seu plano. Um cliente próprio já lista, lê e busca pelo `timbro-mcp` instalado, sobre reuniões inventadas.
- [x] Nenhum caminho, nome ou trecho de reunião vai para o log fora dos dados privados do `os.Logger` (`log stream` durante a conversa e com uma pasta sem acesso, em `docs/evidencias/22/verificar-fluxo.sh`).
- [x] Remover o conector em Configurações tira a entrada do Claude Desktop e do Claude Code (`ClaudeConnectorTests` e o mesmo no app de verdade, numa pasta pessoal descartável; o passo em que o Claude Desktop instala é simulado).

## Como ficou

- `timbro-mcp` em `Contents/Helpers`, com `list_meetings`, `read_meeting` e `search_meetings`. A lógica está em `Packages/TimbroKit/Sources/TimbroKit/MCP/`.
- Sem dependência nova: o subconjunto do protocolo (revisões 2025-11-25 e 2025-06-18) foi escrito no TimbroKit. A comparação com o SDK oficial em Swift está no [README da evidência](../evidencias/22/README.md#sdk-oficial-ou-só-o-subconjunto).
- Passos futuros: a revisão 2026-07-28 do MCP (`server/discover`) e a escrita de volta no `.md`.
