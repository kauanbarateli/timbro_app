# Timbro · Estado do projeto em 03/12/2026

Este documento junta num lugar só o que foi construído, como as peças se encaixam, o que cada ticket entregou, o que ainda falta, o que ninguém conseguiu verificar e as melhorias já mapeadas. Ele resume e aponta para os documentos de origem: a [especificação](ESPECIFICACAO.md) continua sendo a fonte dos contratos, o [backlog](BACKLOG.md) a dos tickets, o [roteiro da manhã](ROTEIRO-DA-MANHA.md) a das checagens no Mac e cada `docs/evidencias/NN/README.md` a das provas de cada ticket.

**Base:** `main` em `7720ca3`, de 02/12/2026 às 23h57.

## Sumário

1. [Resumo](#1-resumo)
2. [O que o Timbro faz hoje](#2-o-que-o-timbro-faz-hoje)
3. [Arquitetura](#3-arquitetura)
4. [Uma reunião, do clique ao arquivo](#4-uma-reunião-do-clique-ao-arquivo)
5. [Tickets, um por um](#5-tickets-um-por-um)
6. [Decisões](#6-decisões)
7. [Provas e números medidos](#7-provas-e-números-medidos)
8. [Distribuição e página de download](#8-distribuição-e-página-de-download)
9. [Como trabalhar no repositório](#9-como-trabalhar-no-repositório)
10. [O que é do Kauan](#10-o-que-é-do-kauan)
11. [O que não foi verificado](#11-o-que-não-foi-verificado)
12. [Melhorias mapeadas](#12-melhorias-mapeadas)
13. [Fora do escopo](#13-fora-do-escopo)
14. [Histórico](#14-histórico)
15. [Mapa dos documentos](#15-mapa-dos-documentos)

## 1. Resumo

O Timbro é um app pessoal para macOS que grava reuniões a partir de um ícone flutuante. Ele grava a sua voz e o áudio da chamada em faixas separadas e transcreve tudo no próprio Mac. Depois separa as vozes remotas, sugere os nomes de quem falou a partir do Google Meet e salva um Markdown na pasta escolhida. Opcionalmente, o Claude reorganiza a reunião salva em resumo, decisões e tarefas. Um conector MCP só de leitura deixa o Claude Desktop e o Claude Code consultarem as reuniões.

**Onde está:**

- Dos 25 tickets, 24 estão integrados na `main`. Falta só o **16 · Piloto real**, que depende de uma call de verdade.
- O código foi verificado com testes automáticos, com o modo falso (`--fake-session`) e com gravações reais curtas.
- O que falta é quase todo do Kauan:
  - uma call de 3 pessoas com fones;
  - as checagens de tela, teclado e VoiceOver no Mac;
  - a instalação de vez;
  - a publicação da página.

**Em números (02/12/2026):**

| Item | Quantidade |
|---|---:|
| Commits na `main` | 142, dos quais 38 são integrações de branch |
| Período | 01/12 às 22h34 até 02/12 às 23h57 |
| Swift do app e dos auxiliares (`App/`) | cerca de 10,9 mil linhas |
| Swift do núcleo (`Packages/TimbroKit/Sources`) | cerca de 14,6 mil linhas |
| Swift dos testes do núcleo | cerca de 18,2 mil linhas, cerca de 915 testes |
| TypeScript da extensão (`Extension/src`) | cerca de 2,0 mil linhas |
| TypeScript dos testes da extensão e do contrato | cerca de 3,3 mil linhas, cerca de 216 testes |
| Pastas de evidência | 21 (`docs/evidencias/01` a `25`, sem 02, 03, 04 e 16) |

As contagens de linhas e de testes são aproximadas: saem de `wc -l` e de uma busca por `@Test`, `func test`, `it(` e `test(`.

**O que segura o piloto:**

1. **A call de 3 pessoas.** Ela fecha as provas A, A2 e B (tickets 02, 03 e 04), calibra os seletores do Meet e os limiares dos nomes (13 e 14), confere a separação de vozes (09) e escolhe o motor padrão (23).
2. **As checagens de tela, teclado e VoiceOver no Mac.** Agentes não têm gravação de tela nem acessibilidade.
3. **A instalação de vez** (15): chaves da AMO, `make install` e reiniciar o Mac.

## 2. O que o Timbro faz hoje

**Gravar**

- Um ícone flutuante fica sobre qualquer app, inclusive em tela cheia. O clique abre o painel sem tirar o foco do app da frente.
- O painel escolhe o **Microfone** e o **Áudio da reunião**, a origem: Firefox, WhatsApp, qualquer app aberto, ou nenhum.
- A gravação sai em duas faixas, `microfone.caf` e `remota.caf`, em CAF 16 kHz mono, numa linha do tempo comum.
- O áudio da reunião vem do tap de processo do Core Audio (padrão) ou do ScreenCaptureKit (`defaults write com.kauanbarateli.timbro capture.method screenCaptureKit`).
- Pausar e retomar descontam a pausa do tempo do arquivo.
- Quedas viram **lacunas** anotadas no Markdown: microfone desconectado, origem fechada ou muda.
- A sessão pausa sozinha quando o Mac dorme e quando o disco fica abaixo de 200 MB.
- A troca de microfone no meio da gravação mostra o aviso **Microfone trocado**.
- Cada permissão tem a sua tela: microfone, gravação de tela e áudio do sistema. A do áudio do sistema é consultada pelo framework privado TCC (D17).

**Processar no Mac**

- **Transcrição:**
  - **Apple**, o `SpeechTranscriber`, é o padrão.
  - O **Parakeet v3**, pelo FluidAudio, é escolhido em Configurações › Instruções.
  - O motor fica congelado durante a gravação. Sem o modelo do Parakeet, a sessão sai pela Apple com um aviso.
- **Separação de vozes** da faixa remota pelo FluidAudio 0.18.5, offline. Cada voz vira um grupo **Participante N**, numerado pela ordem da primeira fala.
- **Nomes:**
  - Com a extensão vinculada, os sinais do Meet votam no nome de cada grupo: orador em destaque, legenda com nome e lista de participantes.
  - Nomes acima do limiar entram direto no primeiro `.md` (D14).
  - Um homônimo vira **Alternativa** na revisão.
- Numa chamada individual, o campo **Nome da outra pessoa** nomeia a chamada inteira (WhatsApp).

**Revisar e salvar**

- O Markdown tem front matter YAML (D11), as falas em ordem com horário e as lacunas. A pasta padrão é `Documentos/Reuniões`.
- Cada salvamento é uma **versão** nova do mesmo arquivo. Um arquivo editado por fora não é sobrescrito.
- A janela **Revisar falantes** confirma e renomeia grupos e move falas isoladas entre grupos. Ela toca o trecho de áudio (Espaço) e grava uma nova versão (⌘S). Funciona pelas setas, Return e Esc.
- **Gravação interrompida**: depois de um `kill -9` ou de uma queda, o app oferece **Processar o que foi gravado** ou **Descartar** ao reabrir.
- **Pasta indisponível**: se a pasta de destino some, **Escolher outro local** salva sem reprocessar. A exportação pendente sai ao reabrir.
- **Áudio:** é apagado ao salvar ou dispensar. Sessões pendentes ficam 7 dias. **Manter áudio** guarda as faixas (D16).

**Organizar com o Claude** (desligado por padrão desde o ticket 25)

- Logo depois de salvar, a reunião é reescrita em resumo, decisões, tarefas, assuntos e falas limpas. A versão organizada substitui a da transcrição no mesmo arquivo.
- Dois caminhos, escolhidos em Configurações › Arquivos:
  - **Claude Code do Mac** (`claude -p`, modelo `opus`), logado no plano;
  - **Chave da API da Anthropic** (Messages API, `claude-opus-5-5`), com a chave no Keychain.
- Nos dois sai só o texto. O áudio nunca sai do Mac.
- Em caso de falha, o painel diz o motivo e oferece **Tentar de novo**.

**Conector do Claude** (Harness)

- O `timbro-mcp` é um servidor MCP local, só de leitura, que lista, lê e busca as reuniões salvas.
- Configurações › Integrações instala e remove o conector no Claude Desktop (pacote `.mcpb`) e no Claude Code.

**Extensão** (Firefox, Chrome e Chromium)

- O popup mostra os estados do vínculo.
- Iniciar a gravação com o navegador como origem vincula a aba do Meet sozinho (D8, revista em 02/12). **Vincular automaticamente** se desliga no popup.
- O vínculo sobrevive à recarga da aba. Sinais em pausa, de outra aba ou de vínculo encerrado não entram.
- A ponte nativa `timbro-bridge` liga o navegador ao app por Native Messaging e por um socket Unix restrito ao usuário (D7).

**Configurações** (seguem o tema claro ou escuro do macOS)

- **Geral:** tema e **Abrir ao iniciar sessão**. O Timbro de `/Applications` se registra na primeira abertura. Fora de Aplicativos, a aba pede para mover o app.
- **Aparência:** os cinco formatos do ícone (Redondo, Pílula, Quadrado, Orbe, Timbro), com prévia e **Simular gravação**.
- **Arquivos:** pasta de destino, prévia do arquivo, **Manter áudio**, **Organizar com o Claude** e quem organiza (chave, modelo, endereço e **Testar**).
- **Instruções:** seu nome, idioma, vocabulário, horário em cada fala, motor de transcrição e **Licenças**.
- **Integrações:**
  - **Instalar ponte**, **Testar** e **Remover**, por navegador instalado;
  - o modo de processamento;
  - o conector do Claude.

**Ícone e acessibilidade**

- **Ícone:** cinco formatos com a amplitude real do áudio e uma pose por estado (repouso, gravando, pausado, processando, escrevendo, salvo, falha). Com **Reduzir Movimento**, cada pose é uma imagem fixa.
- **Teclado:**
  - Tab, Espaço e Return em todo botão do painel, com anel de foco.
  - Aberto pela pessoa, o painel recebe o teclado sem ativar o app.
  - Aberto sozinho, por um aviso, ele não toma o teclado.
- **VoiceOver:** árvore de acessibilidade completa e anúncios dos estados.
- **Monitores:** o ícone volta ao monitor religado.
- **Contraste:** a opção **Aumentar Contraste** é respeitada.

## 3. Arquitetura

### Repositório

| Pasta | O que tem |
|---|---|
| `App/` | Alvo macOS (SwiftUI e AppKit), `project.yml` do XcodeGen, `Signing.xcconfig`, scripts e os auxiliares em `Helpers/` |
| `App/Sources/Timbro/` | `FloatingIcon`, `Controls` (o painel), `Recording`, `Review`, `Settings`, `Bridge`, `MenuBar`, `Accessibility` e os ganchos de depuração (`Debug*.swift`) |
| `App/Helpers/` | `timbro-bridge` (ponte do navegador) e `timbro-mcp` (conector do Claude), que vão em `Contents/Helpers` |
| `Packages/TimbroKit/` | O núcleo testável com `swift test`, sem interface |
| `Extension/` | WebExtension em TypeScript: `src/` (background, script de conteúdo com o adaptador do Meet, vínculo, popup, protocolo), `manifests/firefox.json` e `manifests/chrome.json` (os dois Manifest V3), `test/` e `scripts/build.mjs` |
| `Protocol/` | Contrato da ponte: `timbro-bridge.v1.schema.json` e fixtures válidas e inválidas, lidas pelos testes Swift e TypeScript |
| `spikes/` | Provas descartáveis: `capture` (Prova A), `engines` (Prova A2) e `meet-signals` (Prova B) |
| `site/` | Página de download para a Vercel, com `downloads/` escrito só pelo `make release` |
| `docs/` | Especificação, provas, backlog, cronograma, roteiro, tickets e evidências |

### Como as peças conversam

```text
Navegador (Firefox, Chrome ou Chromium)
  aba do Meet ─ script de conteúdo (adaptador do Meet: todos os seletores ficam aqui)
        │ mensagens da extensão
  background (vínculo da extensão) ─ Native Messaging (stdio) ─ timbro-bridge ─ socket Unix ─┐
                                                                                            │
Timbro.app ─ Interface ⇄ Sessão ⇄ Captura · Vínculo · Processamento · Exportação · Organização
                                                                    │
Claude Desktop / Claude Code ─ stdio (MCP) ─ timbro-mcp ─ lê os .md da pasta de destino
```

### Módulos do TimbroKit

| Módulo | Papel |
|---|---|
| `Session` | Único dono do estado. Garante uma sessão por vez, liga captura, vínculo, processamento e exportação e grava o `manifesto.json` a cada transição. Cuida também da recuperação, da retenção e da pausa. |
| `Capture` | Protocolo `AudioSource` e as fontes: microfone, tap de processo, ScreenCaptureKit e falsas. `TrackPlacer` alinha as faixas pelo horário de host. |
| `Timeline` | Converte horário de host em tempo de gravação, descontando pausas. |
| `Processing` | `Transcriber` (Apple, Parakeet), `Diarizer` (FluidAudio) e a montagem das falas (`VoiceAssembly`). |
| `Attribution` | Junta trechos, turnos de voz e sinais e produz o documento com rótulos e sugestões (`NameEvidence`, `TextSimilarity`, `AttributionRules`). |
| `Document` | `SessionDocument`: falantes, falas, lacunas e versão. O Markdown sai sempre dele. |
| `Review` | Confirmar, renomear e mover fala. Cada operação devolve um documento novo. |
| `Export` | Renderiza o Markdown (função pura) e grava de forma atômica, com versões e `exportacoes.json`. |
| `Bridge` | Servidor do socket, vínculo do app (`Link`), validação do contrato v1 e o instalador dos manifestos de host por navegador. |
| `Organization` | `MeetingOrganizer`: Claude Code (`claude -p`) ou Messages API, com `ClaudeLocator` e o cofre da chave. |
| `MCP` | A lógica do `timbro-mcp`: JSON-RPC por stdio, listar, ler e buscar. |
| `Settings` | `Preferences` (o `UserDefaults`) e o modelo da janela de Configurações. |
| `Interface` | Tipos de apresentação compartilhados com o app. |

### O que fica na pasta de uma sessão

- `manifesto.json`: estado, origem, motor, pausas, lacunas e destino.
- `microfone.caf` e `remota.caf`: as faixas, apagadas ao salvar, salvo com **Manter áudio**.
- `sinais.jsonl`: os sinais aceitos do Meet.
- `transcricao-bruta.json`, `turnos-de-voz.json` e `documento.json`: saídas do processamento e o documento revisável.
- `exportacoes.json`: onde cada versão foi gravada.
- `organizacao.json`: o estado da organização pelo Claude.

### Contrato da ponte

- Versão 1, com mensagens JSON delimitadas por tamanho (Native Messaging).
- **Tipos:** vínculo, sinal (`speaking`, `caption`, `participants`), pausa, retomada, fim e erro (por exemplo, `app_closed`, `frame_too_large`, `bad_frame`).
- Os dois lados testam as mesmas fixtures.
- O socket recusa conexões de outro usuário.
- A extensão só lê a página do Meet com gravação ativa.
- Detalhes na [especificação, seção 8](ESPECIFICACAO.md#8-ponte-e-extensão), e as fixtures em [Protocol/](../Protocol/README.md).

## 4. Uma reunião, do clique ao arquivo

1. **Antes de gravar.** A pessoa clica no ícone, e o painel abre sem roubar o foco. Ela escolhe o microfone e o **Áudio da reunião**. Com o Firefox (ou o Chrome) como origem, o chip avisa que todo o áudio do navegador entra (D13).
2. **Iniciar.**
   - A `Session` pede as permissões que faltam e liga as duas fontes.
   - Ela avisa a extensão pela ponte, e a extensão vincula sozinha a aba do Meet (D8).
   - O painel mostra **Meet vinculado · Firefox**.
3. **Durante.**
   - Os sinais do Meet chegam pelo `Link` e vão para o `sinais.jsonl`, convertidos para a linha do tempo.
   - Pausas descartam sinais.
   - Quedas viram lacunas.
   - O ícone mexe com a amplitude real.
4. **Encerrar.** O painel mostra **Preparando**, e o processamento segue esta ordem:
   1. transcrição das duas faixas pelo motor congelado;
   2. separação de vozes da faixa remota;
   3. atribuição com os sinais;
   4. geração do `documento.json`.
5. **Salvar.**
   - O Markdown é gravado na pasta de destino, já com os nomes que passaram no limiar.
   - O painel mostra **Transcrição salva**, com **Ver destino** e **Revisar falantes** quando há grupos.
6. **Organizar** (se ligado). O painel mostra **Organizando com o Claude…** e depois **Organizada pelo Claude.** O mesmo arquivo vira a versão organizada.
7. **Revisar** (opcional). A revisão grava nova versão do arquivo.
8. **Depois.**
   - O áudio é apagado, salvo com **Manter áudio**. A sessão pendente vence em 7 dias.
   - O conector do Claude passa a listar a reunião.
9. **Se o processo cair.** Ao reabrir, o painel **Gravação interrompida** processa o que foi gravado até a queda.

## 5. Tickets, um por um

Situação real em 03/12/2026, que nem sempre é a linha **Status** do arquivo do ticket (veja [12.6](#126-documentação-e-repositório)).

| # | Ticket | Situação | O que entregou | O que falta |
|---|---|---|---|---|
| [01](tickets/01-esqueleto-do-app-e-do-repositorio.md) | Esqueleto | Feito | `NSPanel` flutuante sobre apps em tela cheia, painel que não rouba o foco, XcodeGen, TimbroKit, extensão, `Makefile` com `test`, `lint` e `run` | Conferir com o mouse e a tela de verdade (roteiro, item 1) |
| [02](tickets/02-prova-a-captura-em-duas-faixas.md) | Prova A · captura | Integrado, parcial | Executável `timbro-spike` (`list`, `record`, `analyze`, `beep`) e medições sem call. Nenhum método isola a aba no Firefox, e o tap por app virou o padrão (D5, D13) | Cenários A1, A2, A5, A7 e A8 na call |
| [03](tickets/03-prova-b-sinais-do-meet-e-contrato-da-ponte.md) | Prova B · Meet e contrato | Integrado, parcial | Contrato v1 (esquema e fixtures), extensão e host da prova, cenário B1 | B2 a B9 na call. Os seletores do Meet ainda são palpites |
| [04](tickets/04-prova-a2-motor-local.md) | Prova A2 · motores | Integrado, parcial | Medição com voz sintética: WhisperKit e Parakeet passam, a diarização acerta 3 vozes, a Apple reprova com 3 vozes | Faixas reais da call e a escolha do motor padrão |
| [05](tickets/05-gravar-o-microfone-e-salvar-um-markdown.md) | Microfone → Markdown | Feito | Estados da sessão, renderizador com arquivos-ouro, gravação atômica, **Transcrição salva** com **Ver destino** | Gravar 1 minuto de fala real e conferir o `.md` |
| [06](tickets/06-audio-da-reuniao-em-faixa-separada.md) | Áudio da reunião | Feito | Faixa remota por tap ou ScreenCaptureKit, permissão do áudio do sistema por TCC, qualquer app como origem. O tap gravou uma reunião real no Meet em 02/12 às 09h10 | Uma chamada real de WhatsApp |
| [07](tickets/07-pausa-quedas-de-fonte-e-troca-de-dispositivo.md) | Pausa e quedas | Feito | Pausa descontada, lacunas, repouso do Mac, disco abaixo de 200 MB, troca de microfone | Desconectar um headset de verdade e aprovar o painel **Pausado** |
| [08](tickets/08-recuperacao-pasta-indisponivel-e-versoes.md) | Recuperação e versões | Feito | **Gravação interrompida**, **Pasta indisponível**, versões, exportação pendente, retenção de 7 dias, **Manter áudio** | O `kill -9` com captura real e aprovar os quatro painéis |
| [09](tickets/09-separar-participantes.md) | Separar participantes | Integrado | FluidAudio offline, grupos **Participante N**, campo **Nome da outra pessoa**, modelo baixado pelo Kauan às 09h10 de 02/12 | Call de 3 pessoas com gabarito. A reunião real de 2 minutos ficou inconclusiva |
| [10](tickets/10-revisao-de-falantes.md) | Revisão de falantes | Integrado | Janela própria: renomear, confirmar, mover fala, ouvir trecho, ⌘S com nova versão, teclas | Teclas e VoiceOver de verdade, ouvir um trecho real, aprovar a janela |
| [11](tickets/11-ponte-nativa-e-vinculo-no-app.md) | Ponte no app | Integrado | `timbro-bridge`, servidor do socket, `Link`, painel **Meet vinculado** | Vincular num Meet de verdade (roteiro, item 10) |
| [12](tickets/12-extensao-firefox-vincular-esta-aba.md) | Extensão Firefox | Integrado | Popup com todos os estados, vínculo que sobrevive à recarga, vínculo automático (D8 revista) | Conferir na barra do Firefox. O XPI assinado é do Kauan |
| [13](tickets/13-sinais-de-nome-na-sessao.md) | Sinais de nome | Integrado | `sinais.jsonl` na sessão, sem sinais de pausa, de outra aba ou de vínculo encerrado. E2E com DOM sintético: 64 de 64 | Seletores reais do Meet, pela Prova B |
| [14](tickets/14-sugestao-de-nomes.md) | Sugestão de nomes | Integrado | Algoritmo da seção 9 da especificação: 52 de 52 sugestões certas em 24 reuniões sintéticas, cobrindo 71% da fala remota. Mostra uma **Alternativa** para homônimos e traz as correções da reunião real de 02/12 | Replay com a gravação real da Prova B e calibração dos atrasos e limiares |
| [15](tickets/15-instalacao-persistente.md) | Instalação persistente | Feito, menos a parte do Kauan | `make install` e `uninstall`, `make ext-package` e `ext-sign`, ponte que reconhece `/Applications`, **Abrir ao iniciar sessão** | Chaves da AMO, assinar, instalar, reiniciar o Firefox e o Mac, captura do `about:addons` |
| [16](tickets/16-piloto-real.md) | Piloto real | A fazer | Nada ainda: depende de uma call | Meet de 3 pessoas e WhatsApp com os critérios da [seção 16](ESPECIFICACAO.md#16-critérios-de-aceite-do-piloto) |
| [17](tickets/17-icones-flutuantes-e-aparencia.md) | Ícones e Aparência | Feito, menos aprovação | Cinco formatos com a amplitude real, poses, **Reduzir Movimento**, aba Aparência. O `top` estimou 4 a 5 pontos de um núcleo | Instruments, gravação de tela, aprovar contra as pranchas 04, 05, 08, 09 e 10 |
| [18](tickets/18-configuracoes-arquivos-instrucoes-e-integracoes.md) | Configurações | Feito, menos aprovação | Cinco abas persistentes, tema do macOS, **Instalar ponte**, **Testar** e **Remover**, aba **Geral** | Aprovar as abas nos dois temas |
| [19](tickets/19-acessibilidade-e-acabamento.md) | Acessibilidade e acabamento | Integrado, parte sem o Kauan | Teclado no painel, anel de foco, anúncios, monitores, `ChipMenu`, **Aumentar Contraste**, acabamento P1 a P9 e as sobras de 02/12 (spinner em Core Animation, seleção do campo de nome, contorno) | VoiceOver de verdade, dois monitores físicos, Navegação por teclado completa, olhar no Mac |
| [20](tickets/20-chrome-e-chromium.md) | Chrome e Chromium | Feito, menos o roteiro real | Manifest V3 com service worker e `key` (ID fixo `iheikmjgdpnljaikoanlfnlngmmhdglk`), manifestos de host só para navegadores instalados, vínculo por navegador, `Timbro-Chrome.zip`, card **Beta** na página | Instalar os dois navegadores e rodar `verificar-navegador.mjs`. O DOM do Meet no Chrome não foi visto |
| [21](tickets/21-modo-api.md) | Modo API | Feito, menos o caso real | Messages API com streaming, `claude-opus-5-5`, chave no Keychain, novas tentativas em 429, 529 e 5xx, redirecionamentos recusados, fallback do servidor só em `api.anthropic.com`, interface em Arquivos | Uma chamada real com a chave (`verificar-real.sh --gastar-a-api`) |
| [22](tickets/22-modo-harness.md) | Modo Harness (conector) | Feito, menos a instalação real | `timbro-mcp` só de leitura, que lista, lê e busca. Instala e remove no Claude Desktop e no Claude Code | Instalar no Claude Desktop e pedir o resumo de uma reunião de teste |
| [23](tickets/23-motor-parakeet.md) | Motor Parakeet | Feito | Escolha entre Apple e Parakeet, motor congelado, volta para a Apple sem o modelo, download com barra. WER igual ao do spike | O botão **Baixar** de verdade e decidir o padrão depois da call |
| [24](tickets/24-organizar-com-o-claude.md) | Organizar com o Claude | Feito, menos aprovação | `claude -p` com o modelo `opus`, versão organizada no mesmo arquivo, **Tentar de novo**, falhas explicadas | O Kauan aprovar o formato do `.md` organizado |
| [25](tickets/25-distribuicao-para-outras-pessoas.md) | Distribuição | Feito | `make release`: Release com assinatura ad hoc, sem símbolos, recusa publicar dados da máquina. Também a página em `site/`, o `versao.json` e a organização desligada por padrão | Publicar na Vercel, o XPI assinado, testar num Mac limpo |

## 6. Decisões

O registro completo, com as alternativas e os motivos, está na [especificação, seção 14](ESPECIFICACAO.md#14-registro-de-decisões). Em uma linha cada:

| # | Decisão |
|---|---|
| D1 | macOS 26 ou mais novo, só Apple Silicon. |
| D2 | Sem sandbox, notarização ou lojas. |
| D3 | Assinatura com a identidade Apple Development estável, para as permissões durarem entre builds. |
| D4 | Projeto gerado pelo XcodeGen e núcleo num pacote Swift. |
| D5 | Tap de processo por app como padrão e ScreenCaptureKit como alternativa. Provisório até a call. |
| D6 | Faixas contínuas em CAF 16 kHz mono na linha do tempo. |
| D7 | Native Messaging e socket Unix restrito ao usuário, sem porta de rede. |
| D8 | Script de conteúdo declarado e inerte até o vínculo. Desde 02/12, iniciar a gravação com o navegador como origem vincula a aba sozinho. |
| D9 | Um novo pedido de vínculo substitui o anterior. |
| D10 | Telas novas feitas em código e aprovadas por captura. |
| D11 | Front matter YAML no Markdown. |
| D12 | Só o modo Local no piloto (superada: API e Harness saíram em 02/12). |
| D13 | Sem isolamento por aba, grava o navegador inteiro com aviso (Q1). |
| D14 | Sugestões acima do limiar entram direto no primeiro `.md` (Q2). |
| D15 | A extensão envia o texto da legenda, ligado por padrão (Q3). |
| D16 | Áudio apagado ao salvar ou dispensar, pendentes por 7 dias, **Manter áudio** desligado (Q4). |
| D17 | Permissão do áudio do sistema pelo TCC privado (`TCCAccessPreflight`, `TCCAccessRequest`). |
| D18 | Parakeet v3 como segundo motor, com a Apple de padrão até as faixas reais. |
| D19 | Organizar cada reunião com o Claude Code logado, logo depois de salvar. |
| D20 | Distribuir por uma página na Vercel, com app ad hoc sem notarização, XPI da AMO sem listagem e zip do Chrome. Organização desligada para quem instala. |

**Decisões do Kauan em 02/12 que não viraram um D:**

- A janela de Configurações segue o tema do macOS.
- **Abrir ao iniciar sessão** vem ligado, com a opção na aba **Geral**.
- O acabamento P1 a P9 do ticket 19 entrou inteiro.

**Perguntas da [seção 18](ESPECIFICACAO.md#18-perguntas-em-aberto), todas decididas:**

- **Q1 a Q4** viraram D13 a D16.
- **Q5** (formato da API) foi resolvida em dois passos:
  - a D19, com a organização pelo Claude Code;
  - o ticket 21, com a Messages API da Anthropic. A estimativa é de cerca de US$ 0,30 por reunião de 3 horas.
- **Q6** (contrato do Harness) virou o conector MCP local e só de leitura do ticket 22.

**Pendentes:**

- O motor padrão, depois da call (tickets 04 e 23).
- **Escopo da captura sempre visível**: a recomendação é manter como está.

## 7. Provas e números medidos

| O quê | Resultado | Onde |
|---|---|---|
| Tap numa reunião real | 1 min 31 s de um Meet no Firefox, com som em quase todas as amostras e `.md` salvo (02/12, 09h10) | [evidências 06](evidencias/06/README.md) |
| ScreenCaptureKit com o app de verdade | Som em 9 de 10 e 9 de 9 amostras, depois de corrigir o filtro que pegava só um processo do Firefox | [evidências 06](evidencias/06/README.md) |
| Motor da Apple | 7% a 10% de WER com 1 voz. Reprova com 3 vozes sintéticas: 17% e 20%, omitindo falas inteiras | [PROVAS.md](PROVAS.md) e [evidências 23](evidencias/23/README.md) |
| Parakeet contra Apple | Gravação real pelo ScreenCaptureKit, com a faixa sintética de 3 vozes: Parakeet 4,7% a 6,5%, Apple 14,8% | [evidências 23](evidencias/23/README.md) |
| WhisperKit | Passa com voz sintética, fica como próximo candidato (`large-v3` turbo, 1,6 GB) | [PROVAS.md](PROVAS.md) |
| Separação de vozes | Pelo tap de verdade: 3 vozes sintéticas em 3 grupos, 91% da fala no grupo certo e nada no errado. Numa reunião real de 2 minutos, um grupo só: inconclusivo | [evidências 09](evidencias/09/README.md) |
| Sugestão de nomes | 52 de 52 em 24 reuniões sintéticas, 71% da fala remota coberta. **Não é a Prova B** | [evidências 14](evidencias/14/README.md) |
| Reunião real com a extensão | 02/12, 10h00, 9 min 40 s, 3 grupos remotos, 319 sinais. O indicador de fala do Meet não lia fala e a legenda era reenviada inteira. As regras de `NameEvidence` e `TextSimilarity` foram corrigidas e travadas com um `baseline.json` fora do git | [evidências 14](evidencias/14/README.md#reunião-real-de-0212-nomes-que-faltavam) |
| CPU do ícone animado | 4 a 5 pontos de um núcleo pelo `top`. O Instruments fica com o Kauan | [evidências 17](evidencias/17/README.md) |
| Downloads gerados | `Timbro.zip` com 9.211.598 bytes, `Timbro-Chrome.zip` com 29.342 bytes, `extensao` nula até o XPI assinado | `site/downloads/versao.json` |

As gravações e os sinais de reuniões reais ficam em `~/TimbroProvas/`, nunca no git. As evidências guardam só contagens.

## 8. Distribuição e página de download

- **Página:**
  - Fica em `site/`, em HTML e CSS estáticos, sem build, com o `vercel.json` servindo o `.xpi` como `application/x-xpinstall` e o `versao.json` sem cache.
  - **Seções:** download dos três arquivos (Mac, Firefox e Chrome **Beta**), instalação do app com **Abrir mesmo assim**, os três passos da extensão (o passo 2 mostra a ponte por navegador), o que o Timbro faz, organização (plano ou chave da API), conector, perguntas, problemas e desinstalação.
  - O `versao.js` lê o `versao.json` e preenche versões e tamanhos.
- **`make release`:**
  - Compila em Release com assinatura ad hoc e tira os símbolos de depuração.
  - Compacta o `Timbro.app` em `Timbro.zip`, copia o XPI assinado (se houver) para `Timbro-Firefox.xpi`, gera o `Timbro-Chrome.zip` e escreve o `versao.json`.
  - Recusa publicar se achar no pacote o team ID, o e-mail ou o certificado da máquina, ou um caminho da pasta pessoal.
- **Estado:**
  - A página está pronta e conferida em 1440, 1024 e 768 px, e os downloads de `df76c23` estão commitados.
  - Ainda não foi publicada. O Kauan cria o projeto na Vercel com **Root Directory** `site`.
  - Sem o XPI assinado, o card do Firefox aponta para a falta dele.
- **Para quem baixa:**
  - O app pede **Abrir mesmo assim** na primeira vez e pede as permissões de novo a cada versão (assinatura ad hoc).
  - A organização vem desligada.
  - A chave da API fica no Keychain da pessoa.

## 9. Como trabalhar no repositório

- **Comandos:** tudo pela raiz com `make`. A tabela completa e as regras de assinatura estão no [AGENTS.md](../AGENTS.md#comandos).
  - `make test` roda o `swift test` do TimbroKit, o `vitest` da extensão e os testes do host.
  - `make lint` roda o `swift format lint --strict`, o `tsc` e o `web-ext lint`.
  - `make run` compila e abre o app.
  - `make release` gera a página.
- **Verificar sem as permissões do macOS:** o build Debug tem ganchos para isso, todos descritos no AGENTS.md.
  - `--render-states`, `--render-settings`, `--render-review` e `--render-icons` desenham as telas em PNG.
  - `--fake-session` troca microfone, áudio, permissões, motores, Claude e API por falsos.
  - `docs/evidencias/01/timbro-debug.swift` age como os botões e despeja o estado (`dump-state`) e a árvore de acessibilidade.
  - Cada ticket tem um `verificar-fluxo.sh` em `docs/evidencias/NN/`.
- **Como os tickets foram feitos:**
  - Uma sessão de agente por ticket (construtoras no Sonnet 5.5), numa branch `tNN-slug`, de preferência em worktree.
  - Uma sessão orquestradora (Opus 5.5) revisa e integra na `main` com `git merge --no-ff` e mensagem em português.
  - A integração só acontece com `make test`, `make lint` e `make build` verdes, e o push vai pelo host SSH `github-pessoal`.
  - O `gh` não é usado neste repositório.
- **Testes sensíveis ao tempo:** com a máquina carregada (load average perto de 70), `BridgeServiceTests`, `BridgeRelayTests`, `SessionMeetingAudioTests` e os de pausa falham por tempo. Rode de novo em série:

  ```bash
  DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --package-path Packages/TimbroKit --no-parallel --filter BridgeServiceTests
  ```

- **O Timbro deste Mac:** é o build Debug em `build/DerivedData/Build/Products/Debug/Timbro.app`, com a ponte do `make install-host`. Depois de cada integração:
  - rode `make build` e `make install-host`;
  - reabra o app só se o `dump-state` disser `ready`, com `kill <pid>` e `open`, nunca `make run`.
- **Privacidade:**
  - Nada de áudio, transcrição, sinais ou nomes de reuniões reais no git.
  - Nomes e textos só como dados privados do `os.Logger`.
  - Chaves só no ambiente ou no Keychain.

## 10. O que é do Kauan

Na ordem que destrava mais coisa. O passo a passo de cada item está no [roteiro da manhã](ROTEIRO-DA-MANHA.md) e no [cronograma](CRONOGRAMA.md).

**Publicar**

1. Criar o projeto na Vercel a partir deste repositório, com **Root Directory** `site`, e mandar o endereço. A sessão orquestradora põe o endereço no README e no link canônico da página.
2. Criar as chaves da AMO, deixá-las só no terminal ou no Keychain e assinar a extensão:

   ```bash
   make ext-sign
   ```

   Depois, gerar de novo os downloads e commitar `site/downloads/`:

   ```bash
   make release
   ```

**Checagens no Mac** (roteiro, seção 2, cerca de 1h30)

3. Ícone e painel com o mouse real (01), 1 minuto de fala (05), vídeo no Firefox como origem (06), headset, pausa e repouso (07).
4. `kill -9` durante uma gravação real (08), revisão com teclas e VoiceOver (10), vínculo num Meet de verdade com `make ext-run` (11), a extensão na barra do Firefox (12).
5. Configurações nos dois temas (18), os cinco ícones contra as pranchas, o Instruments e a gravação de tela (17), VoiceOver, monitores e acabamento (19).
6. Parakeet escolhido e o botão **Baixar (469 MB)** (23), o conector no Claude Desktop (22) e aprovar o formato organizado (24).

**A call** (roteiro, seção 3)

7. Uma call de 15 minutos com 3 pessoas, todas com fones e avisadas da gravação:
   - ligar **Manter áudio** antes;
   - gravar pelo Timbro com a aba vinculada e as legendas ligadas;
   - copiar o `sinais.jsonl` e as faixas para `~/TimbroProvas/`;
   - abrir as sessões dos tickets 02, 03, 04 e 14 para a análise.
8. Uma chamada de WhatsApp individual (06) e o piloto completo (16).

**Instalar de vez** (roteiro, seção 4)

9. Rodar `make install`, conferir **Testar** e **Abrir ao iniciar sessão**, reiniciar o Firefox e o Mac e salvar a captura do `about:addons` (15).

**Opcionais**

10. Instalar o Chrome e o Chromium e rodar o roteiro do ticket 20. Se passar, tirar o **Beta** da página:

    ```bash
    node docs/evidencias/20/verificar-navegador.mjs chrome
    ```

11. Salvar uma chave da API no Timbro e rodar o caso real do ticket 21, que gasta dinheiro da conta da API:

    ```bash
    docs/evidencias/21/verificar-real.sh --gastar-a-api
    ```

**Decisões**

12. O motor padrão depois da call: Apple, Parakeet, ou um ticket novo para o WhisperKit.
13. Aprovar as telas feitas sem o Figma: painel **Pausado**, painéis de recuperação, **Revisar falantes**, abas, controles com nome e modelo, tela de permissão.
14. A visibilidade do repositório no GitHub: hoje ele está público, contra a D20 (veja [12.3](#123-distribuição)).

## 11. O que não foi verificado

Consolidado das seções "não verificado" e "limites" de cada evidência.

**Precisa de voz e de call reais**

- **Captura:**
  - A1, A2, A5, A7 e A8 da Prova A, inclusive o alinhamento de até 100 ms em 15 minutos.
  - O vazamento do alto-falante no microfone.
- **Meet e nomes:**
  - B2 a B9 da Prova B: os seletores do Meet e o atraso dos sinais.
  - Qualquer número da Prova B: o replay real, a precisão das sugestões e a meta de 95% para aplicar direto (Q2).
- **Motores e vozes:**
  - A transcrição real em pt-BR pelos três motores.
  - A separação de vozes numa faixa mista do Meet com gabarito.
  - O tempo por palavra do `SpeechTranscriber` (`AppleSpeechTranscriber.words(in:)` nunca rodou com o motor real).
- **Outros:**
  - Uma chamada de WhatsApp.
  - O `kill -9` com captura real.
  - Desconectar um headset de verdade.

**Precisa de tela, teclado ou acessibilidade reais**

- Clique real no ícone sobre o Firefox em tela cheia.
- Digitar no campo **Nome da outra pessoa** com o Firefox na frente.
- **VoiceOver:** de verdade, com o ⌘F5.
- **Teclado:**
  - a Navegação por teclado completa;
  - o Tab entre controles da revisão e das Configurações (só viram janela-chave com o app ativo).
- **Ajustes do sistema:** **Reduzir Movimento** e **Aumentar Contraste** ligados nos Ajustes, não só simulados.
- **Monitores:** dois monitores físicos e Spaces.
- **Medições e capturas:**
  - o Instruments (Time Profiler e Animation Hitches) com os cinco ícones;
  - a gravação de tela;
  - as capturas do spinner girando (conferido pelo ângulo da camada, não por vídeo).

**Precisa do Kauan ou de outra máquina**

- Assinatura da AMO, XPI instalado, `make install` e reiniciar o Mac.
- **Downloads e chamadas reais:**
  - o download real do Parakeet pelo botão;
  - a primeira instalação do conector no Claude Desktop e no Claude Code de verdade;
  - uma chamada real à Messages API.
- **Um Mac limpo:**
  - baixar pela página e **Abrir mesmo assim**;
  - mover o app para Aplicativos, permissões, ponte, extensão e conector;
  - se o macOS bloqueia o `timbro-bridge` e o `timbro-mcp` quando o navegador ou o Claude os abrem.
- **Atualizações:** o que o Keychain pergunta ao ler a chave da API depois de atualizar um app assinado ad hoc.
- **Chrome e Chromium de verdade:**
  - carregar sem compactação;
  - o service worker real;
  - os manifestos da ponte nas pastas reais;
  - o DOM do Meet no Chrome.
- A publicação na Vercel.

## 12. Melhorias mapeadas

### 12.1 Dependem da call

- **Seletores do Meet.** O indicador de fala (`meet-selectors.ts`) não lia fala na reunião real. A Prova B corrige o seletor. As regras de `NameEvidence` já descartam o ruído.
- **Calibração dos nomes:**
  - os atrasos e limiares de `AttributionRules`;
  - a meta de 95% para aplicar direto no arquivo (Q2);
  - a métrica de similaridade da legenda (`TextSimilarity`).
- **Motor padrão.**
  - A Apple reprova com 3 vozes sintéticas.
  - O Parakeet foi treinado sobretudo com o português de Portugal.
  - Se ele errar o pt-BR real, o próximo é um ticket para o WhisperKit `large-v3` turbo (1,6 GB).
- **Deduplicação de eco** do alto-falante no microfone: espera o resultado da Prova A (fones com fio evitam o problema).
- **Propostas do ticket 14 para a especificação, não aplicadas:**
  - **Seção 9, passo 2:**
    - a sobreposição total é a união dos intervalos do nome;
    - indicador e legenda do mesmo nome valem o maior dos dois votos;
    - a similaridade é calculada por Dice;
    - falas com `uncertainVoice` não votam.
  - **Seção 9, passo 4:**
    - o empate entre grupos não dá o nome a nenhum;
    - o homônimo é alternativa.
  - **Seção 4.2:** registrar o `Suggestion.isAlternative`.

### 12.2 No app

- **Integrações › Extensão:** com dois navegadores conectados, a linha mostra só um (sobra do ticket 20).
- **Método de captura:** sem controle na janela. Hoje é `defaults write com.kauanbarateli.timbro capture.method screenCaptureKit`.
- **Vocabulário das Instruções:** chega à interface `Transcriber`, mas o motor da Apple ainda não o usa.
- **Formato do arquivo:** só o horário por fala liga e desliga. O campo `format` do manifesto pode crescer com mais opções.
- **Escolher outro local:** a pasta escolhida no painel **Pasta indisponível** não vira a preferência de destino.
- **Manifesto ilegível:** uma sessão assim só sai pela retenção de 7 dias. O app não a oferece.
- **`exportacoes.json` com disco cheio:** se ele falha ao ser gravado, a próxima versão é tratada como primeira exportação.
- **Escopo da captura sempre visível:** fixar no painel o aviso "Todo o áudio do Firefox" custa uns 28 pt de altura. A recomendação é manter no chip e na dica, como está.
- **Conector:**
  - Depois de atualizar o Timbro, o Claude Desktop mostra **Instalado, de outra versão do Timbro**, e é preciso instalar de novo.
  - Uma configuração do Claude Code fora do lugar padrão (`CLAUDE_CONFIG_DIR`) não é vista.
  - A busca não tem índice, o que serve para centenas de reuniões.
- **`make uninstall`:** não desliga **Abrir ao iniciar sessão** nem remove o conector. Os dois ficam para a pessoa fazer antes.

### 12.3 Distribuição

- **Repositório público.** Em 03/12, a API do GitHub responde `"visibility": "public"` para `kauanbarateli/timbro_app`, e o código abre sem login. A D20 diz o contrário: "sem tornar o repositório público". O repositório não guarda áudio, transcrições, chaves nem o team ID, mas guarda o nome do Kauan, caminhos da máquina e todo o código. A escolha é dele:
  - voltar a privado (a Vercel publica de repositório privado no plano gratuito);
  - ou registrar na D20 que ele é público.
- **Sem notarização** (D2, D20):
  - o Gatekeeper bloqueia na primeira abertura;
  - as permissões voltam a cada versão;
  - um Mac limpo pode bloquear os auxiliares.
  - Se isso acontecer, a página ganha mais um passo, ou o projeto passa a usar o Developer ID.
- **Fallback do servidor da API** (`server-side-fallback-2026-07-01`): quando acionado, o modelo de reserva é cobrado pelo preço dele. Vale citar na página ou na aba Arquivos.
- **XPI assinado:** enquanto falta, `extensao` sai `null` no `versao.json`. Cada mudança na extensão pede versão nova no manifesto e nova assinatura.
- **Chrome:** tirar o **Beta** depois do roteiro real. Publicar na Chrome Web Store fica fora (D20).
- **README:** pôr o endereço publicado no README e no `<link rel="canonical">` da página.
- **Página:**
  - O verificador de consistência da skill de design (`consistency.mjs`) ainda reprova itens da página. Não foram tratados.
  - Na versão enxuta do texto, o passo **Baixe o modelo de vozes** perdeu o aviso de que, sem o modelo, todas as falas saem como **Participante 1**. Vale avaliar se volta.

### 12.4 Acabamento e interface

- **Aprovações pendentes:** todas as telas feitas sem o Figma esperam a aprovação por captura (lista na seção 10, item 13).
- **Comparação com o Figma:** a do painel **Pausado** (quadro 6-99) e a dos painéis de recuperação não foram feitas.
- **Tela de permissão:** ficou com 198 pt de altura, contra 182 no quadro, por causa do link **Abrir Ajustes do Mac**.
- **Painel de controles:** com o nome e a linha do modelo, tem 242 pt de altura.

### 12.5 Qualidade do código e dos testes

- **Testes sensíveis ao tempo:** falham com a máquina carregada. Eles são `BridgeServiceTests`, `BridgeRelayTests`, `SessionMeetingAudioTests` e os de pausa. Vale trocar as esperas por relógio por esperas por evento.
- **`make test-release`:** fica fora do `make test`, porque compila em Release e precisa do certificado.
- **`verificar-fluxo.sh` e `verificar-acabamento.sh` do ticket 19:** precisam do Mac parado (60 s sem teclado nem clique), porque o painel de teste toma o teclado. Interrompidos, deixam a evidência pela metade.

### 12.6 Documentação e repositório

- **Status desatualizado nos tickets:** os arquivos dos tickets 02, 03, 04, 09, 10, 11, 12, 13, 14 e 19 ainda dizem **em andamento**, embora estejam integrados. O certo seria "integrado, menos …", como os outros, ou **feito** onde só falta o que é do Kauan.
- **Roteiro da manhã:** a seção 6 ainda diz que os tickets 20 e 21 estão em andamento. Os dois foram integrados em 02/12 às 23h09 e 23h15.
- **Especificação, seção 17:** ainda lista Chrome, Chromium, API e Harness como fora do escopo, e a D12 ("só o modo Local") foi superada.
- **Backlog:** o cronograma não mostra a parte de 02/12 à tarde (22, 23, 24, 25, página, 20 e 21).
- **README:** neste PR, o estado passa a apontar para este documento, e a contagem de tickets vai de 22 para 25.
- **Repositório aninhado:** a pasta-mãe `Desktop/Aplicativos` também é um repositório git. Um `git add -A` nela embutiria o Timbro. Vale pôr `Timbro/` no `.gitignore` de lá.
- **`xcode-select`:** ainda aponta para as Command Line Tools. O `Makefile` contorna com `DEVELOPER_DIR`, e o ajuste definitivo (`sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`) é do Kauan.

## 13. Fora do escopo

Da [especificação, seção 17](ESPECIFICACAO.md#17-fora-do-escopo-do-piloto), o que continua fora:

- **Captura e transcrição:**
  - importar a transcrição oficial do Meet pela REST API;
  - captura de imagem e OCR;
  - transcrição ao vivo;
  - transcrever por API (a API só organiza o texto).
- **Distribuição:**
  - notarização, Developer ID e lojas;
  - publicar na loja do Firefox ou na Chrome Web Store;
  - Macs Intel.
- **Sessões:**
  - biblioteca de vozes entre sessões;
  - detecção automática de chamadas;
  - várias sessões ao mesmo tempo.

Saíram do "fora do escopo" e foram feitos: Chrome e Chromium (20), modo API (21) e Harness (22).

## 14. Histórico

| Quando | O que aconteceu |
|---|---|
| 01/12, 22h34 | Planejamento técnico registrado: especificação, provas, backlog, 22 tickets. Q1 a Q4 decididas |
| 01/12, 23h | Contrato v1 da ponte, executável da Prova A, esqueleto do app, do pacote e da extensão (01) |
| 01/12, 23h53 | Integrada a Prova B e o contrato v1 (03) |
| 02/12, 00h33 a 03h36 | Noite dos construtores: tickets 05, 12, 02, 06, 11, 04, 07, 09, 13, 08, 10 e 18 integrados em levas, com o e2e da ponte refeito na `main` a cada leva |
| 02/12, 05h10 a 06h30 | Sugestão de nomes (14), ícones (17), instalação (15), fluxo falso com sinais e a parte sem o Kauan do 19 |
| 02/12, 07h a 08h | A Apple medida com 3 vozes, filtro do ScreenCaptureKit corrigido, ticket 23 aberto e integrado (Parakeet) |
| 02/12, 09h10 | Primeira gravação real: o tap gravou um Meet no Firefox, e o Kauan baixou o modelo de vozes |
| 02/12, 10h00 | Primeira reunião real com a extensão vinculada: 319 sinais e as correções de `NameEvidence` e `TextSimilarity` |
| 02/12, 14h a 15h43 | Decisões de 02/12: D8 revista (vínculo automático), tema do macOS e **Abrir ao iniciar sessão** |
| 02/12, 16h54 a 18h41 | D19 e ticket 24 (organizar com o Claude), ticket 22 (conector), P1 a P9 do 19, D20 e ticket 25 (distribuição) |
| 02/12, 19h a 22h20 | Página de instalação em três rodadas de texto e captura |
| 02/12, 22h42 a 23h15 | Sobras do 19, modo API (21), Chrome e Chromium (20) |
| 02/12, 23h19 a 23h57 | Downloads com o zip do Chrome e quarta rodada da página: card **Beta**, passo da ponte por navegador, correção do tablet |

O `git log --merges --first-parent main` lista cada integração com a hora.

## 15. Mapa dos documentos

| Documento | Para quê |
|---|---|
| [README](../README.md) | Visão geral, instalar noutro Mac, ambiente e riscos |
| [AGENTS.md](../AGENTS.md) | Regras para agentes, comandos e todos os ganchos de depuração |
| [CONTEXT.md](../CONTEXT.md) | Glossário e nomes no código |
| [ESPECIFICACAO.md](ESPECIFICACAO.md) | Contratos, estados, decisões e critérios do piloto |
| [PROVAS.md](PROVAS.md) | Roteiros e resultados das provas A, A2 e B |
| [BACKLOG.md](BACKLOG.md) | Os 25 tickets, dependências e caminho crítico |
| [CRONOGRAMA.md](CRONOGRAMA.md) | A parte do Kauan em blocos, do primeiro vínculo ao piloto |
| [ROTEIRO-DA-MANHA.md](ROTEIRO-DA-MANHA.md) | Permissões, checagens no Mac, calls, instalação e decisões pequenas |
| [tickets/](tickets/) | Um arquivo por ticket, com critérios e evidência pedida |
| `evidencias/NN/README.md` | O que cada ticket provou, como repetir e o que ficou de fora |
| [Extension/README.md](../Extension/README.md) | Extensão: build, pacotes e carregar no Chrome |
| [Protocol/README.md](../Protocol/README.md) | Contrato da ponte e fixtures |
