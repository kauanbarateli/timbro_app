# Regras para agentes no Timbro

App pessoal para macOS com extensão de navegador. Antes de qualquer ticket, leia o [README](README.md), o [glossário](CONTEXT.md), o [backlog](docs/BACKLOG.md) e o arquivo do seu ticket em [docs/tickets](docs/tickets/). A [especificação](docs/ESPECIFICACAO.md) é a fonte das interfaces, dos estados e dos contratos.

## Layout do repositório

```text
App/                 Alvo macOS (SwiftUI + AppKit): project.yml do XcodeGen, Signing.xcconfig, Sources/Timbro
Packages/TimbroKit/  Núcleo testável: Interface, Session, Capture (microfone), Timeline, Document, Processing (Transcriber), Export (Markdown); depois Attribution, Review, Bridge
Extension/           WebExtension em TypeScript (Firefox primeiro): manifests/, src/, test/, scripts/build.mjs
Protocol/            Contrato da ponte: esquema JSON v1 e fixtures compartilhadas (nasce no ticket 03)
spikes/              Provas descartáveis: capture, engines, meet-signals (nascem nos tickets 02, 03 e 04)
docs/                Especificação, provas, backlog, resultados, tickets e evidências (docs/evidencias/NN)
```

## Comandos

Tudo roda pela raiz com `make`. O `xcode-select` desta máquina aponta para as Command Line Tools, então o Makefile exporta `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` sozinho (para outro Xcode: `make run DEVELOPER_DIR=...`). Nunca rode `sudo`. Precisa de XcodeGen (`brew install xcodegen`), Node e pnpm.

| Comando | O que faz |
|---|---|
| `make test` | `swift test` do `TimbroKit` e `vitest` da extensão. Rode inteiro antes de integrar. |
| `make lint` | `swift format lint --strict`, `tsc --noEmit` e `web-ext lint`. Para formatar: `swift format format --in-place --recursive Packages App/Sources`. |
| `make run` | Gera o projeto, compila e abre o Timbro, reiniciando se já estiver aberto. A saída do `xcodebuild` vai para `build/xcodebuild.log`. |
| `make ext-run` | `web-ext run` no `/Applications/Firefox.app`, com a extensão como complemento temporário e perfil novo a cada vez. |
| `make ext-package` | `web-ext build`: gera `build/extension/timbro-<versão>-sem-assinatura.xpi`. Não precisa de chave. |
| `make ext-sign` | `web-ext sign --channel=unlisted`: gera `build/extension/timbro-<versão>-assinada.xpi`. Lê as chaves só de `AMO_JWT_ISSUER` e `AMO_JWT_SECRET` do ambiente; sem elas, para com a mensagem. **É do Kauan:** agentes não assinam nem criam chave. |
| `make signing` | Gera `App/Signing.local.xcconfig` a partir do Personal Team do Xcode. |
| `make install-host` / `make uninstall-host` | Copia o `timbro-bridge` para `~/Library/Application Support/Timbro/bin/` e registra (ou remove) o manifesto `com.kauanbarateli.timbro` do Firefox. Recusa sobrescrever um manifesto desconhecido. |
| `make install` / `make uninstall` | `install`: compila em Release, copia o `Timbro.app` para `/Applications` e registra a ponte apontando para o executável de dentro do app (troca o manifesto de desenvolvimento e apaga a cópia em `bin`); `uninstall` desfaz, sem tocar em sessões. **É do Kauan:** agentes não rodam isto de verdade, só nos testes. |
| `make test-host` | Testa `install-host`/`uninstall-host` e `install-app`/`uninstall-app` num `HOME` descartável (`TIMBRO_APPLICATIONS_DIR` troca `/Applications`). Já faz parte do `make test`. |
| `make project` / `make build` / `make clean` | Só gerar o `.xcodeproj`, só compilar (`CONFIG=Release` para o build de instalação), ou apagar o gerado. |

`make install` e `make install-host` não convivem: os dois gravam o manifesto `com.kauanbarateli.timbro`. O `install` troca o do `install-host` e apaga a cópia em `bin`; o `install-host` recusa o do `install` (aponta para `/Applications`), então rode `make uninstall` antes de voltar à ponte de desenvolvimento. As chaves da AMO nunca entram em arquivo: ficam em variáveis de ambiente locais ou no Keychain, e os scripts filtram a saída do `web-ext`. Atualize esta seção quando os comandos mudarem.

### Assinatura

O macOS associa as permissões de microfone e de áudio à assinatura do app. `App/Signing.xcconfig` (versionado) assina ad-hoc e inclui `App/Signing.local.xcconfig` quando ele existe. Esse arquivo fica fora do git e guarda o team da sua conta. Num worktree novo ele não existe: rode `make signing` uma vez, ou o `make build` avisa que está assinando ad-hoc e que as permissões serão pedidas a cada build. Confira com `codesign -dvv build/DerivedData/Build/Products/Debug/Timbro.app`. Não cole o team ID nem o e-mail do certificado em arquivos versionados, commits ou relatórios.

### Verificar a interface sem permissões do macOS

Agentes não têm gravação de tela nem acessibilidade, e não aceitam diálogos de permissão pelo Kauan. No build Debug o Timbro oferece ganchos para verificar sem elas (veja `docs/evidencias/01/`):

- `Timbro --render-controls arquivo.png [escala]` desenha o painel fora da tela e encerra. Serve para comparar com a prancha medindo pixels.
- `docs/evidencias/01/timbro-debug.swift click-icon | drag-icon dx dy | dump-state arquivo.json | session start|stop|retry|dismiss|pause|resume` simula clique e arraste no ícone pelo mesmo caminho do mouse, age como os botões do painel e despeja o estado das janelas.
- `Timbro --render-states pasta [escala]` desenha cada tela do painel (controles com e sem origem, gravando só com o microfone, com as duas fontes e com a reunião muda, preparando, salvo, as quatro permissões, falha) e o ícone em gravação.
- `Timbro --fake-session` troca microfone, áudio da reunião (Firefox escolhido), permissões, transcrição e pastas por falsos (`DebugFakes.swift`), para percorrer o fluxo inteiro sem o macOS pedir nada. `docs/evidencias/05/verificar-fluxo.sh` faz isso para o microfone, e `docs/evidencias/06/verificar-fluxo.sh` para as duas fontes. Antes, feche qualquer Timbro aberto: as notificações de depuração chegam a todos.
- Cenário do modo falso, em tempo real, por `timbro-debug.swift session <ação>`: `deny-system-audio` e `grant-system-audio` (permissão do áudio do sistema), `remote-silent`, `remote-drop` e `remote-sound` (a fonte da reunião muda, caída ou falando), `start-mic-only` (sem origem) e `choose-firefox`. Do ticket 07: `mic-drop` e `mic-sound` (o microfone cai ou volta), `sleep` (o Mac vai dormir e a sessão pausa) e `disk-full` e `disk-ok` (o disco cai abaixo de 200 MB ou volta). `docs/evidencias/07/verificar-fluxo.sh` percorre pausas, quedas, repouso e disco.
- `session pause` e `session resume` pausam e retomam a `Session` de verdade, que avisa o vínculo (o `collect` da ponte sai por aí). O campo `bridge` do `dump-state` (presença do vínculo, sinais recebidos) e o `session` (motivo da pausa, níveis) exercitam a ponte sem a extensão real. `TIMBRO_BRIDGE_SOCKET=/caminho.sock` troca o socket do app e da ponte, para um teste não pisar no socket de verdade (`docs/evidencias/11/`).
- Do ticket 08: `recover` e `discard` agem como os botões do painel **Gravação interrompida**, `export-to:<pasta>` como **Escolher outro local**, `acknowledge-notice` como **Entendi**, e `destination-gone` e `destination-back` tiram e devolvem a pasta de destino (o painel **Pasta indisponível**). `TIMBRO_FAKE_FOLDER=/pasta` fixa a pasta de trabalho do modo falso entre execuções: é o que deixa um `kill -9` ser verificado, bastando reabrir com a mesma variável. `TIMBRO_FAKE_KEEP_AUDIO=1` liga **Manter áudio**; no app de verdade ele vem de **Manter áudio** em Configurações › Arquivos (chave `files.keepAudio`). O `dump-state` ganha `recovery`, `exportPending`, `retentionNotice` e `sessionFolders`. `docs/evidencias/08/verificar-fluxo.sh` percorre seis cenários (kill -9 e recuperação, Descartar, pasta indisponível, exportação ao reabrir, retenção de 7 dias com o relógio do manifesto atrasado, Manter áudio).
- Do ticket 10: `Timbro --render-review pasta` desenha a janela **Revisar falantes**, com uma reunião inventada (`ReviewFixture.swift`), em PNGs sRGB. `timbro-debug.swift session review | review-next | review-previous | review-confirm | review-name:<nome> | review-move-first:<id> | review-play | review-save | review-leave` percorrem a revisão chamando os mesmos métodos que as teclas chamam em `ReviewModel`, e o campo `review` do `dump-state` mostra a janela. `docs/evidencias/10/verificar-fluxo.sh` percorre salvar, mover, sair e o caso sem nada a revisar.
- Do ticket 18 (Configurações): `Timbro --render-settings pasta [escala]` desenha as abas da janela (com a janela de verdade, controles incluídos, e uma pasta pessoal descartável para a ponte) e encerra. `--preferences-suite <nome>` guarda as preferências num `UserDefaults(suiteName:)`, para não tocar nas do Kauan e para reabrir o app encontrando o que ficou; o `--fake-session` sozinho usa um conjunto próprio, apagado a cada abertura. `timbro-debug.swift settings open [aba]|close|set-destination <pasta>|reset-destination|keep-audio on|off|language|own-name|terms|timestamps|bridge-install|bridge-test|bridge-remove|snapshot <png>` age na janela sem NSOpenPanel, e o `dump-state` ganha o campo `settings` (o modelo, o que o `UserDefaults` guardou e o bloco da ponte). `docs/evidencias/18/verificar-fluxo.sh` percorre persistência, instruções congeladas e as duas pastas; `verificar-ponte.sh` exercita Instalar ponte, Testar e Remover **no host instalado desta máquina** (deixa-o instalado).
- Do ticket 17 (Ícones e Aparência): `Timbro --render-icons pasta [escala]` desenha os cinco formatos (Redondo, Pílula, Quadrado, Orbe, Timbro) em cada pose, com e sem Reduzir Movimento, e uma folha de contato da amplitude simulada por formato. `timbro-debug.swift settings preview-style round|pill|square|orb|timbro | apply-style | simulate on|off | freeze-preview <nível> | miniaturize | deminiaturize` marca o cartão, age como **Usar este formato** e **Simular gravação**, fixa um quadro da prévia e tira a janela de vista, e `session icon-snapshot:<png>` salva o ícone flutuante como está. O `dump-state` ganha o campo `icon` (formato, pose, janela, quadros desenhados, `clockRate`, nível da amplitude, onde o mouse responde) e `settings.appearance` (formato em uso, marcado, simulando, prévia à vista, quadros da prévia). `TIMBRO_REDUCE_MOTION=1` (variável de ambiente) simula **Reduzir Movimento**, que um agente não liga sem a acessibilidade. `docs/evidencias/17/verificar-fluxo.sh` percorre formatos, poses ao vivo, a prévia fora de vista e Reduzir Movimento, e `medir-cpu.sh` mede a CPU com o `top` (o Instruments fica no roteiro).
- Do ticket 19 (Acessibilidade e acabamento): `timbro-debug.swift dump-accessibility <arquivo.json>` despeja, de dentro do processo e sem a permissão de acessibilidade do macOS, a mesma árvore que o VoiceOver percorre em cada janela (ícone, controles, revisão, Configurações): papel, rótulo, título, valor, dica, foco, seleção e filhos. `a11y key tab|backtab|return|space|escape|up|down|left|right|type:<texto>` entrega a tecla à janela que tem o teclado pelo mesmo caminho de uma tecla de verdade (`NSWindow.sendEvent`); sem janela-chave, vai à janela comum visível (revisão ou Configurações). `a11y snapshot icon|controls|review|settings:<arquivo.png>` salva a janela como está, com o anel de foco (o `--render-states` não mostra foco). `screens real|single|two-right|two-left|small|x,y,w,h;x,y,w,h` troca as áreas visíveis dos monitores por uma geometria inventada e manda o aviso que o macOS manda ao ligar ou desligar um monitor. O `dump-state` ganha `frontmostApp` (o app da frente: não pode mudar quando o painel abre), `announcements` (o que o VoiceOver teria ouvido, com a prioridade) e `screens`. `docs/evidencias/19/verificar-fluxo.sh` percorre teclado, árvore, anúncios, monitores e Spaces; `arvore.py` lê os despejos. A posição do ícone agora vai para as mesmas preferências do resto (`Preferences.placementStore`): com `--preferences-suite` ou `--fake-session`, arrastar o ícone num teste não mexe na posição que o Kauan deixou no app de verdade.
- Regras do teclado no painel (ticket 19): aberto pela pessoa (clique no ícone, menu), o painel vira a janela-chave **sem ativar o app** e o botão principal da tela recebe o foco; aberto sozinho (arquivo salvo, falha, permissão, gravação interrompida) não toma o teclado, porque uma tecla digitada em outro app não pode apertar um botão. Todo botão do painel passa por `.panelKeys` (Tab, Espaço, Return e o anel de foco), e o botão principal por `.panelPrimaryFocus`. O anel vem de um `FocusState` próprio: `isFocused` do SwiftUI não chega ao estilo do botão. Uma janela comum (revisão, Configurações) só vira a janela-chave com o app ativo, e um agente não ativa o Timbro quando outro app segura o primeiro plano: nessas janelas o Tab entre controles só se vê num Mac de verdade (README do ticket 19).
- `docs/evidencias/01/verificar-foco.sh` confirma o ícone sobre apps em tela cheia e o foco do app da frente.
- Ao encerrar processos de teste, mate só os que você iniciou (pelo PID ou pelo perfil temporário). Outras sessões podem ter um Firefox aberto.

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
