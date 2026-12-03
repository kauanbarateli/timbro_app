# Evidência do ticket 19 · Acessibilidade e acabamento

Metade do ticket que não depende do Kauan: teclado e foco, VoiceOver, monitores, Spaces e tela cheia,
e a lista de acabamento. O que só um Mac de verdade responde (VoiceOver ligado, Reduzir Movimento,
dois monitores físicos) está em **O que é seu**, no fim.

Como verificar de novo: `docs/evidencias/19/verificar-fluxo.sh` (build Debug, sem permissão do macOS,
sem microfone, sem segundo monitor). A saída vai para [verificar-fluxo.txt](verificar-fluxo.txt) e os
despejos para [fluxo-com-falsos/](fluxo-com-falsos/). O acabamento P1 a P9 tem o próprio script,
`docs/evidencias/19/verificar-acabamento.sh`, com a saída em
[verificar-acabamento.txt](verificar-acabamento.txt) e as imagens em [acabamento/](acabamento/). Os
dois rodam numa cópia isolada do app ([isolar.sh](isolar.sh)): os comandos de teste dela não chegam a
outro Timbro aberto, e vice-versa. O painel de teste toma o teclado e um clique fora o fecha, então a
parte ao vivo espera o Mac ficar 60 s sem teclado nem clique e para no primeiro que houver. Rode com
o Mac parado.

## Como se verifica sem VoiceOver

O VoiceOver lê a árvore de acessibilidade do app. O Timbro a despeja de dentro do processo, sem a
permissão de acessibilidade do macOS, e entrega teclas à janela pelo mesmo caminho de uma tecla de
verdade. Os ganchos estão em `docs/evidencias/01/timbro-debug.swift` e no `AGENTS.md`:

| Gancho | O que faz |
|---|---|
| `dump-accessibility <arquivo>` | A árvore de cada janela: papel, rótulo, título, valor, dica, foco, seleção, filhos |
| `a11y key <tecla>` | Tab, Shift+Tab, Return, Espaço, Esc, setas, texto, na janela que tem o teclado |
| `a11y post <tecla>` | A mesma tecla, posta na fila do app: é de onde um menu aberto a lê |
| `a11y press <janela>:<rótulo>` | Aciona um elemento como o VoiceOver acionaria |
| `a11y snapshot <janela>:<png>` | A janela como está, com o anel de foco (o `--render-states` não mostra foco) |
| `screens <geometria>` | Troca os monitores por uma geometria inventada e avisa o app como o macOS avisa |
| `a11y field <janela>` | Põe o teclado no campo de texto da janela, como um clique nele |
| `dump-state` | Ganha `frontmostApp`, `announcements` (o que o VoiceOver teria ouvido) e `screens`; em `controls`, `chipMenu` (o último menu de chip: linhas, aberto, escolha) e `spinner` (se gira e o ângulo na tela); em `controls` e `review`, `fieldCaret` e `fieldSelection` (as cores do cursor e da seleção do campo em edição) |

`arvore.py` lê os despejos. Os modos falsos (`--fake-session`, `--preferences-suite`) seguem valendo:
nada toca nas preferências nem na posição do ícone de verdade.

## Checklist da especificação, seção 13.1

| Item | Verificado por gancho | É seu |
|---|---|---|
| **O painel abre com foco no botão principal** | Sim, em todas as telas: Controles (Iniciar gravação), Gravando e Pausado (Encerrar gravação), Salvo (Revisar falantes, ou Ver destino sem revisão), Permissão (Tentar novamente), Pasta indisponível (Escolher outro local), Gravação interrompida (Processar o que foi gravado). Seção A e B do fluxo. | Ver o anel no seu tema |
| **Tab percorre os controles na ordem visual** | Sim no painel: Controles (Ajustes → Microfone → Áudio da reunião → Nome → Baixar → Iniciar), Gravando (Pausar), Pausado (Continuar), Permissão (Fechar → Abrir Ajustes do Mac), Pasta (Agora não), Interrompida (Descartar). | Tab nas janelas **Revisar falantes** e **Configurações** |
| **Esc fecha o painel** | Sim, e a gravação continua. Num painel que abriu sozinho, Esc não faz nada, porque ele não tem o teclado. | — |
| **Abrir o painel não tira o foco da janela do Meet** | Em parte: o app da frente (`frontmostApp`) é o mesmo antes, durante e depois, e o painel é `nonactivatingPanel`. Aberto pela pessoa, o painel vira a janela-chave **sem ativar o app** (o teclado vem para ele até o Esc). Aberto sozinho, não toma o teclado. | Com o Meet de verdade: clicar no ícone, ver o Firefox continuar na barra de menus, Esc, e digitar no chat do Meet |
| **VoiceOver: o ícone anuncia o estado** | Sim: "Timbro, pronto para gravar", "Timbro, gravando, 12 minutos", "Timbro, gravação pausada, 12 minutos", "Timbro, precisa de atenção". Lido da árvore. | Ouvir com o VoiceOver ligado |
| **Cada transição de estado gera anúncio** | Sim: `NSAccessibility.post(.announcementRequested)` em cada mudança de estado, com prioridade alta nos urgentes (permissão, pausa por repouso, pasta indisponível, falha, gravação interrompida). Ordem em [fluxo-com-falsos/anuncios.txt](fluxo-com-falsos/anuncios.txt). | Ouvir os anúncios (volume, se cortam o que o VoiceOver está lendo) |
| **A revisão lê grupo, nome e número de falas** | Sim: "Grupo 2: Participante 2, 2 falas, sugestão: Carla, 1 fala para conferir", com "nome confirmado" depois de confirmado. O menu de mover diz de qual fala é. | Ouvir a janela inteira |
| **Reduzir Movimento** | Já verificado no ticket 17 (`TIMBRO_REDUCE_MOTION`). O painel segue a opção do sistema: sem escala na entrada, só opacidade. | Alternar a opção do macOS com o app aberto |
| **Amplitude real e custo** | Ticket 17 | Instruments |

### Monitores, Spaces e tela cheia

| Item | Verificado por gancho | É seu |
|---|---|---|
| Monitor ligado, desligado, trocado | Sim, com geometrias simuladas (`screens`): o ícone fica num monitor que existe; o painel aberto acompanha; a posição escolhida continua guardada e **religar o monitor devolve o ícone ao lugar que ele tinha** (seção E). | Ligar e desligar um monitor de verdade, e mudar a disposição nos Ajustes do Mac |
| Posição guardada fora de todos os monitores | Sim: três posições (longe demais, negativa, no segundo monitor ausente) voltam para um monitor visível. Testes em `IconPlacementTests` (`IconMonitorChangeTests`). | — |
| Ícone em todos os Spaces e sobre apps em tela cheia | Os atributos que decidem isso, no ícone e no painel: `canJoinAllSpaces`, `fullScreenAuxiliary`, `stationary`, nível flutuante, painel que não ativa o app (seção F). | Trocar de Space e abrir o Firefox em tela cheia: o ícone fica; o painel abre sobre a tela cheia |

## Lista de acabamento

Feita com `impeccable` (crítica, só leitura), `emil-design-eng`, `animate` e `animation-performance`,
adaptadas ao nativo: sem CSS, as perguntas são as mesmas (isto deve animar? com que curva e duração?
roda fora da thread principal?). As telas dos tickets 07, 08, 10, 17 e 18 ainda esperavam sua
aprovação, então na primeira passada entrou só o que é acessibilidade ou erro claro. Cor, medida e
tipografia ficaram como proposta (P1 a P9), que você aprovou em 02/12/2026.

### Aplicado na primeira passada

| # | Antes | Depois |
|---|---|---|
| 1 | Nenhum controle do painel mostrava o foco do teclado | Anel branco de 1,5 pt com vão de 3,5 pt (contraste 14,9:1 com o fundo), sem animar: quem navega pelo teclado quer ver o foco na hora. Antes: [Controles](capturas/antes-01-controles.png), [Pausado](capturas/antes-05f-pausado-duas-fontes.png), [Salvo](capturas/antes-07b-salvo-com-revisao.png) (o `--render-states`, onde nada tem foco; o conteúdo difere um pouco porque o fluxo real tem o Firefox escolhido e o modelo de vozes por baixar, mas o anel é o que muda) · Depois: [01](capturas/depois-01-controles-principal.png), [Tab em Baixar](capturas/depois-02-controles-baixar.png), [campo de nome](capturas/depois-03-controles-nome.png), [Ajustes](capturas/depois-04-controles-ajustes.png), [Pausado](capturas/depois-05-pausado.png), [Salvo](capturas/depois-06-salvo.png) |
| 2 | O botão do SwiftUI só entra no Tab com a Navegação por teclado completa do macOS | Todo botão do painel é alcançável por Tab e ativável por Espaço e Return (`.panelKeys`) |
| 3 | O ícone dizia "Timbro" sem estado | "Timbro, gravando, 12 minutos" (rótulo vem do estado e do tempo) |
| 4 | Transições de estado em silêncio para o VoiceOver | Um anúncio por transição, sem repetir o progresso da transcrição |
| 5 | Campo **Seu nome** (Configurações › Instruções) sem rótulo | Rótulo "Seu nome" |
| 6 | A prévia do formato (Aparência) era um elemento de papel desconhecido | Imagem com o rótulo "Prévia do formato Redondo, em repouso" |
| 7 | A faixa de abas era quatro botões soltos | Grupo "Seções dos ajustes" |
| 8 | Na revisão, o visto da lista só dizia "confirmado" aos olhos | O rótulo diz "nome confirmado"; o menu de mover diz "Mover a fala de 00:05:20"; o detalhe do grupo tem nome |
| 9 | **Bug:** arrastar o ícone num teste gravava a posição nas preferências de verdade | A posição vai para as mesmas preferências do resto (`Preferences.placementStore`) |
| 10 | **Bug:** com um monitor desligado, o ícone ia para outro e nunca voltava ao religar o primeiro; o painel aberto ficava onde estava | `IconPlacement.settle` devolve o ícone à posição guardada quando ela volta a cair num monitor; o painel aberto reancora no ícone |

### Aplicado · P1 a P9 (aprovadas em 02/12/2026)

As imagens saem de [verificar-acabamento.sh](verificar-acabamento.sh): o **antes** é o app do commit
`cd72bb7`, o **depois** é o desta branch, com os mesmos dados falsos.

| # | O que se via | O que ficou | Antes · Depois |
|---|---|---|---|
| P1 | Em Gravando e Pausado, as duas legendas ficavam a 12 pt do botão | +10 pt de respiro antes do botão. O painel passa de 346×197 para 346×207 | Gravando: [antes](acabamento/p1-antes-04-gravando-duas-fontes.png) · [depois](acabamento/p1-depois-04-gravando-duas-fontes.png). Pausado: [antes](acabamento/p1-antes-05f-pausado-duas-fontes.png) · [depois](acabamento/p1-depois-05f-pausado-duas-fontes.png) |
| P2 | Em Pausado por repouso, a explicação saía em branco e o estado em cinza | As duas em cinza (`#A6A6A6`): nenhuma pesa mais que a outra | [antes](acabamento/p2-antes-05g-pausado-repouso.png) · [depois](acabamento/p2-depois-05g-pausado-repouso.png) · [na janela](acabamento/p2-depois-ao-vivo-repouso.png) |
| P3 | Gravação interrompida reservava três linhas de texto e usava duas | A altura segue o texto: o painel de 317×198 fica com 317×157 numa mensagem de duas linhas e 317×173 numa de três. A pasta indisponível fica como estava | [antes](acabamento/p3-antes-20-interrompida.png) · [depois](acabamento/p3-depois-20-interrompida.png) · [na janela](acabamento/p3-depois-ao-vivo-interrompida.png) |
| P4 | Cursor do campo de nome no azul do sistema | `.tint(.white)`: cursor branco (`#FFFFFF`, lido do editor de texto) | [antes](acabamento/p4-antes-cursor.png) · [depois](acabamento/p4-depois-cursor.png) |
| P5 | O painel fechava com `easeIn` de 100 ms, e **Esc** também animava | Saída com `easeOut` de 100 ms. **Esc** fecha sem animação: a janela já saiu no comando seguinte | É movimento: as duas medidas estão em [verificar-acabamento.txt](verificar-acabamento.txt) |
| P6 | O spinner de **Preparando** usava `TimelineView` a 30 quadros por segundo | `repeatForever` linear, uma volta por segundo; parado com Reduzir Movimento. Veja a medida abaixo: o ganho esperado não apareceu | [antes](acabamento/p6-antes-06-preparando.png) · [depois](acabamento/p6-depois-06-preparando.png) · girando: [quadro 1](acabamento/p6-depois-ao-vivo-quadro-1.png) · [quadro 2](acabamento/p6-depois-ao-vivo-quadro-2.png) |
| P7 | **Todas / Para conferir** no controle segmentado do sistema | Duas pílulas com as medidas de `NameChipStyle`: a escolhida com o fundo cinza, a outra só com o texto. Para o VoiceOver continua um controle de duas opções chamado **Falas** | [antes](acabamento/p7-antes-02-falas-para-conferir.png) · [depois](acabamento/p7-depois-02-falas-para-conferir.png). Todas: [antes](acabamento/p7-antes-01-grupo-com-sugestao.png) · [depois](acabamento/p7-depois-01-grupo-com-sugestao.png). Na janela: [para conferir](acabamento/p7-depois-ao-vivo-para-conferir.png) · [todas](acabamento/p7-depois-ao-vivo-todas.png) |
| P8 | O fundo dos controles tem 1,15:1 contra o painel, também com **Aumentar Contraste** | Com a opção ligada, contorno de 1 pt `#8A8A8A` nos chips, botões cinza e campo de nome do painel e, na revisão, nos botões cinza, no campo de nome, no filtro escolhido e no grupo selecionado. O anel de foco da lista fica opaco, com 2 pt. Desligada, nada muda | Controles: [antes](acabamento/p8-antes-14-controles-nome-e-modelo.png) · [depois](acabamento/p8-depois-14-controles-nome-e-modelo.png). Pasta: [antes](acabamento/p8-antes-21-pasta-indisponivel.png) · [depois](acabamento/p8-depois-21-pasta-indisponivel.png). Revisão: [antes](acabamento/p8-antes-02-falas-para-conferir-revisao.png) · [depois](acabamento/p8-depois-02-falas-para-conferir-revisao.png). Com o foco: [no principal](acabamento/p8-depois-ao-vivo-foco-no-principal.png) · [no chip](acabamento/p8-depois-ao-vivo-foco-no-chip.png) |
| P9 | Os menus **Microfone** e **Áudio da reunião** não entravam no Tab sem a Navegação por teclado completa | Cada chip é um botão do painel que abre um `NSMenu` (`ChipMenu`), com as mesmas linhas de antes. Tab chega, Espaço e Return abrem, o VoiceOver aciona, **Esc** fecha só o menu e o foco fica no chip, também depois de escolher | [antes](acabamento/p9-antes-02-controles-com-origem.png) · [depois](acabamento/p9-depois-02-controles-com-origem.png) · [foco no Microfone](acabamento/p9-depois-ao-vivo-foco-microfone.png) |

**P9, um conserto junto.** Na primeira rodada ao vivo, escolher **Só o microfone** pelo teclado
levava o foco a **Iniciar gravação**, e o Espaço seguinte começava a gravar. A tela de controles com
e sem o campo de nome eram duas ramificações no SwiftUI, então a escolha refazia a tela. Agora é uma
só (`PanelScreenView`), e o foco fica no chip.

Nas capturas de antes, os chips **Microfone** e **Firefox** aparecem esticados: era a captura fora
da tela do `Menu` antigo. Na janela de verdade eles já abraçavam o texto, como as capturas de agora.

#### P6: o que a medida mostrou

A proposta dizia que o `repeatForever` seria animado "fora da thread principal". **Não é o que
acontece.** [sonda-spinner.swift](sonda-spinner.swift) girou o mesmo arco de três jeitos, fora do
app, numa janela de 60 pt ([saída completa](sonda-spinner.txt)):

| Versão | Corpo avaliado em 20,5 s | CPU do processo | Thread principal ocupada |
|---|---|---|---|
| `TimelineView`, de antes | 645 ou 646 vezes | 1,9 a 2,2% | 2,5 a 2,8% |
| `repeatForever`, aplicado | nenhuma | 2,4% | 3,5 a 3,9% |
| `CABasicAnimation`, para referência | nenhuma | 0,0% | 0,0% |

O corpo da view deixa de ser reavaliado a cada quadro, mas o SwiftUI continua interpolando o ângulo
na thread principal, agora sem o limite de 30 quadros por segundo. Nesta medida o custo ficou um
pouco maior que antes. Ficou aplicado como aprovado, e o spinner só aparece durante o
**Preparando**. Quem de fato sai da thread principal é uma `CABasicAnimation` num `CAShapeLayer`:
trocar o spinner por ela é um ajuste pequeno, se você quiser. A troca foi feita depois: veja
[Sobras de 02/12](#sobras-de-02122026).

#### Efeitos que vale olhar

Os dois foram resolvidos nas [sobras de 02/12](#sobras-de-02122026).

- **P4:** o `.tint` vale também para a seleção de texto do campo, que passa de azul (`#3F638B`) a
  cinza (`#8B8B8B`). O texto branco sobre ela cai de 6,2:1 para 3,4:1. O campo de nome da janela
  **Revisar falantes** não estava na proposta e segue com o cursor azul.
- **P8:** a janela de Configurações usa componentes próprios e não ganhou o contorno. O menu de três
  pontos de cada fala também não: o menu sem borda do SwiftUI desenha só o símbolo.

Contraste medido (WCAG): texto secundário `#A6A6A6` sobre o painel 7,5:1 e sobre o controle 6,5:1;
branco sobre o painel 18,3:1; anel de foco 14,9:1; contorno do Aumentar Contraste `#8A8A8A` 5,3:1
sobre o painel e 4,6:1 sobre o controle. O desabilitado (1,8:1 no principal) é isento.

## Sobras de 02/12/2026

Os três pontos que ficaram abertos depois do P1 a P9. O **antes** é o `main` no commit `896299d`.

| Ponto | Antes | Depois | Imagens |
|---|---|---|---|
| Spinner do **Preparando** (P6) | `repeatForever` do SwiftUI, interpolado na thread principal | `CABasicAnimation` de rotação num `CAShapeLayer` (`ProgressSpinner`), uma volta por segundo; com Reduzir Movimento (ou `TIMBRO_REDUCE_MOTION=1`), arco parado. Nas capturas do `--render-states`, que não desenham vistas do AppKit, sai o mesmo arco em SwiftUI | [SwiftUI à esquerda, Core Animation à direita](sobras/spinner-swiftui-e-coreanimation.png) (8×) |
| Campos de nome (P4) | Painel: cursor branco, seleção `#8B8B8B` (branco a 3,4:1). Revisão: cursor azul | Os dois: cursor branco e seleção `#5E5E5E` (branco a 6,5:1; a seleção a 2,5:1 do campo). O SwiftUI repinta o editor com o `tint` a cada edição, então a cor é reposta quando a seleção muda (`darkFieldColors()`) | Medidas na tela, no app: [painel](acabamento/p4-depois-ao-vivo-selecao.png) e [revisão](acabamento/p4-depois-ao-vivo-revisao.png), com a seleção desenhada em `#5E5E5E`, o campo em `#222222` e nenhum pixel azul |
| **Aumentar Contraste** nas Configurações e na revisão (P8) | Sem contorno | Contorno de 1 pt `#8A8A8A` nas abas não escolhidas, nos cartões, nos botões cinza, nos campos de texto e nos cartões de formato (o escolhido passa a 2 pt). Na revisão, o menu de três pontos ganha o contorno em volta da área de clique (20×14 pt), sem trocar o menu do sistema | Geral: [antes](sobras/contraste-antes-geral.png) · [depois](sobras/contraste-depois-geral.png). Aparência: [antes](sobras/contraste-antes-aparencia.png) · [depois](sobras/contraste-depois-aparencia.png) · escuro [antes](sobras/contraste-antes-aparencia-escuro.png) · [depois](sobras/contraste-depois-aparencia-escuro.png). Arquivos: [antes](sobras/contraste-antes-arquivos.png) · [depois](sobras/contraste-depois-arquivos.png). Integrações: [antes](sobras/contraste-antes-integracoes.png) · [depois](sobras/contraste-depois-integracoes.png) · escuro [antes](sobras/contraste-antes-integracoes-escuro.png) · [depois](sobras/contraste-depois-integracoes-escuro.png). Instruções: [antes](sobras/contraste-antes-instrucoes.png) · [depois](sobras/contraste-depois-instrucoes.png). Revisão: [antes](sobras/contraste-antes-revisao.png) · [depois](sobras/contraste-depois-revisao.png) |

Ficaram sem contorno o botão principal (o fundo dele já se destaca), as pílulas de estado (não são
controles), as linhas divisórias e os componentes do sistema (interruptores, menu de idioma,
progresso): quem os desenha é o macOS, e a opção simulada não chega a eles. Nas Configurações, `#8A8A8A` tem 3,5:1
sobre o branco e 3,1:1 sobre o realce no tema claro, e de 4,6:1 a 5,3:1 no escuro.

### O spinner, medido

[sonda-spinner.swift](sonda-spinner.swift), agora compilada junto do `ProgressSpinner` do app,
numa janela de 60 pt ([saída completa](sonda-spinner-sobras.txt); três rodadas de CPU e duas
amostras da thread principal):

| Versão | Corpo avaliado em 19,5 s | CPU do processo | Thread principal ocupada |
|---|---|---|---|
| `TimelineView`, antes do P6 | 614 ou 615 vezes | 1,9 a 3,1% | 2,5 a 3,8% |
| `repeatForever`, antes desta mudança | nenhuma | 2,1 a 3,0% | 2,4 a 4,6% |
| `ProgressSpinner` do app | nenhuma | 0,0 a 0,1% | 0,0% |
| O mesmo, com a composição do painel (sombra e grupo) | nenhuma | 0,0 a 0,2% | 0,0% |
| O mesmo, com Reduzir Movimento | nenhuma | 0,0 a 0,8% | 0,0% |

O ângulo na tela, lido da camada de apresentação, anda enquanto gira e fica em 0° com Reduzir
Movimento. Para a aparência, o mesmo arco desenhado pelo SwiftUI e pela camada difere só no
serrilhado: 58 pixels com diferença acima de 32 níveis (no máximo 50) numa captura de 36×36 px.

### Regressão

- [verificar-acabamento.sh](verificar-acabamento.sh), com o Mac parado, numa cópia isolada: tudo
  conferido ([saída](verificar-acabamento-sobras.txt)). Ganhou as checagens das sobras: cursor e
  seleção dos dois campos de nome, o ângulo do spinner antes e depois de fechar e reabrir o painel
  (83° em cerca de 0,25 s) e o arco parado com Reduzir Movimento. A saída e as imagens do P1 a P9
  ficaram como estavam.
- [verificar-fluxo.sh](verificar-fluxo.sh), a regressão do ticket, que não rodava até o fim desde
  antes do P1 a P9: rodou inteiro depois das sobras, na primeira tentativa, tudo conferido
  ([saída](verificar-fluxo.txt), despejos em [fluxo-com-falsos/](fluxo-com-falsos/) e as capturas
  `depois-*` de [capturas/](capturas/), refeitas com o app de agora).
- `make test` (834 testes do `TimbroKit`, 310 da extensão e o `test-host`), `make lint` e
  `make build`: verdes.
- Capturas de antes e depois com `--render-states`, `--render-review` e `--render-settings`
  (`--fake-session`). **Aumentar Contraste desligado, nada muda:** painel (36 de 36) e revisão
  (7 de 7) saem idênticos pixel a pixel; das 68 das Configurações, 64 são idênticas e 4 diferem só
  no número da pasta temporária escrito na tela. Com a opção ligada, o painel sai idêntico (36 de
  36), a revisão muda só na coluna dos três pontos, e as 68 das Configurações ganham os contornos.

## O que é seu

Roteiro com o VoiceOver (⌘F5) e o Mac de verdade. Marque ao executar.

- [ ] **VoiceOver, ícone.** Passar o cursor do VoiceOver no ícone: "Timbro, pronto para gravar". Gravar um pouco: "Timbro, gravando, menos de 1 minuto". Pausar: "gravação pausada".
- [ ] **VoiceOver, anúncios.** Iniciar, pausar, retomar, encerrar: cada transição é falada sem o VoiceOver estar no ícone. Fechar a tampa e abrir com uma gravação rodando: "pausada porque o Mac entrou em repouso" (prioridade alta).
- [ ] **VoiceOver, painel.** Cada botão é lido com o nome; os menus dizem o valor ("Padrão do sistema"); o campo de nome diz o rótulo e a dica.
- [ ] **VoiceOver, revisão.** A lista lê "Grupo 2: Participante 2, 2 falas, sugestão: Carla…"; o menu de cada fala lê "Mover a fala de 00:05:20" e **não** lê também "Mais" (o `Menu` de três pontos ainda expõe esse nome na árvore; só o VoiceOver diz se ele o fala).
- [ ] **Foco do Meet.** Com o Meet em primeiro plano: clicar no ícone. O Firefox continua na barra de menus; o foco do teclado vai ao painel. Esc devolve o teclado ao Meet: digitar no chat funciona. Um painel que abre sozinho (arquivo salvo) não rouba o que se digita.
- [ ] **Navegação por teclado completa** (Ajustes do Sistema › Teclado). Tab nas janelas **Revisar falantes** e **Configurações** percorre na ordem visual (a faixa de abas, os campos, os botões do rodapé).
- [ ] **Menus pelo teclado (P9).** Com a Navegação por teclado completa **desligada** e o painel aberto: Tab chega a **Microfone** e **Áudio da reunião**, Espaço abre, setas e Return escolhem, Esc fecha só o menu. Escolher um microfone de verdade e gravar alguns segundos (o agente não escolheu nenhum).
- [ ] **Saída do painel (P5).** Fechar clicando no ícone: sai rápido, sem demora no começo. Fechar com Esc: some na hora.
- [ ] **Aumentar Contraste (P8).** Com o app aberto, ligar e desligar em Ajustes do Sistema › Acessibilidade › Tela: os contornos aparecem e somem no painel, na revisão e nas Configurações.
- [ ] **Olhar o acabamento.** O respiro de Gravando (P1), o repouso em cinza (P2), a Gravação interrompida mais baixa (P3), o cursor branco e a seleção em cinza escuro nos campos de nome do painel e da revisão (P4) e o filtro da revisão (P7).
- [ ] **Reduzir Movimento.** Alternar a opção com o app aberto: o painel entra sem escala, o ícone vira pose fixa e o spinner de **Preparando** para.
- [ ] **Dois monitores.** Arrastar o ícone para o segundo; desligar o cabo: o ícone vem para o primeiro e o painel aberto vai atrás; religar: o ícone volta. Mudar a disposição nos Ajustes do Mac.
- [ ] **Spaces e tela cheia.** Trocar de Space (ctrl+setas): o ícone está nos dois. Firefox em tela cheia (⌃⌘F): o ícone aparece sobre ele e o painel abre sobre a tela cheia.

## Limites desta verificação

- O `verificar-fluxo.sh` e o `verificar-acabamento.sh` precisam do Mac parado. Se o fluxo for interrompido, a evidência fica pela metade: rode de novo ou desfaça pelo git.
- O spinner girando foi conferido pelo ângulo da camada que está na tela (`dump-state`), não por vídeo: a captura da janela desenha o arco parado.
- Uma janela comum (revisão, Configurações) só vira a janela-chave com o app ativo. Um agente não consegue ativar o Timbro enquanto outro app segura o primeiro plano (aqui, um diálogo antigo do `SecurityAgent`). Nessas janelas as teclas foram entregues à janela visível (setas, Espaço e Esc da revisão funcionam), mas **o Tab entre controles delas não foi visto**.
- A Navegação por teclado completa não foi ligada: `-AppleKeyboardUIMode 2` só no processo não mudou o comportamento dos menus.
- A captura do painel por `cacheDisplay` sai em branco nas telas Gravando e Preparando (animação a cada quadro); o anel ficou documentado nas telas Controles, Pausado, Salvo e Permissão.
- Um agente não aciona o VoiceOver, não liga Reduzir Movimento e não liga monitores: tudo isso é do roteiro acima.
- Os menus de chip foram abertos e percorridos pelos ganchos (`a11y key`, `a11y post`), sem teclado físico. Nenhum item do menu **Microfone** foi escolhido, porque a escolha iria para as preferências de verdade.
- **Aumentar Contraste** é simulado por `TIMBRO_INCREASE_CONTRAST=1`; o aviso que o macOS manda ao ligar a opção com o app aberto não foi exercido, e a aparência dos componentes do sistema nas Configurações com a opção ligada de verdade não foi vista.
- O cenário falso não tem fala para conferir. Para ver o filtro do P7 ao vivo, o fluxo junta as falas da reunião num grupo só e marca uma, no `documento.json` guardado enquanto a pasta de destino está fora; depois derruba o app e o reabre.
