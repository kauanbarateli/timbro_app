# Evidências do ticket 24 · Organizar com o Claude

A prova daqui tem quatro camadas:

1. testes no `TimbroKit` (pedido, partes, conferência, `.md` organizado, `Session`, e o processo de verdade contra um `claude` falso em shell);
2. o Timbro de verdade (build Debug, `--fake-session`) percorrendo o fluxo numa cópia isolada, com o Claude falso;
3. chamadas de verdade ao Claude Code deste Mac, só com reuniões inventadas, com o consumo anotado;
4. capturas de Configurações › Arquivos, desenhadas pelo próprio app.

Nenhuma reunião real foi ao Claude, ao git ou ao log.

## Como o app chama o Claude Code

Claude Code 2.1.334 (`claude --help` desta máquina). Cada chamada:

```text
claude -p --output-format json
       --tools "" --strict-mcp-config --safe-mode --restricted
       --no-session-persistence --disable-slash-commands --permission-prompts none
       --model opus --effort medium|low --system-prompt <instruções fixas>
```

| Opção | Para quê |
|---|---|
| `-p --output-format json` | modo não interativo; o envelope diz se houve erro, o motivo de parada e o consumo |
| `--tools ""` | nenhuma ferramenta embutida |
| `--strict-mcp-config`, `--safe-mode`, `--restricted` | sem servidor MCP, hook, plugin, `CLAUDE.md` ou configuração do usuário |
| `--no-session-persistence` | o texto da reunião não fica nas sessões do Claude Code |
| `--disable-slash-commands`, `--permission-prompts none` | sem skills, e nada espera aprovação |
| `--system-prompt` | só as instruções do app, que são fixas; **o texto da reunião vai só pela entrada padrão**, que outros processos não enxergam |

- Roda numa pasta temporária vazia, apagada em seguida.
- O ambiente passa só o necessário (`HOME`, `PATH` montado, idioma, proxy). Chaves de API e variáveis de provedor ficam de fora: vale o login da conta no Claude Code.
- Tempo limite de 600 s por chamada; depois, `SIGTERM` e, 3 s depois, `SIGKILL`. Fechar o Timbro encerra o processo.
- `--bare` não serve: nunca lê o login guardado (OAuth e Keychain).
- **Login:** `claude auth status --json`, que só lê o login guardado e não chama o modelo.
- **Aberto pelo Finder:** o `PATH` é mínimo. O app procura nos lugares dos instaladores (`~/.local/bin`, `~/.claude/local`, `/opt/homebrew/bin`, `/usr/local/bin`, `~/.npm-global/bin`, `~/.bun/bin`, `~/.volta/bin`, `~/Library/pnpm`) e, sem achar, pergunta ao shell de login (`command -v claude`, primeiro `-lc`, depois `-ilc`, 8 s cada). É a mesma `ClaudeLocator` que o conector (ticket 22) usa para o `claude mcp add`: as duas buscas viraram uma.
- **Modelo:** `opus`. `defaults write com.kauanbarateli.timbro organize.model <apelido ou ID>` troca.

## Reunião longa e conferência

Até 24 000 caracteres de transcrição, uma chamada só (`effort medium`). Acima disso, uma passada sobre a reunião inteira tira resumo, decisões e tarefas (`medium`), e as falas limpas vão em partes, uma por vez (`low`), com o assunto em andamento passado adiante. A primeira recusa encerra, para não gastar o plano à toa. O teste `threeHourMeetingFits` monta uma reunião sintética de 3 h com um Claude falso que corta respostas acima de 40 000 caracteres, como um limite de resposta.

O Claude devolve só o número de cada fala e o texto limpo; horário, quem fala, marcadores e lacunas saem do documento da sessão. A resposta é recusada quando está vazia, cortada (sem a marca final, ou parada por `max_tokens`), sem as seções na ordem, com falas faltando, repetidas ou inventadas, juntando falas de pessoas diferentes, fora do formato, ou muito menor que o original (resumida em vez de limpa).

## O fluxo no app, com o Claude falso

`docs/evidencias/24/verificar-fluxo.sh` monta uma cópia do Timbro com outro nome de executável, outro identificador e outro prefixo de depuração (os comandos não chegam ao Timbro de quem usa a máquina), com preferências, pasta de trabalho e socket próprios, sem som. Ela aparece no Dock como **Timbro TESTE**. Os botões são acionados como o VoiceOver aciona (`a11y press`), o que não toma o teclado. A cópia roda com `TIMBRO_CLICK_THROUGH=1` (só no build Debug): os cliques de quem usa o Mac atravessam o ícone e o painel dela, e um clique fora não fecha o painel. A saída está em [`fluxo-com-falsos/resultado.txt`](fluxo-com-falsos/resultado.txt), os estados em `fluxo-com-falsos/estados/`, e os `.md` de antes, depois e depois da revisão em `fluxo-com-falsos/A1-transcricao.md`, `A2-organizada.md` e `B1-revisada-e-organizada.md`.

As 63 verificações passaram:

| Cenário | O que se viu |
|---|---|
| A · salva e organiza | enquanto o Claude trabalha fica a transcrição; depois o mesmo arquivo vira a versão 2, com `organizado: true`, as quatro seções e cada fala com o horário e o nome que o app deu |
| B · revisão | salvar a revisão pede nova organização, e o arquivo traz o nome confirmado |
| C · limite do plano | fica a transcrição e o painel diz o motivo; o botão **Tentar de novo** falha de novo (e volta) e depois organiza |
| D · outras falhas | resposta cortada, tempo esgotado, sem login e sem Claude Code, cada uma com o seu texto e o botão |
| E · painel fechado no meio | o Claude termina e só então a pasta da sessão é apagada; se falhar, o painel pronto abre sozinho com **Reunião não organizada**; **Tentar de novo** fecha o painel e organiza, e **Entendi** tira o aviso |
| F · arquivo editado por fora | fica byte a byte; a organizada sai em "(organizado).md" |
| G · `kill -9` no meio | o `.md` fica inteiro, e a organização é refeita ao reabrir |
| H · interruptor e Configurações | desligado, nenhuma chamada; a aba diz se achou o Claude Code e se há login |
| J · teclado | no painel salvo aberto pela pessoa, Shift-Tab vai de **Revisar falantes** a **Tentar de novo** e Return tenta; no aviso, o foco começa em **Tentar de novo**, Tab vai ao **Entendi** e Return fecha. Esta parte só roda com o Mac 60 s sem tecla nem clique |
| K · desenho | o painel nos quatro estados novos, em PNG |
| I · logs | só a categoria de cada desfecho e cada nova tentativa pedida ([`log-organizacao.txt`](fluxo-com-falsos/log-organizacao.txt)); nenhuma fala, nome, resumo ou título |

## O botão Tentar de novo

- **Arquivo salvo:** quando a organização falha, **Tentar de novo** fica junto do motivo, como um link, e o botão principal continua sendo **Revisar falantes** ou **Ver destino**. Ao tentar, o link some e o painel mostra **Organizando com o Claude…**.
- **Painel pronto**, com a sessão já fechada: **Reunião não organizada**, com **Tentar de novo** e **Entendi**. Tentar fecha o painel; se falhar de novo, o aviso volta sozinho.
- Os dois chamam `Session.retryOrganization()`. Um painel que abre sozinho continua sem tomar o teclado.
- A nota do arquivo salvo agora mostra todas as linhas (antes cortava na segunda): o motivo da falha e o aviso das vozes juntos dão quatro.

Desenhado pelo próprio app (`--render-states`), em [`fluxo-com-falsos/painel/`](fluxo-com-falsos/painel/):

| Captura | Tela |
|---|---|
| `23-salvo-organizando` | arquivo salvo, o Claude trabalhando |
| `23b-salvo-organizacao-falhou` | arquivo salvo com a falha e **Tentar de novo** |
| `23c-salvo-falha-revisao-e-vozes` | o caso mais alto: falha, revisão e vozes não separadas |
| `24-aviso-organizacao` | o aviso do painel pronto, com um título comprido |
| `foco-no-tentar-de-novo` | a janela de verdade, com o anel de foco do teclado em **Tentar de novo** (parte J) |

## Antes e depois, com o Claude de verdade

Reunião inventada de 1 min 40 s, com os defeitos de uma transcrição automática (sem pontuação, muletas, “desembro”, “testos”), uma fala inaudível, uma lacuna e uma pessoa sem nome: [`real/antes.md`](real/antes.md) e [`real/depois.md`](real/depois.md). Pelo mesmo exportador do app.

```markdown
## Tarefas

- [ ] **Rafael**: terminar o formulário de contato da página nova (prazo: sexta)
- [ ] **Participante 2**: enviar a planilha atualizada (prazo: amanhã de manhã)
- [ ] **Marina**: revisar os textos do formulário antes de publicar (prazo: quinta)

## Transcrição

### Data do lançamento

**00:00:50 · Marina** E a data do lançamento fica 15 de dezembro, certo?
```

As três tarefas saíram com a pessoa e o prazo certos, “desembro” virou dezembro, a lacuna e o `[inaudível]` ficaram, e nenhum horário nem nome mudou.

A segunda rodada foi pelo próprio app, aberto pelo LaunchServices, com a reunião inventada do modo falso e uma queda do microfone: [`real-no-app/antes.md`](real-no-app/antes.md), [`depois.md`](real-no-app/depois.md), [`resultado.txt`](real-no-app/resultado.txt) e [`log.txt`](real-no-app/log.txt) (só números e a categoria).

## Chamadas reais e consumo

Duas das três permitidas, ambas com `claude-opus-5-5`, numa chamada só cada. A terceira não foi usada.

| # | De onde | Entrada | Escrita no cache | Lida do cache | Saída | Tempo |
|---|---|---|---|---|---|---|
| 1 | `RealClaudeTests` (TimbroKit) | 2 | 1 844 | 0 | 723 | 6 s |
| 2 | o app, `verificar-real.sh --gastar-o-plano` | 2 | 1 914 | 0 | 789 | 7 s |

Cerca de 2,6 mil tokens por reunião curta, contando as instruções. **Estimativa, não medida:** uma reunião de uma hora, com umas 9 mil palavras, fica entre 40 e 60 mil tokens somando entrada e saída; uma de três horas, em várias chamadas, passa de 100 mil.

Entre a 1 e a 2 as instruções ganharam uma frase (não repetir no resumo as lacunas, que o arquivo já anota), conferida na 2.

Para repetir (**gasta o plano**):

```bash
TIMBRO_REAL_CLAUDE="$PWD/docs/evidencias/24/real" DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --package-path Packages/TimbroKit --filter RealClaudeTests
```

```bash
docs/evidencias/24/verificar-real.sh --gastar-o-plano
```

### O que se conferiu sem gastar

- `docs/evidencias/24/verificar-real.sh --so-conferir`: o app aberto pelo LaunchServices com `PATH=/usr/bin:/bin:/usr/sbin:/sbin`, como pelo Finder, mostra **Claude Code encontrado e com login** ([`real-no-app/so-conferir.txt`](real-no-app/so-conferir.txt)).
- O caminho reserva: nesta máquina, `zsh -lc` não acha o `claude` e `zsh -ilc` acha.
- Sem login (com um `CLAUDE_CONFIG_DIR` vazio), o Claude Code 2.1.334 responde `is_error: true`, `api_error: "no_credential"` e custo zero. É o envelope que o `claude` falso dos testes imita.

## Configurações › Arquivos

Capturas do próprio app (`Timbro --fake-session --render-settings`), com a janela fora da tela, onde o interruptor ligado aparece cinza. Em [`telas/claro/`](telas/claro/) e [`telas/escuro/`](telas/escuro/):

| Captura | Estado |
|---|---|
| `02-arquivos` | ligado, Claude Code achado e com login |
| `02c-arquivos-claude-sem-login` | sem login: diz o comando |
| `02d-arquivos-sem-claude-desligado` | interruptor desligado, sem Claude Code |
| `02e-arquivos-inteira` | a aba inteira |

**Manter áudio** passou para antes da prévia do Markdown, para os controles caberem na janela sem rolar.

## O que não foi verificado

- **Tentar de novo** com o clique do mouse: o roteiro aciona o botão como o VoiceOver e pelo teclado.
- O Timbro instalado em `/Applications` e aberto pelo Finder (o `make install` é do Kauan).
- Uma reunião longa com o Claude de verdade: a divisão em partes foi provada só com o Claude falso.
- Limite do plano e tempo esgotado de verdade: a classificação vem dos envelopes imitados. Se o texto de limite do Claude Code for outro, a falha aparece como “o Claude Code não concluiu”, e nada se perde.
- O aviso falado pelo VoiceOver.

## O que falta

O Kauan aprovar o formato do `.md` organizado (item 15 da seção 2 do [roteiro](../../ROTEIRO-DA-MANHA.md)).
