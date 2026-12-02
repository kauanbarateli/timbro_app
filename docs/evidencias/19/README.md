# Evidência do ticket 19 · Acessibilidade e acabamento

Metade do ticket que não depende do Kauan: teclado e foco, VoiceOver, monitores, Spaces e tela cheia,
e a lista de acabamento. O que só um Mac de verdade responde (VoiceOver ligado, Reduzir Movimento,
dois monitores físicos) está em **O que é seu**, no fim.

Como verificar de novo: `docs/evidencias/19/verificar-fluxo.sh` (build Debug, sem permissão do macOS,
sem microfone, sem segundo monitor). A saída vai para [verificar-fluxo.txt](verificar-fluxo.txt) e os
despejos para [fluxo-com-falsos/](fluxo-com-falsos/).

## Como se verifica sem VoiceOver

O VoiceOver lê a árvore de acessibilidade do app. O Timbro a despeja de dentro do processo, sem a
permissão de acessibilidade do macOS, e entrega teclas à janela pelo mesmo caminho de uma tecla de
verdade. Os ganchos estão em `docs/evidencias/01/timbro-debug.swift` e no `AGENTS.md`:

| Gancho | O que faz |
|---|---|
| `dump-accessibility <arquivo>` | A árvore de cada janela: papel, rótulo, título, valor, dica, foco, seleção, filhos |
| `a11y key <tecla>` | Tab, Shift+Tab, Return, Espaço, Esc, setas, texto, na janela que tem o teclado |
| `a11y snapshot <janela>:<png>` | A janela como está, com o anel de foco (o `--render-states` não mostra foco) |
| `screens <geometria>` | Troca os monitores por uma geometria inventada e avisa o app como o macOS avisa |
| `dump-state` | Ganha `frontmostApp`, `announcements` (o que o VoiceOver teria ouvido) e `screens` |

`arvore.py` lê os despejos. Os modos falsos (`--fake-session`, `--preferences-suite`) seguem valendo:
nada toca nas preferências nem na posição do ícone de verdade.

## Checklist da especificação, seção 13.1

| Item | Verificado por gancho | É seu |
|---|---|---|
| **O painel abre com foco no botão principal** | Sim, em todas as telas: Controles (Iniciar gravação), Gravando e Pausado (Encerrar gravação), Salvo (Revisar falantes, ou Ver destino sem revisão), Permissão (Tentar novamente), Pasta indisponível (Escolher outro local), Gravação interrompida (Processar o que foi gravado). Seção A e B do fluxo. | Ver o anel no seu tema |
| **Tab percorre os controles na ordem visual** | Sim no painel: Controles (Ajustes → Nome → Baixar → Iniciar), Gravando (Pausar), Pausado (Continuar), Permissão (Fechar → Abrir Ajustes do Mac), Pasta (Agora não), Interrompida (Descartar). | Tab nas janelas **Revisar falantes** e **Configurações**, e nos menus Microfone e Áudio da reunião (veja abaixo) |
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
roda fora da thread principal?). As telas dos tickets 07, 08, 10, 17 e 18 ainda esperam sua
aprovação, então só entrou o que é acessibilidade ou erro claro. Cor, medida e tipografia ficam como
proposta.

### Aplicado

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

### Proposto (precisa da sua decisão)

| # | O que se vê | Proposta | Lente |
|---|---|---|---|
| P1 | Em Gravando e Pausado, as duas legendas ficam a 12 pt do botão, bem mais perto do que os blocos de cima estão entre si | +10 pt de respiro antes do botão (a altura do painel cresce 10 pt) | impeccable (ritmo) |
| P2 | Em Pausado por repouso, a linha de explicação sai em branco e a de estado em cinza: a explicação pesa mais que o estado | Igualar as duas em cinza, ou o estado em branco | impeccable (hierarquia) |
| P3 | Gravação interrompida reserva três linhas de texto e usa duas: vão grande entre o texto e os botões | Altura pelo conteúdo | impeccable (ritmo) |
| P4 | O cursor do campo de nome é azul do sistema no painel escuro | `.tint(.white)` | emil (detalhe) |
| P5 | O painel fecha com `easeIn` de 100 ms; **Esc** também anima | `easeOut` na saída (ease-in atrasa o início, que é o que o olho vê) e Esc sem animação (ação de teclado, tens de vezes por dia) | emil, animate |
| P6 | O spinner de **Preparando** usa `TimelineView` a 30 quadros por segundo: o SwiftUI reavalia o corpo a cada quadro | `repeatForever` linear, que o sistema anima fora da thread principal. Só se vê o ganho medindo no Instruments | animation-performance |
| P7 | O seletor **Todas / Para conferir** da revisão usa o estilo do sistema, fora da paleta | Desenhar como as pílulas cinza (`NameChipStyle`) | impeccable (consistência) |
| P8 | O fundo dos controles (`#222222`) sobre o painel (`#151515`) tem 1,15:1: o contorno do botão não passa de 3:1. O texto (18:1 e 7,5:1) é o que identifica o controle, então hoje é aceitável | Com **Aumentar Contraste** ligado no macOS, borda de 1 pt nos controles | impeccable (acessibilidade) |
| P9 | Os menus Microfone e Áudio da reunião são `NSPopUpButton` por baixo: não entram no Tab sem a Navegação por teclado completa | Um botão que abre o menu por Espaço, ou aceitar o padrão do macOS | — |

Contraste medido (WCAG): texto secundário `#A6A6A6` sobre o painel 7,5:1 e sobre o controle 6,5:1;
branco sobre o painel 18,3:1; anel de foco 14,9:1. O desabilitado (1,8:1 no principal) é isento.

## O que é seu

Roteiro com o VoiceOver (⌘F5) e o Mac de verdade. Marque ao executar.

- [ ] **VoiceOver, ícone.** Passar o cursor do VoiceOver no ícone: "Timbro, pronto para gravar". Gravar um pouco: "Timbro, gravando, menos de 1 minuto". Pausar: "gravação pausada".
- [ ] **VoiceOver, anúncios.** Iniciar, pausar, retomar, encerrar: cada transição é falada sem o VoiceOver estar no ícone. Fechar a tampa e abrir com uma gravação rodando: "pausada porque o Mac entrou em repouso" (prioridade alta).
- [ ] **VoiceOver, painel.** Cada botão é lido com o nome; os menus dizem o valor ("Padrão do sistema"); o campo de nome diz o rótulo e a dica.
- [ ] **VoiceOver, revisão.** A lista lê "Grupo 2: Participante 2, 2 falas, sugestão: Carla…"; o menu de cada fala lê "Mover a fala de 00:05:20" e **não** lê também "Mais" (o `Menu` de três pontos ainda expõe esse nome na árvore; só o VoiceOver diz se ele o fala).
- [ ] **Foco do Meet.** Com o Meet em primeiro plano: clicar no ícone. O Firefox continua na barra de menus; o foco do teclado vai ao painel. Esc devolve o teclado ao Meet: digitar no chat funciona. Um painel que abre sozinho (arquivo salvo) não rouba o que se digita.
- [ ] **Navegação por teclado completa** (Ajustes do Sistema › Teclado). Tab chega aos menus Microfone e Áudio da reunião e Espaço os abre; Tab nas janelas **Revisar falantes** e **Configurações** percorre na ordem visual (a faixa de abas, os campos, os botões do rodapé).
- [ ] **Reduzir Movimento.** Alternar a opção com o app aberto: o painel entra sem escala, o ícone vira pose fixa.
- [ ] **Dois monitores.** Arrastar o ícone para o segundo; desligar o cabo: o ícone vem para o primeiro e o painel aberto vai atrás; religar: o ícone volta. Mudar a disposição nos Ajustes do Mac.
- [ ] **Spaces e tela cheia.** Trocar de Space (ctrl+setas): o ícone está nos dois. Firefox em tela cheia (⌃⌘F): o ícone aparece sobre ele e o painel abre sobre a tela cheia.

## Limites desta verificação

- Uma janela comum (revisão, Configurações) só vira a janela-chave com o app ativo. Um agente não consegue ativar o Timbro enquanto outro app segura o primeiro plano (aqui, um diálogo antigo do `SecurityAgent`). Nessas janelas as teclas foram entregues à janela visível (setas, Espaço e Esc da revisão funcionam), mas **o Tab entre controles delas não foi visto**.
- A Navegação por teclado completa não foi ligada: `-AppleKeyboardUIMode 2` só no processo não mudou o comportamento dos menus.
- A captura do painel por `cacheDisplay` sai em branco nas telas Gravando e Preparando (animação a cada quadro); o anel ficou documentado nas telas Controles, Pausado, Salvo e Permissão.
- Um agente não aciona o VoiceOver, não liga Reduzir Movimento e não liga monitores: tudo isso é do roteiro acima.
