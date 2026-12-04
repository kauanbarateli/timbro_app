# 35 · Configurações com barra lateral

**Status:** a fazer.

Contexto: [ticket 17](17-icones-flutuantes-e-aparencia.md) · [ticket 18](18-configuracoes-arquivos-instrucoes-e-integracoes.md) · [ticket 19](19-acessibilidade-e-acabamento.md) · [ticket 29](29-orientacoes-para-o-claude.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** A janela de Configurações tem uma faixa de abas própria no topo (`SettingsTabStrip`, com o desenho escuro das pranchas 04 a 07): Geral, Aparência, Arquivos, Integrações e Instruções. O Kauan quer o padrão dos apps da Apple, com a barra lateral à esquerda, como nos Ajustes do Sistema. A organização também confunde. Há informação numa aba que se configura em outra:

- **Integrações** abre com **Modo de processamento**, que só mostra: Local "Ativo", API "Em Arquivos", Harness "Não instalado".
- **Instruções** abre com uma faixa "Modo Local · Ativo" que não se muda dali.
- O motor de transcrição mora em **Instruções**, e a organização pelo Claude se divide entre **Arquivos** (ligar, Claude Code ou chave) e **Instruções** (orientações, seções extras, prévia).
- Há duas prévias de Markdown, uma em **Arquivos** e outra em **Instruções**.

**O que entrega.** Uma janela de Configurações com barra lateral nativa, seções que agrupam o que se configura junto, só informação que se usa ali e textos revistos.

## Desenho

- **Estrutura nativa.** Use `NavigationSplitView`, ou o equivalente AppKit se o SwiftUI não der conta. A barra lateral é uma lista com ícones SF Symbols, e o conteúdo é um `Form` com `.formStyle(.grouped)`, como nos Ajustes do Sistema do macOS em uso.
  - Siga as cores, os materiais e o modo escuro do sistema, em vez do fundo próprio das pranchas.
  - A janela pode mudar de tamanho, com um mínimo.
  - A barra lateral não some quando a janela é estreita.
- **Seções propostas.** O construtor pode ajustar, explicando por quê:

  | Seção | O que traz |
  |---|---|
  | **Geral** | **Abrir ao iniciar sessão** (o aviso de fora de Aplicativos fica, mais claro), tema, se houver. |
  | **Ícone** (era Aparência) | O formato do ícone flutuante e a prévia. |
  | **Transcrição** | O motor (Apple ou Parakeet, com o modelo e o download), o idioma, o seu nome e os **Nomes e termos preferidos**. Se fizer sentido, o interruptor da transcrição durante a gravação (`processing.liveTranscription`, hoje só por `defaults`). O ticket 34 põe aqui o motor na nuvem. |
  | **Arquivos** | A pasta, o horário em cada fala, **Manter áudio** e a prévia do Markdown. |
  | **Organização** | **Organizar com o Claude**, Claude Code ou chave da API, o estado, as opções avançadas, as **Orientações**, as **Seções extras** e a prévia do organizado. |
  | **Integrações** | A extensão do navegador (a ponte, com Instalar, Testar e Remover) e o conector do Claude. |
  | **Sobre** | A versão e **Licenças**. |

- **Cortar o que não se configura ali.**
  - Saem o bloco **Modo de processamento** de Integrações, a faixa "Modo Local · Ativo" e as pílulas "Ativo" que repetem o óbvio.
  - Um estado que importa, como "o conector está instalado" ou "a chave foi conferida", fica uma vez, junto do controle que o muda.
  - Uma só prévia de Markdown, se as duas puderem virar uma sem perder o que cada uma mostra. Decida e explique.
- **Textos.**
  - Reveja todos, em português do Brasil, no tom dos Ajustes do Sistema: curtos, sem jargão, com o termo do glossário.
  - Os rótulos de acessibilidade e os anúncios (ticket 19) acompanham.
  - Os textos que o ticket 31 muda no bloco do motor ("Parakeet Ultra", tamanho, termos) chegam pela main. Antes de encerrar, traga a main e fique com os textos dele.
- **Nada muda por baixo.** As preferências, as chaves do `UserDefaults`, os modelos (`SettingsModel`, `IntegrationsModel`, `ClaudeConnectorModel`) e o comportamento ficam iguais. É uma troca de apresentação e de lugar.
- **Teclado e VoiceOver** (ticket 19):
  - setas na barra lateral;
  - Tab do conteúdo para a barra lateral e de volta;
  - a seção escolhida anunciada;
  - **Aumentar Contraste** (`TIMBRO_INCREASE_CONTRAST=1`) e **Reduzir Movimento** respeitados.
- **Ganchos de depuração.**
  - `settings open <aba>`, `settings tab <aba>`, `snapshot` e `snapshot-tall` continuam valendo, com os nomes novos e os antigos como apelidos: `aparencia` vai para Ícone, `instrucoes` para Transcrição ou Organização conforme o controle.
  - Todas as ações de `settings` dos tickets 17, 18, 21 a 25 e 29 continuam funcionando.
  - O `dump-state` ganha a seção escolhida.
  - `Timbro --render-settings` desenha cada seção em claro e escuro.
- **Aprovação visual do Kauan.** Não trava o ticket: termine, registre as capturas e deixe a aprovação marcada como pendente.

**Bloqueado por.** 18, 19 e 29 (feitos). **Trilha 3 · AFK + aprovação · 2 dias.** **Toca:** `App/Sources/Timbro/Settings/` inteira, `SettingsWindowController`, os ganchos de `SettingsDebug.swift` e de `--render-settings` e os roteiros de evidência que dependem dos nomes das abas. **Não toca** `TimbroKit` nem as preferências. **Cuidado:** o ticket 31 muda, ao mesmo tempo, só os textos do bloco do motor em `InstructionsTab.swift`. Mova esse bloco por inteiro e, ao trazer a main, fique com os textos dele.

## Critérios de aceite

- [ ] A janela abre com a barra lateral nativa e as seções. A escolha da seção fica guardada entre aberturas, como a aba hoje.
- [ ] Nenhuma informação que só mostra o que se configura em outra seção: **Modo de processamento** e "Modo Local · Ativo" saíram, e cada estado aparece uma vez, junto do seu controle.
- [ ] Todas as preferências continuam lidas e gravadas nas mesmas chaves. Os roteiros dos tickets 18, 21, 22, 23, 24, 25 e 29 passam com os nomes novos ou os apelidos.
- [ ] Teclado e VoiceOver: setas na barra lateral, Tab entre a barra e o conteúdo, a seção anunciada, a árvore do `dump-accessibility` coerente. Aumentar Contraste e os dois temas conferidos.
- [ ] `Timbro --render-settings` desenha cada seção em claro e escuro, e as capturas ficam na evidência.
- [ ] Os textos revistos ficam numa tabela, antes e depois.
- [ ] `make test` e `make lint` passam.
- [ ] **Aprovação visual do Kauan** (pendente, não trava o ticket).

## Evidência

`docs/evidencias/35/`: as capturas de cada seção em claro e escuro, a tabela de textos antes e depois, o que saiu e por quê, os roteiros com os nomes novos, o despejo de acessibilidade e `make test` e `make lint`.
