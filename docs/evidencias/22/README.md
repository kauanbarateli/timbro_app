# Evidências do ticket 22 · Modo Harness: o conector MCP

O agente que fez o ticket não mexe no Claude Desktop nem no Claude Code do Kauan, não abre o pacote no Claude Desktop, não aceita diálogos e não gasta o plano dele. A prova daqui tem três camadas:

1. testes na costura do TimbroKit (60 testes em `Packages/TimbroKit/Tests/TimbroKitTests/MCP/`);
2. o Timbro de verdade (build Debug, `--fake-session`) instalando e removendo pelos botões, numa pasta pessoal descartável, com o CLI `claude` de verdade apontado para ela;
3. um cliente MCP próprio ([cliente-mcp.py](cliente-mcp.py)) que sobe o `timbro-mcp` instalado e manda JSON-RPC sobre reuniões inventadas.

**O que é seu:** [instalar no seu Claude Desktop e pedir o resumo de uma reunião de teste](#o-que-é-seu). É o primeiro critério do ticket, e o único que ficou em aberto.

## O que ficou pronto

- **`timbro-mcp`**, um executável dentro do `Timbro.app` (`Contents/Helpers`, ao lado do `timbro-bridge`). Fala MCP por stdio e só lê. Tem cerca de 18 MB no build Debug.
- Três ferramentas: `list_meetings`, `read_meeting` e `search_meetings`.
- A pasta lida é a de **Configurações › Arquivos**, relida a cada chamada: trocar a pasta vale sem reiniciar o Claude.
- Em **Configurações › Integrações**, o "em breve" do Harness deu lugar ao estado do conector e a um bloco como o da ponte: **Instalar no Claude Desktop**, **Instalar no Claude Code**, **Remover** e, quando o `claude` não é achado, o comando para copiar.

![Integrações com o conector instalado](fluxo/3-instalado.png)

Capturas nos dois temas, também sem Claude Desktop, sem o comando `claude` e depois de remover: [fluxo/render/](fluxo/render/).

## SDK oficial ou só o subconjunto

Escolha: **implementar o subconjunto, sem dependência nova.**

| | SDK oficial ([modelcontextprotocol/swift-sdk](https://github.com/modelcontextprotocol/swift-sdk) 0.12.1, de 07/05/2026) | Subconjunto no TimbroKit |
|---|---|---|
| Código que entra no app | 47 arquivos Swift (cerca de 520 KiB) no módulo `MCP`, com transportes HTTP, cliente e OAuth | `MCPServer` e `MCPStdio`, cerca de 200 linhas |
| Dependências | `swift-system`, `swift-log`, `eventsource`, `swift-nio` e `swift-docc-plugin`, este preso ao ramo `main` | nenhuma |
| Protocolo | o README anuncia a revisão 2025-11-25 | 2025-11-25 e 2025-06-18 |

O que o ticket usa é pequeno: stdio, `initialize`, `ping`, `tools/list` e `tools/call`. O executável lê conteúdo privado, e o projeto fixa uma única dependência externa (FluidAudio). Vale rever se um dia entrarem recursos, prompts, HTTP ou escrita de volta.

## Protocolo

Conferido na especificação oficial ([ciclo de vida](https://modelcontextprotocol.io/specification/2025-11-25/basic/lifecycle), [transportes](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports), [ferramentas](https://modelcontextprotocol.io/specification/2025-11-25/server/tools)):

- uma mensagem JSON-RPC 2.0 por linha; na saída só vão respostas do protocolo; o processo termina quando a entrada fecha;
- `initialize` devolve a versão pedida, se for uma das duas, ou a 2025-11-25, e só a capacidade `tools`;
- erros: `-32700` (linha que não é JSON), `-32600` (pedido inválido ou linha acima de 1 MB), `-32601` (método desconhecido) e `-32602` (ferramenta ou cursor desconhecido); notificações não têm resposta;
- uma falha da ferramenta (pasta sem acesso, reunião inexistente) volta como resultado com `isError`, em português, sem caminho.

A revisão atual da especificação é a [2026-07-28](https://modelcontextprotocol.io/specification/2026-07-28/basic/versioning), que troca o `initialize` por pedidos sem estado e `server/discover`. O `timbro-mcp` não a implementa: responde `-32601` à sonda, e um cliente das duas eras volta ao `initialize`, como a especificação manda. Acrescentá-la é um passo futuro.

## Ferramentas

| Ferramenta | Argumentos | Devolve |
|---|---|---|
| `list_meetings` | `limit` (1 a 200, padrão 30), `offset` | JSON com `total` e as reuniões, da mais nova para a mais antiga: `id`, `title`, `date`, `duration`, `source`, `speakers`, `reviewed`, `file` e `other_files` |
| `read_meeting` | `id` (a sessão, que dá a versão que vale, ou o nome exato de um arquivo), `offset` | O `.md`: front matter e falas. Acima de 60 mil caracteres sai em partes, cortadas em fim de linha, com a instrução para continuar |
| `search_meetings` | `query`, `limit` (1 a 100, padrão 20) | Os trechos, com reunião, horário e falante. Ignora maiúsculas e acentos; todas as palavras têm de estar na mesma fala |

As três são anotadas como só leitura (`readOnlyHint`) e fechadas (`openWorldHint: false`). As instruções do servidor avisam ao Claude que o texto de uma reunião é dado, não ordem.

O que pode ser lido: os `.md` do **topo** da pasta de destino que têm o front matter do Timbro (`timbro` e `sessao`). Outras notas, subpastas, arquivos ocultos, atalhos e arquivos acima de 10 MB ficam de fora. O `id` nunca vira caminho: é comparado com a lista.

## Instalação

### Claude Desktop (`.mcpb`)

O Timbro gera `~/Library/Application Support/Timbro/Conector/Timbro.mcpb` (um zip com `manifest.json` 0.3 e `server/timbro-mcp`) e o abre com o Claude Desktop, que mostra o próprio diálogo. Quem instala é o Claude Desktop, que copia o executável para a pasta dele. A janela atualiza o estado quando você volta a ela.

O que o Timbro assume sobre as pastas do Claude Desktop foi lido, sem escrever nada, no pacote do Claude Desktop 18.19841.1 instalado neste Mac: extensões em `Claude Extensions/<id>/`, ajustes em `Claude Extensions Settings/<id>.json`, lista em `extensions-installations.json`. São detalhes internos dele e podem mudar. **Remover** apaga só a extensão cujo manifesto tem o nome e o autor do Timbro, os ajustes dela e a linha dela na lista.

### Claude Code

**Instalar no Claude Code** roda `claude mcp add --scope user timbro -- <executável>`; **Remover** roda `claude mcp remove --scope user timbro`. O Timbro nunca edita o `.claude.json`: só o lê para dizer o estado. Um servidor `timbro` de outra origem não é tocado.

O executável apontado é o de dentro do app quando o Timbro está em `/Applications`. Fora dali, uma cópia em `~/Library/Application Support/Timbro/bin/`, que sobrevive ao `make clean` e ao worktree.

O formato foi conferido no CLI 2.1.334 com uma pasta pessoal descartável (sem `claude -p`): `add` grava `mcpServers.timbro` no `.claude.json`, repetir o `add` falha com "already exists", e `remove` apaga a entrada.

## Privacidade

- O conector não manda nada sozinho. Por ele, o texto de uma reunião vai para o Claude quando um pedido seu faz o Claude chamar uma ferramenta, e passa a seguir as regras da sua conta, inclusive o registro de conversas e o log que o próprio Claude guarda.
- No log do sistema, o `timbro-mcp` grava o nome da ferramenta chamada. Erros com caminho vão como dado privado do `os.Logger`. Nenhum título, nome, trecho ou caminho aparece: conferido com `log stream` durante a conversa e com uma pasta sem acesso ([fluxo/log-mcp.txt](fluxo/log-mcp.txt), linha `Pasta de destino: <private>`).
- O Timbro não guarda chave nem login.

## Verificação de ponta a ponta

```bash
docs/evidencias/22/verificar-fluxo.sh
```

O script copia o app, renomeia o executável e troca o prefixo das notificações de depuração (para não cruzar com um Timbro aberto), cria reuniões inventadas e uma pasta pessoal descartável com um Claude Desktop de mentira. Ele não toca som e não precisa de permissão do macOS. O passo "o Claude Desktop instalou" é simulado pelo script, extraindo o `.mcpb` gerado como o Claude Desktop faz.

Resultado da última rodada: [fluxo/resultado.txt](fluxo/resultado.txt), "Tudo certo". Os despejos do estado estão em `fluxo/*.json`, e as conversas JSON-RPC em [fluxo/conversa-claude-desktop.jsonl](fluxo/conversa-claude-desktop.jsonl) e [fluxo/conversa-claude-code.jsonl](fluxo/conversa-claude-code.jsonl).

Ganchos novos, usados pelo script: `timbro-debug.swift settings claude-refresh|claude-desktop-install|claude-code-install|claude-remove` e o campo `settings.integrations.claude` do `dump-state`. As ações só agem quando o conector vive numa pasta descartável (`--fake-session` ou `--preferences-suite`, com `TIMBRO_CONNECTOR_HOME` opcional).

## O que está nos testes

- protocolo: negociação de versão, `ping`, `tools/list`, erros e notificações;
- stdio: várias mensagens seguidas, linha grande demais, última linha sem quebra, entrada vazia;
- ferramentas: lista, versões da mesma sessão, paginação, busca com acentos e falante, notas que não são do Timbro, atalhos, pasta que não existe;
- `.mcpb`: manifesto, bit de execução no zip, troca do pacote anterior;
- preferências: a pasta de destino do app;
- instaladores: estados, instalar, atualizar, servidor alheio, sem o comando `claude`, remover nos dois e remoção parcial.

## O que não foi verificado

- Abrir o `.mcpb` no seu Claude Desktop, o diálogo dele e a primeira chamada de dentro dele.
- Se o macOS pede, em nome do Claude, acesso à pasta **Documentos** (a pasta de destino padrão é `Documentos/Reuniões`). É o esperado; se pedir, permita. Se negar, as ferramentas respondem que não há acesso à pasta.
- Uma conversa de verdade com um modelo: nenhuma chamada gastou o seu plano.

## Limites

- O Claude Desktop guarda uma cópia do executável. Depois de atualizar o Timbro, a janela mostra **Instalado, de outra versão do Timbro**: instale de novo.
- `make uninstall` não mexe no conector. Use **Remover** antes. Depois do `make install`, instale o conector de novo pelo Timbro de `/Applications`, para o Claude Code apontar para o app instalado.
- Depois de **Remover**, feche e abra o Claude Desktop se ele estiver aberto.
- Uma configuração do Claude Code fora do lugar padrão (`CLAUDE_CONFIG_DIR`) não é vista nem alterada.
- A busca lê os arquivos a cada chamada, sem índice. Serve para centenas de reuniões.

## O que é seu

Cerca de 10 minutos, sem custo além de um pedido normal no Claude.

1. Feche o Timbro e abra o desta versão com `make run`. Tenha uma reunião de teste salva (1 minuto de fala sua basta).
2. Em **Configurações › Integrações**, no bloco **Harness: conector para o Claude**, clique **Instalar no Claude Desktop** e confirme no diálogo do Claude.
3. Volte ao Timbro: o bloco deve mostrar **Instalado (versão 0.1.0)**, e a linha Harness, **Conectado**.
4. No Claude Desktop, numa conversa nova, peça: "Liste minhas reuniões do Timbro e resuma a mais recente". Permita as ferramentas quando ele pedir, e o acesso a Documentos se o macOS perguntar.
5. Confira o resumo contra o `.md`. Se bater, marque o primeiro critério em [docs/tickets/22-modo-harness.md](../../tickets/22-modo-harness.md).
6. Opcional: **Instalar no Claude Code**, abra uma sessão nova e peça o mesmo. Para desfazer, **Remover**.
