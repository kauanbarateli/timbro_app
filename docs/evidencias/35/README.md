# Ticket 35 · Configurações com barra lateral

A janela de Configurações ganhou a barra lateral nativa dos Ajustes do Sistema, no lugar da faixa de abas escura. Por decisão do Kauan de 04/12, o conteúdo de cada seção leva a identidade das pranchas 04 a 07: monocromático, título grande e uma linha em cinza, rótulos acima dos campos, botão principal preto, controle segmentado cinza-claro, divisórias finas e cartões de prévia escuros à direita. O claro e o escuro seguem o macOS. A janela se redimensiona (padrão 920 × 660, mínimo 780 × 500, largura máxima 1040). As preferências, as chaves do `UserDefaults`, os modelos e o comportamento não mudaram.

## Estrutura

| Seção | Ícone | O que traz | De onde veio |
|---|---|---|---|
| **Geral** | `gearshape` | **Abrir ao iniciar sessão**, com o aviso de quando não dá para ligar. | Geral |
| **Ícone** | `circle.circle` | Os cinco formatos em dois grupos e **Usar este formato**; à direita, o cartão **Prévia na tela**, com **Simular gravação**. | Aparência |
| **Transcrição** | `waveform` | **Motor de transcrição** (Apple ou Parakeet Ultra, com o modelo, o download e o v3 de quem já o tinha), **Idioma**, **Seu nome** e **Nomes e termos preferidos**. | Instruções |
| **Arquivos** | `folder` | **Pasta de destino** (**Escolher pasta…**, **Usar a padrão** e o ✓ **Pasta atualizada**), **Horário em cada fala**, **Manter áudio** e o formato; à direita, o cartão **Exemplo do arquivo**, com **Transcrição** ou **Organizado**. | Arquivos e Instruções |
| **Organização** | `sparkles` | **Organizar com o Claude**, **Quem organiza** (controle segmentado: Claude Code do Mac ou chave da API, com o estado ou a chave, o modelo, as opções avançadas e **Testar conexão**), **Orientações**, **Seções extras** e **Ver exemplo do arquivo**. | Arquivos e Instruções |
| **Integrações** | `puzzlepiece.extension` | **Extensão do navegador** (a ponte em cada navegador, **Instalar ponte**, **Testar** e **Remover**) e **Conector do Claude**. | Integrações |
| **Sobre** | `info.circle` | A versão e **Licenças**. | fim de Instruções |

## Prancha e captura, lado a lado

À esquerda, a janela recortada da prancha exportada em [`Timbro - Documentação visual/visuais`](../../../Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/visuais); à direita, a captura do app, as duas em escala 1. As ferramentas do Figma não estavam na sessão: a referência são os PNGs. [`comparar.swift`](comparar.swift) monta as imagens.

| Seção | Prancha | Claro | Escuro | O que difere, e por quê |
|---|---|---|---|---|
| Geral | sem prancha própria (Integrações, 07) | [claro](comparacao/claro-geral.png) | [escuro](comparacao/escuro-geral.png) | Seção criada no ticket 18; usa a mesma linguagem. |
| Ícone | 04 Redondo | [claro](comparacao/claro-icone.png) | [escuro](comparacao/escuro-icone.png) | A barra lateral troca a faixa de abas; o título é **Ícone**; o cartão diz o formato em uso. |
| Ícone, gravando | 05 Orbe, prévia de gravação | [claro](comparacao/claro-icone-gravando.png) | [escuro](comparacao/escuro-icone-gravando.png) | **Ver repouso** virou **Parar simulação**. |
| Transcrição | 06 Editar orientações (era a aba Instruções) | [claro](comparacao/claro-transcricao.png) | [escuro](comparacao/escuro-transcricao.png) | Sem prancha própria. As mudanças valem na hora, então não há **Salvar instruções** (como antes). |
| Arquivos | 06 Pasta de destino | [claro](comparacao/claro-arquivos.png) | [escuro](comparacao/escuro-arquivos.png) | Dois interruptores que vieram do ticket 18 e o seletor **Transcrição \| Organizado**, porque a prévia ficou uma só. |
| Arquivos, pasta trocada | 06 Pasta atualizada | [claro](comparacao/claro-arquivos-pasta.png) | — | O ✓ aparece ao lado dos botões. |
| Organização | 06 Orientações salvas (era a aba Instruções) | [claro](comparacao/claro-organizacao.png) | [escuro](comparacao/escuro-organizacao.png) | Uma seção só para o interruptor, quem organiza e o que se pede; sem cartão, porque a prévia mora em Arquivos. |
| Organização, API | 07 API, conexão verificada | [claro](comparacao/claro-organizacao-api.png) | [escuro](comparacao/escuro-organizacao-api.png) | O segmentado da prancha escolhe quem organiza; a URL vai para **Opções avançadas** (ticket 21); sem cartão. |
| Integrações | 07 Harness, conexão verificada | [claro](comparacao/claro-integracoes.png) | [escuro](comparacao/escuro-integracoes.png) | O segmentado **Local \| Harness \| API** e o cartão do fluxo saíram junto com **Modo de processamento**; ficam a ponte e o conector, que se instalam aqui. |
| Sobre | sem prancha própria (06) | [claro](comparacao/claro-sobre.png) | [escuro](comparacao/escuro-sobre.png) | As licenças numa lista com divisórias. |

## Decisões

- **AppKit no lugar do `NavigationSplitView`.** A janela é montada à mão pelo AppKit, e nela o `NavigationSplitView` do SwiftUI ignora a largura pedida para a coluna e deixa a barra recolher. O `NSSplitViewController` prende a barra em 200 pontos, sem recolher. A barra em si é uma `List` do SwiftUI com `.listStyle(.sidebar)`, com o material do sistema.
- **Componentes próprios no conteúdo.** `SettingsComponents.swift` desenha a página (título de 28 pt, tracking −0,7, e a linha em cinza), os campos, os botões (principal preto, secundário contornado, um sobre o cartão escuro), o interruptor nativo pintado de preto, os cartões de escolha com ✓, o segmentado cinza-claro, as listas com divisória e o cartão de prévia. As cores têm valores para o claro, o escuro e o alto contraste. O azul que sobra é o do próprio macOS: a linha escolhida na barra lateral e o realce dos menus abertos.
- **Título só no conteúdo.** O nome da seção é o título grande da página. A janela continua com o mesmo título (menu **Janela**, VoiceOver e `dump-state`), mas não o desenha na barra.
- **Uma só prévia de Markdown.** Havia duas: a da transcrição (em Arquivos) e a do organizado (em Instruções). Ficou uma, no cartão de **Arquivos**, com **Transcrição | Organizado**; a de Organizado leva as seções extras pedidas. Em **Organização**, **Ver exemplo do arquivo** leva até lá. O cabeçalho de dados entre `---` não aparece no cartão (e a nota diz isso): não muda com o que se configura e empurrava o texto para fora.
- **Sem cartão em Integrações e Organização.** Os cartões da prancha 07 explicavam o fluxo de cada modo, e o ticket manda tirar o que só descreve o que se configura em outro lugar. Os estados ficam em linhas, junto dos botões que os mudam.
- **Segmentado em Quem organiza, cartões no motor.** O segmentado cinza-claro da prancha 07 serve a duas opções curtas. O motor precisa de descrição e do botão **Baixar** ao lado de cada escolha, então fica em cartões, como os formatos do ícone.
- **Horário em cada fala** foi para **Arquivos**, porque é o formato do arquivo, e **Licenças** para **Sobre**.
- **Transcrição durante a gravação** (`processing.liveTranscription`) não ganhou interruptor. As preferências não oferecem controle para ela, de propósito, e o ticket pede que nada mude por baixo. Fica como seguimento possível.

## O que saiu e por quê

| Saiu | Onde estava | Por quê |
|---|---|---|
| Faixa de abas escura, com a marca e o **✕** | Topo da janela | A barra lateral a substitui; a janela tem os botões do macOS. |
| Bloco **Modo de processamento** (Local "Ativo", API "Em Arquivos", Harness "Não instalado") | Integrações | Só mostrava o que se configura em outro lugar. A escolha da API está em **Organização**, e o conector tem o próprio bloco. |
| Faixa **Modo Local · Ativo** | Instruções | Não se mudava dali. A frase útil (a transcrição roda no Mac e vale a partir da próxima gravação) virou o rodapé de **Motor de transcrição**. |
| Bloco **Tema** (**Automático**, **Ativo**, "Agora no escuro…") | Aparência | Não era um controle: a janela sempre segue o macOS. |
| Pílula **Em uso** do motor | Instruções | O ✓ e o contorno já dizem qual é o motor. O aviso de quando o modelo do Parakeet some continua, e as pílulas **v3 em uso** e **v3 no Mac** (ticket 31) viraram o mesmo texto em cinza no cartão do Parakeet. |
| Linha **Pasta lida** | Integrações | Repetia a pasta de **Arquivos**. O texto do conector diz "as reuniões da pasta dos arquivos". |
| Aviso "A organização está desligada. Ligue **Organizar com o Claude** em Arquivos" | Instruções | O interruptor agora está na mesma seção. Com ele desligado, o rodapé das **Orientações** diz "Só com Organizar com o Claude ligado." |
| Texto de abertura **Início de sessão** | Geral | Dizia o mesmo que o interruptor logo abaixo. |
| Segunda prévia de Markdown | Instruções | Ficou uma, em **Arquivos** (acima). |

## Textos: antes e depois

| Onde | Antes | Depois |
|---|---|---|
| Seções | Geral, Aparência, Arquivos, Integrações, Instruções | Geral, Ícone, Transcrição, Arquivos, Organização, Integrações, Sobre |
| Linha de cada seção | nenhuma | "Como o Timbro se comporta no seu Mac." · "Escolha o formato do ícone flutuante." · "Como o áudio vira texto neste Mac." · "Escolha onde suas transcrições serão salvas neste Mac." · "Diga se o Claude organiza suas reuniões e o que ele destaca." · "Ligue o Timbro ao navegador e ao Claude." · "A versão e as licenças do que o Timbro usa." |
| Geral | "Abre o Timbro quando você entra na sua conta do Mac." | "O Timbro abre quando você entra na sua conta do Mac." |
| Geral | "Abrir Ajustes do Mac" | "Abrir Ajustes do Sistema" |
| Geral | "Fora de Aplicativos, o Timbro não abre ao iniciar sessão. Mova o Timbro.app para a pasta Aplicativos e abra por lá." | "Para ligar esta opção, mova o Timbro para a pasta Aplicativos e abra o app de lá." |
| Geral | "O macOS não deixou mudar: …" | "Não foi possível mudar: …" |
| Ícone | "Ícone flutuante" | título **Ícone** |
| Ícone | "Ver repouso" | "Parar simulação" |
| Ícone | "Visível sobre a reunião" (sob o estado) | o formato marcado, sob "Em repouso" ou "Gravando · áudio simulado" |
| Transcrição | "Como a fala vira texto, neste Mac. A escolha vale a partir da próxima gravação." | "A transcrição roda neste Mac, e o áudio não sai dele. As mudanças valem a partir da próxima gravação." |
| Transcrição | "O idioma em que as pessoas falam nas reuniões." | "O idioma falado nas reuniões." |
| Transcrição | "Como você aparece no Markdown. Vazio usa Você." | "Como você aparece no arquivo. Vazio usa Você." |
| Arquivos | "Pasta dos arquivos", "Onde o Timbro salva o Markdown de cada reunião." | "Pasta de destino" |
| Arquivos | "Escolher…" | "Escolher pasta…" |
| Arquivos | (sem confirmação) | ✓ "Pasta atualizada" |
| Arquivos | "Guarda o áudio da gravação na pasta da sessão depois de salvar. Desligado, ele é apagado ao salvar." | "Guarda o áudio na pasta da sessão. Desligado, o áudio é apagado depois de salvar." |
| Arquivos | (nada) | "Markdown (.md)": "Um arquivo por reunião, com a transcrição completa." |
| Arquivos | "Prévia do Markdown": "Assim fica *arquivo*, antes de organizar." | "Exemplo do arquivo", **Transcrição**: "Sem a organização do Claude. O cabeçalho de dados não aparece." |
| Arquivos | "Como o arquivo organizado fica" (em Instruções) | "Exemplo do arquivo", **Organizado**: "Depois que o Claude organiza. O cabeçalho de dados não aparece." |
| Organização | "Organização pelo Claude" | seção **Organização** |
| Organização | "O que o Claude deve destacar nos arquivos organizados. Valem para as próximas reuniões. A que está gravando usa as de quando começou." | "O que o Claude deve destacar no arquivo organizado." e, embaixo, "Vale a partir da próxima gravação." |
| Organização | "Saem no arquivo entre Tarefas e Transcrição, até 5. Sem nada a dizer, a seção traz …" | "Até 5, no arquivo entre Tarefas e Transcrição. Sem nada a dizer, a seção traz …" |
| Organização | "Nome de uma seção, como Orçamento" | "Por exemplo: Orçamento" |
| Organização | "Teste" (linha) | o estado do teste ao lado de **Testar conexão** |
| Organização | "Sai só o texto da reunião; o áudio fica no Mac. O uso é cobrado na conta da API, inclusive o do teste, uma fração de centavo." | "Sai só o texto da reunião; o áudio fica no Mac. O teste também é cobrado na conta da API, uma fração de centavo." |
| Organização | "Cole a chave no campo Chave, em Arquivos." (vem do `TimbroKit`) | "Cole a chave no campo Chave, acima." |
| Integrações | "Ponte", com uma linha "Firefox", "Chrome" e "Chromium" | "Ponte no Firefox", "Ponte no Chrome", "Ponte no Chromium" |
| Integrações | "Harness: conector para o Claude" | "Conector do Claude" |
| Integrações | "…listam, leem e buscam as reuniões salvas, sem poder mudá-las. Por aqui, o texto de uma reunião só vai para o Claude quando um pedido seu o lê." | "…listam, leem e buscam as reuniões da pasta dos arquivos, sem mudá-las. O texto de uma reunião só vai para o Claude quando um pedido seu o lê." |
| Sobre | "Modelos e bibliotecas de terceiros usados pelo modo Local." | "Modelos e bibliotecas de terceiros usados na transcrição." |

Os textos do motor, de **Idioma**, de **Nomes e termos preferidos**, a oferta **Baixar o Parakeet Ultra (735 MB)** com os estados do v3 e as cinco licenças não foram reescritos aqui: são os do ticket 31, trazidos com a `main` (tickets 31, 32 e 33).

## Capturas

`Timbro --render-settings` numa cópia isolada, em [capturas/claro](capturas/claro) e [capturas/escuro](capturas/escuro), em escala 1:

| Seção | Capturas |
|---|---|
| Geral | `00` a `00e` |
| Ícone | `01-icone-*`, `01b`, `01c` |
| Transcrição | `02` a `02i` (com o motor; `02h` e `02i`, o v3 em uso e o Ultra baixando) |
| Arquivos | `03`, `03b`, `03c` (o exemplo organizado) |
| Organização | `04` a `04i` |
| Integrações | `05` a `05l` |
| Sobre | `06` |
| Janela | `07-janela-padrao`, `07b-janela-minima` |

O vidro da barra lateral não é desenhado fora da tela: o PNG redesenha a mesma lista numa coluna lisa. O material de verdade só se vê num Mac. A janela antiga está em [capturas/antes](capturas/antes).

## Acessibilidade

- A barra é uma lista nativa, rotulada "Seções dos ajustes": as setas trocam de seção, e o VoiceOver lê a linha escolhida como numa lista dos Ajustes do Sistema.
- O título da janela é o nome da seção, e o conteúdo é um grupo com esse nome. Ao trocar, a seção aparece nos três lugares ([despejos por seção](fluxo-com-falsos/acessibilidade)). Nenhum controle sem rótulo.
- Com um cartão de prévia à direita, o VoiceOver lê a coluna do formulário inteira antes do cartão, em vez de intercalar as duas pela altura.
- Tab e Shift-Tab vão da barra ao conteúdo e voltam, também pelas caixas de texto. Com **Navegação por teclado** desligada no macOS, só campos de texto e listas entram no Tab, como em qualquer app; os botões entram com ela ligada. O campo com o teclado ganha uma borda de tinta ([foco-nome.png](fluxo-com-falsos/foco-nome.png), [foco-barra.png](fluxo-com-falsos/foco-barra.png)).
- Cada formato do ícone diz o nome, o valor **Em uso** no que está na tela e "selecionado" no marcado. O motor e **Quem organiza** dizem qual está escolhido. Nenhum estado depende só de cor: há sempre um símbolo ou um texto.
- **Aumentar Contraste** ([capturas](fluxo-com-falsos/contraste)) troca para as cores de alto contraste e contorna campos, cartões e botões. A prévia do ícone continua respeitando **Reduzir Movimento**.

## Verificação

[`verificar-fluxo.sh`](verificar-fluxo.sh) roda numa cópia isolada do app, com a janela fora da tela (`settings offscreen`), sem tirar o foco de quem usa o Mac: barra, teclado, persistência da seção, nomes novos e antigos, preferências, árvore de cada seção, o que saiu, o segmentado, a ordem de leitura, a confirmação da pasta, redimensionamento, foco e contraste. Saída em [fluxo-com-falsos/resultado.txt](fluxo-com-falsos/resultado.txt).

### Roteiros dos tickets anteriores

Rodados depois de trazer a `main` (`8ff55ec`), cada um numa cópia isolada com nomes só desta rodada, com as saídas fora do repositório (a evidência dos outros tickets não mudou). Nos envoltórios, `settings open` vira `settings offscreen`, para a janela não tirar o foco de quem usa o Mac.

| Roteiro | Resultado |
|---|---|
| 18, `verificar-fluxo.sh` e `verificar-inicio-e-tema.sh` | Tudo certo |
| 22, `verificar-fluxo.sh` | Tudo certo |
| 23, `verificar-fluxo.sh` | Tudo certo |
| 25, `verificar-do-zero.sh` | Tudo certo |
| 29, `verificar-fluxo.sh` | Tudo certo |
| 31, `verificar-fluxo.sh` | Tudo certo |
| 19, só as verificações das Configurações (barra, ícone em uso, **Seu nome** e **Idioma** na árvore) | Passam |
| 21, `verificar-fluxo.sh` | **7 reprovações, as mesmas na `main` sem o 35** (abaixo) |
| 24, `verificar-fluxo.sh` | **8 reprovações, as mesmas na `main` sem o 35** (abaixo) |

**21 e 24 não passam inteiros, e já não passavam sem o 35.** Num clone da `main` (`8ff55ec`), compilado e rodado do mesmo jeito, os dois reprovam as mesmas verificações, nas mesmas linhas; no resto, os logs só diferem nos nomes das seções, na árvore de acessibilidade da seção aberta e nos tempos ([roteiros-21-24.txt](roteiros-21-24.txt)). Os resultados guardados desses roteiros são de 02/12, e a causa está em mudanças que entraram depois:

- desde a correção do X (ticket 26, 03/12), fechar o painel guarda a organização que falhou. Os roteiros fecham o painel a cada falha da parte D, os avisos se acumulam, e na parte E **Tentar de novo** e **Entendi** agem no mais antigo (21: 4 verificações; 24: 7);
- desde o ticket 26, as chamadas são repetidas e divididas: servidor ocupado, tempo esgotado e resposta cortada fazem 9, 6 e 9 pedidos, em vez de 3, 1 e 1 (21: 3);
- a parte K do 24 espera 4 capturas do painel, e o `--render-states` desenha 7 desde os tickets 21 e 26 (24: 1).

Este ticket não mudou essas expectativas, que são dos tickets 21, 24 e 26 (seguimento abaixo).

Não rodados: `18/verificar-ponte.sh` (age na ponte instalada de verdade), os `--gastar-*` (gastam o plano ou a API), o roteiro inteiro do 19 (toca o áudio da revisão) e a seção J do 24 (toma o teclado e não passa pelas Configurações).

`make test` e `make lint`: [make-test.txt](make-test.txt) e [make-lint.txt](make-lint.txt).

## Falta (do Kauan)

- **Aprovação visual** das seções, nos dois temas, num Mac de verdade (o vidro da barra lateral não aparece nas capturas).
- Ouvir a janela no **VoiceOver** e percorrer o Tab com a **Navegação por teclado** ligada.

## Seguimentos

- Atualizar `docs/evidencias/21/verificar-fluxo.sh` e `24/verificar-fluxo.sh` para o comportamento atual (acima).
- Duas mensagens do `TimbroKit` ainda dizem "em Arquivos" para o campo **Chave** (`SettingsModel` e `OrganizationGuidance`). A tela troca o trecho por "acima"; o certo é mudar o texto no `TimbroKit`, que este ticket não toca.
- Um interruptor para a transcrição durante a gravação, se for o caso (acima).
- O menu e os textos do app dizem "Configurações"; o macOS diz "Ajustes". Trocar o termo é decisão de glossário.
- As telas de permissão do painel ainda dizem "Abrir Ajustes do Mac" (`NoticeScreen`, fora deste ticket); em Configurações o botão agora é "Abrir Ajustes do Sistema", o nome que o macOS usa.
- As capturas do site (`site/`) ainda mostram as abas antigas.
- Alguns comentários fora de `Settings/` (`AppDelegate`, `ViewVisibility`, `AmplitudeSource`, `FloatingIconView`, `IconDebugRender`) ainda falam em "Aparência".
