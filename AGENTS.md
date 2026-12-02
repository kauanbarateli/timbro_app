# Regras para agentes no Timbro

App pessoal para macOS com extensão de navegador. Antes de qualquer ticket, leia o [README](README.md), o [glossário](CONTEXT.md), o [backlog](docs/BACKLOG.md) e o arquivo do seu ticket em [docs/tickets](docs/tickets/). A [especificação](docs/ESPECIFICACAO.md) é a fonte das interfaces, dos estados e dos contratos.

## Layout do repositório

O ticket 01 cria esta estrutura. Até lá, só existem os documentos.

```text
App/                 Alvo macOS (SwiftUI + AppKit) e project.yml do XcodeGen
Packages/TimbroKit/  Núcleo testável: Session, Capture, Timeline, Processing, Attribution, Review, Export, Bridge
Extension/           WebExtension em TypeScript, Firefox primeiro
Protocol/            Contrato da ponte: esquema JSON v1 e fixtures compartilhadas
spikes/              Provas descartáveis (capture, engines, meet-signals)
docs/                Especificação, provas, backlog, resultados e tickets
```

## Comandos

O `xcode-select` desta máquina aponta para as Command Line Tools. Exporte antes de compilar:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
```

Não rode `sudo`. Os alvos do Makefile (`make test`, `make run`, `make ext-run`, `make install-host`, `make install`) nascem no ticket 01. Atualize esta seção quando eles mudarem.

## Como trabalhar

- Um ticket por agente. Respeite a coluna **Toca** do backlog: não edite áreas de outro ticket em andamento.
- TDD nas costuras da especificação, seção 15: Sessão → Markdown, contrato da ponte, adaptador do Meet e replay da atribuição. Teste comportamento externo, não detalhes internos.
- Identificadores no código em inglês, conforme a coluna **No código** do glossário. Textos da interface em português do Brasil, iguais aos quadros.
- Swift 6 com concorrência estrita. Para Swift, siga `mobile/write-swift/SKILL.md` da biblioteca de skills. Para TDD, a skill `tdd`. Para interfaces de módulo, `codebase-design`.
- Tickets de interface: `impeccable`, `emil-design-eng`, `animate` e `animation-performance`, adaptados aos componentes nativos. Para implementar um quadro do Figma, carregue `figma:figma-design-to-code` antes de qualquer `get_design_context` e consulte `figma:figma-swiftui`.
- Biblioteca de skills: `/Users/kauanbarateli/Documents/Projeto | Cérebro/Skills/`.
- Ao pegar um ticket, confira se os bloqueios estão **feitos** e mude o status para **em andamento**. Ao concluir, rode a suíte completa, marque os critérios, registre a evidência pedida e mude o status para **feito**.

## Privacidade

- Nunca coloque no git áudio, transcrição ou sinais de reuniões reais. Fixtures são sintéticas ou anonimizadas. Gravações de prova ficam em `~/TimbroProvas/`.
- Nomes, textos de legenda, transcrições e caminhos vão para o log apenas como dados privados do `os.Logger`.
- Chaves (AMO, API) só em variáveis de ambiente locais ou no Keychain, nunca em arquivos versionados.

## Git

- Remote: `git@github-pessoal:kauanbarateli/timbro_app.git`. Use sempre o host SSH `github-pessoal`.
- Não use o `gh` CLI neste projeto (está autenticado em outra conta). Não rode `gh auth login` nem `gh auth logout`.
- Não altere `~/.ssh/config` nem as chaves SSH.
- A identidade dos commits já está no `~/.gitconfig` global. Não a sobrescreva.
- Uma branch por ticket, `tNN-slug`, de preferência num worktree próprio. Integre na `main` apenas com a suíte verde.
- Mensagens de commit em português, com verbo no presente da terceira pessoa, como "Grava o microfone e salva o primeiro Markdown".
