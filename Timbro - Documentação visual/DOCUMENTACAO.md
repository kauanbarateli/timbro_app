# Timbro

## Documentação do aplicativo para macOS

O Timbro é um aplicativo de transcrição de reuniões para Mac. Um ícone flutuante abre os controles de captura do microfone e do áudio da reunião. Ao encerrar a sessão, a transcrição é organizada em um arquivo Markdown na pasta escolhida.

Este pacote registra o design aprovado e as interações do protótipo no Figma. Captura, amplitude, testes de conexão e gravação de arquivos são representados por simulações de interface. A extensão do Google Meet e a identificação de falantes entram no escopo de desenvolvimento descrito neste guia.

### Da reunião ao arquivo

| Etapa | Ação e retorno esperado |
|---|---|
| Abrir | Clique no ícone flutuante para abrir os controles rápidos. |
| Preparar | Escolha o microfone e o áudio da reunião. Revise as permissões do macOS quando solicitado. |
| Gravar | Inicie a captura, acompanhe o contador e pause, retome ou encerre a sessão. |
| Processar | Aguarde a preparação da transcrição no modo selecionado. Os fluxos do Orbe e do Timbro mostram também a geração do Markdown. |
| Salvar | Confira o nome do arquivo e use **Ver destino** para abrir a pasta de saída. |

### Como consultar a entrega

- As 11 imagens em [visuais/](visuais/) apresentam as 39 telas, os estados dos ícones e as aplicações da marca.
- Os arquivos em [assets/](assets/) incluem a marca para fundos claros e escuros e o ícone do macOS.
- O capítulo **Extensão do Google Meet** descreve como a extensão e o app vão identificar os falantes.
- O [PDF completo](timbro-documentacao-visual.pdf) traz este guia e as pranchas visuais. O [índice de referências](referencias/REFERENCIAS.md) reúne o Figma e as fontes externas.
- [Abrir a documentação no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-1264) · [Experimentar o fluxo de gravação](https://www.figma.com/proto/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-93&starting-point-node-id=6%3A93&scaling=contain).

## Captura, permissões e saída

Abra o ícone para mostrar o painel **Gravar reunião**. Os controles de microfone e áudio da reunião são independentes. A tela de **Permissão de áudio** oferece **Revisar permissões** para retomar a preparação da captura.

| Estado da interface | Comportamento no protótipo |
|---|---|
| Recolhido | O ícone permanece sobre a janela e abre os controles ao clique. |
| Controles rápidos | Escolha as fontes, inicie a captura ou abra Configurações. |
| Gravando | O painel mostra o estado, o tempo e as fontes ativas. **Pausar** e **Encerrar gravação** ficam disponíveis. |
| Pausado | O tempo permanece visível. **Continuar gravação** retoma a sessão. O usuário também pode encerrar. |
| Processando | O painel mostra o avanço da preparação. As variantes Orbe e Timbro incluem a etapa **Gerando Markdown**. |
| Arquivo salvo | A confirmação exibe o nome, a pasta e a ação **Ver destino**. Fechar recolhe os controles. |

### Arquivo Markdown

A saída prevista é uma transcrição por gravação, em .md. O exemplo do Figma é **Revisão de produto.md**, salvo em **Documentos / Reuniões**. As prévias mostram um título de reunião, a seção **Transcrição** e falas com marcas de tempo. A aba **Instruções** orienta a formatação. O planejamento prevê incluir o nome confirmado ou um rótulo de participante em cada fala.

- [Acesso e preparação](visuais/02-acesso-e-preparacao.png).
- [Gravar e concluir](visuais/03-gravar-e-concluir.png).
- [Fluxo com Orbe](visuais/08-gravacao-com-orbe.png) · [Fluxo com Timbro](visuais/09-gravacao-com-timbro.png).

## Extensão do Google Meet

**Escopo de desenvolvimento.** A extensão complementa o app do macOS durante reuniões no Meet. O primeiro navegador proposto é o Chrome. Os sinais disponíveis na página e sua precisão precisam ser testados. As pranchas atuais mostram o protótipo de gravação, e a interface da extensão e da revisão de falantes ainda precisa ser desenhada.

### Como a extensão e o app trabalham juntos

| Etapa | Comportamento previsto |
|---|---|
| Vincular uma aba | Ao iniciar a gravação no Timbro, o usuário vincula a aba do Meet. A extensão indica que está conectada à sessão atual. Se houver mais de uma reunião aberta, o usuário escolhe a aba. |
| Capturar o áudio | O app grava o microfone e a saída da reunião em faixas separadas. No uso individual, a faixa do microfone recebe o nome configurado. A diarização agrupa as demais falas por voz na mesma sessão. |
| Observar quem fala | A extensão lê sinais da interface, como o indicador de orador ativo ou o nome da legenda quando exibido. Registra o nome de exibição, a origem do sinal e o horário aproximado enquanto a captura estiver ativa. |
| Enviar ao app | A extensão se comunica com o Timbro por uma ponte local. **Native Messaging** é a opção proposta para o Chrome. O host nativo autoriza o ID da extensão e aceita eventos da aba e da sessão vinculadas. |
| Cruzar áudio e sinais | O app alinha os eventos à linha do tempo da gravação, considerando o atraso das legendas, pausas e retomadas. Sinais coerentes em vários trechos sustentam sugestões de nomes. Em caso de conflito ou baixa confiança, o rótulo provisório permanece. |

### Permissões e dados

Limitar o acesso da extensão ao Meet e mostrar quando ela está ativa. A integração envia ao Mac apenas os metadados necessários para sugerir nomes. A captura de áudio fica no app. Pausar, encerrar ou desvincular a aba deve suspender a coleta de eventos. A transcrição segue o modo configurado em **Integrações**.

### Referências de implementação

- [Sinais de atividade no Meet](https://support.google.com/meet/answer/9292748) · [Legendas instantâneas](https://support.google.com/meet/answer/15077804?hl=pt-BR).
- [Scripts de conteúdo no Chrome](https://developer.chrome.com/docs/extensions/develop/concepts/content-scripts) · [Comunicação com o host nativo](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging) · [Captura no macOS](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-in-macos).

## Revisão de falantes e exportação

Após processar a gravação, o Timbro oferece uma revisão rápida das vozes. A pessoa pode ouvir um trecho de cada grupo, confirmar uma sugestão ou atribuir um nome. A confirmação atualiza o grupo naquela gravação. Se o grupo misturar pessoas, é possível corrigir uma fala específica. Trechos ambíguos podem ser salvos com o rótulo **Participante 2**, por exemplo.

### Identificação pelo Meet após a reunião

Como complemento opcional, se a transcrição nativa do Meet estiver ativa e a conta conectada tiver acesso, o app pode consultar sua API oficial. As entradas incluem texto, início, fim e ID do participante. O app pode usar essas entradas para confirmar os nomes de exibição nos trechos correspondentes, preservando as correções feitas na revisão manual. [Transcrições no Meet](https://support.google.com/meet/answer/12849897?hl=pt-BR) · [Entradas da transcrição](https://developers.google.com/workspace/meet/api/reference/rest/v2/conferenceRecords.transcripts.entries) · [Participantes](https://developers.google.com/workspace/meet/api/reference/rest/v2/conferenceRecords.participants).

### Exemplo no arquivo Markdown

- **00:02:13 · Kauan** - Vamos revisar o protótipo.
- **00:02:18 · Bernardo** - Envio a primeira versão amanhã.
- **00:02:24 · Participante 2** - Eu reviso assim que receber.

### Critérios de aceite

- Em um Meet com pelo menos três pessoas, a gravação separa falas por horário e sugere nomes quando os sinais coincidem. Uma troca de orador, legendas desligadas, uma tela compartilhada ou falas simultâneas podem reduzir a confiança. O arquivo mantém rótulos provisórios nos trechos sem evidência suficiente.
- O Timbro descarta eventos recebidos durante a pausa ou vindos de uma aba desvinculada. Se a extensão estiver indisponível ou se desconectar, o app continua a transcrição com separação de vozes e revisão manual.
- No WhatsApp individual, é possível nomear a pessoa do outro lado uma vez. Em chamadas em grupo, o fluxo usa a diarização e a revisão. A exportação funciona mesmo com participantes sem nome confirmado.

## Configurações

O painel tem quatro abas. **Aparência** mostra o ícone sobre uma reunião. **Arquivos** mostra um exemplo de Markdown. **Integrações** explica o destino do áudio de cada modo. **Instruções** mostra um exemplo de saída.

| Aba | Controles e retorno visual |
|---|---|
| Aparência | Selecione **Redondo**, **Pílula**, **Quadrado**, **Orbe** ou **Timbro**. Nos ícones animados, use **Simular gravação** e **Ver repouso**. **Usar este formato** aplica a escolha no fluxo do protótipo. |
| Arquivos | **Escolher pasta** muda a pasta de destino. O painel exibe o caminho selecionado e a confirmação da alteração. O formato exibido é Markdown. |
| Integrações | Selecione **Local**, **Harness** ou **API**. Os modos externos têm **Testar conexão** e uma confirmação de conexão verificada. |
| Instruções | Edite o texto, escolha se as orientações valem para as próximas transcrições e clique em **Salvar instruções**. O painel confirma o salvamento. |

### Modos de transcrição

| Modo | Dados e comportamento representado |
|---|---|
| Local | O áudio é capturado e a transcrição é processada no Mac. O arquivo é salvo na pasta escolhida. |
| Harness | Informe o nome do ambiente e o endereço do conector. O painel apresenta o ambiente que vai processar a transcrição e como as orientações acompanham o fluxo. |
| API | Informe **URL da API**, **Modelo** e **Chave de API**. O painel informa que o áudio pode ser enviado ao provedor configurado. A tela de conexão verificada apresenta a chave mascarada. |

O texto de exemplo pede português do Brasil, preservação de nomes e termos da reunião, separação de falas, marcação de trechos inaudíveis e saída em Markdown.

- [Abrir Configurações no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-110).
- [Arquivos e instruções](visuais/06-arquivos-e-instrucoes.png) · [Integrações](visuais/07-integracoes.png).

## Ícones flutuantes e movimento

**Redondo**, **Pílula** e **Quadrado** usam a onda sonora como elemento visual. A pílula inclui o nome Timbro. **Orbe** e **Timbro** têm prévias de repouso e gravação na aba Aparência.

| Ícone | Estados representados |
|---|---|
| Timbro | Repouso, gravação com amplitude baixa, média e alta, pausa, processamento e conclusão. |
| Orbe | Repouso, gravando, processando, gerando texto, concluído e falha. Na falha, uma marca de atenção diferencia o estado. |

### Barras de áudio do Timbro

Durante a captura, os dois traços do balão variam de altura sem alterar a posição do ícone. O protótipo passa por três amplitudes simuladas. Pausa e processamento têm poses estáticas, e os controles em texto continuam indicando a etapa. Para a implementação, a amplitude deve acompanhar o áudio da captura.

### Comportamento com Reduzir Movimento

Quando essa opção do macOS estiver ativa, use uma pose fixa por estado e mantenha a indicação em texto. O protótipo usa áudio simulado na prévia.

- [Experimentar o símbolo Timbro](https://www.figma.com/proto/52ZvISM4GuvRRkJgDq8dmb/?node-id=25-1134&starting-point-node-id=25%3A1134&scaling=contain).
- [Experimentar o Orbe](https://www.figma.com/proto/52ZvISM4GuvRRkJgDq8dmb/?node-id=22-3017&starting-point-node-id=22%3A3017&scaling=contain).
- [Formas clássicas](visuais/04-aparencia-e-formas-classicas.png) · [Ícones animados](visuais/05-icones-animados.png) · [Estados e movimento](visuais/10-estados-e-movimento.png).

## Marca e ícone do macOS

A marca combina um balão de fala com dois traços inclinados, usados como barras de áudio no ícone flutuante. A assinatura horizontal acrescenta o nome Timbro. As versões para fundos claros e escuros mantêm a mesma geometria.

O ícone de aplicativo usa o símbolo branco sobre uma base grafite. O mestre tem 1024 × 1024 px. A prancha mostra o ícone em fundos claros e escuros e em amostras de 16, 32 e 64 px.

| Arquivo | Uso |
|---|---|
| [timbro-logo-claro.svg](assets/marca/timbro-logo-claro.svg) | Assinatura horizontal para fundos claros. |
| [timbro-logo-escuro.svg](assets/marca/timbro-logo-escuro.svg) | Assinatura horizontal para fundos escuros. |
| [timbro-icone-claro.svg](assets/marca/timbro-icone-claro.svg) | Símbolo isolado para fundos claros. |
| [timbro-icone-escuro.svg](assets/marca/timbro-icone-escuro.svg) | Símbolo isolado para fundos escuros. |
| [timbro-marca.png](assets/marca/timbro-marca.png) | Prévia da marca e de suas aplicações. |
| [timbro-macos-1024.png](assets/macos/timbro-macos-1024.png) | Mestre raster do ícone em 1024 × 1024 px. |
| [Timbro.icns](assets/macos/Timbro.icns) | Ícone macOS para uso em pipeline que consome ICNS. |

- [Prancha de marca no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=20-458).
- [Mestre editável do ícone de aplicativo](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=26-1233).
- [Marca e ícone para macOS](visuais/11-marca-e-icone-macos.png).

## Índice das pranchas

As imagens da pasta **visuais** são exportações das pranchas do Figma. O apêndice visual do PDF contém as mesmas 11 pranchas e mantém os links para as telas de origem.

| Prancha PNG | Conteúdo | Figma |
|---|---|---|
| [01 · Da reunião ao Markdown](visuais/01-da-reuniao-ao-markdown.png) | Caminho principal e índice. | [Abrir](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-1265) |
| [02 · Acesso e preparação](visuais/02-acesso-e-preparacao.png) | Ícones recolhidos, controles e permissão. | [Abrir](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-1301) |
| [03 · Gravar e concluir](visuais/03-gravar-e-concluir.png) | Captura, pausa, processamento e arquivo. | [Abrir](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-1355) |
| [04 · Aparência e formas clássicas](visuais/04-aparencia-e-formas-classicas.png) | Redondo, Pílula e Quadrado. | [Abrir](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-1424) |
| [05 · Ícones animados](visuais/05-icones-animados.png) | Orbe e Timbro em repouso e em gravação. | [Abrir](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-1608) |
| [06 · Arquivos e instruções](visuais/06-arquivos-e-instrucoes.png) | Destino Markdown e orientações da IA. | [Abrir](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-1869) |
| [07 · Integrações](visuais/07-integracoes.png) | Local, Harness, API e testes de conexão. | [Abrir](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-2082) |
| [08 · Gravação com Orbe](visuais/08-gravacao-com-orbe.png) | Fluxo do ícone ao arquivo .md. | [Abrir](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-2344) |
| [09 · Gravação com Timbro](visuais/09-gravacao-com-timbro.png) | Fluxo com o balão e barras de áudio. | [Abrir](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-2453) |
| [10 · Estados e movimento](visuais/10-estados-e-movimento.png) | Estados de Orbe e Timbro e movimento reduzido. | [Abrir](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-2569) |
| [11 · Marca e ícone para macOS](visuais/11-marca-e-icone-macos.png) | Assinatura, símbolo e ícone no Dock. | [Abrir](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-2648) |

## Catálogo de telas

### Captura padrão

| Tela | Origem |
| --- | --- |
| Ícone recolhido | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-93) |
| Controles rápidos | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-95) |
| Permissão de áudio | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-109) |
| Ícone aplicado · Pílula | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-105) |
| Ícone aplicado · Quadrado | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-107) |
| Gravação em andamento | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-97) |
| Gravação pausada | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-99) |
| Preparando Markdown | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-101) |
| Arquivo salvo | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-103) |

### Aparência

| Tela | Origem |
| --- | --- |
| Redondo | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-114) |
| Pílula | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-116) |
| Quadrado | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-118) |
| Orbe · Repouso | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=22-3017) |
| Orbe · Prévia de gravação | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=22-3070) |
| Timbro · Repouso | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=25-1134) |
| Timbro · Prévia de gravação | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=25-1193) |

## Catálogo de telas · Continuação

### Arquivos, integrações e instruções

| Tela | Origem |
| --- | --- |
| Arquivos · Pasta de destino | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-120) |
| Arquivos · Pasta atualizada | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-122) |
| Integrações · Local | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-124) |
| Integrações · Harness | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-126) |
| Harness · Conexão verificada | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-128) |
| Integrações · API | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-130) |
| API · Conexão verificada | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-132) |
| Instruções · Edição | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-134) |
| Instruções · Alterações salvas | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-136) |

### Fluxos animados

| Etapa | Orbe | Timbro |
| --- | --- | --- |
| Ícone recolhido | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=22-2903) | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=25-1031) |
| Controles rápidos | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=22-2907) | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=25-1036) |
| Gravação | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=22-2919) | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=25-1049) |
| Pausa | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=22-2937) | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=25-1068) |
| Processamento | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=22-2950) | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=25-1082) |
| Geração do Markdown | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=22-2961) | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=25-1094) |
| Arquivo salvo | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=22-2972) | [Abrir no Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=25-1106) |

## Referências do Timbro

### Projeto e protótipos no Figma

- A documentação aprovada, com as pranchas e os links para cada tela. [Documentação visual](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-1264).
- A captura padrão, da abertura do botão flutuante à pasta de saída. [Protótipo de gravação](https://www.figma.com/proto/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-93&starting-point-node-id=6%3A93&scaling=contain).
- O painel com Aparência, Arquivos, Integrações e Instruções. [Configurações](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-110).
- As duas opções animadas e suas prévias de captura. [Protótipo do Orbe](https://www.figma.com/proto/52ZvISM4GuvRRkJgDq8dmb/?node-id=22-3017&starting-point-node-id=22%3A3017&scaling=contain) · [Protótipo do Timbro](https://www.figma.com/proto/52ZvISM4GuvRRkJgDq8dmb/?node-id=25-1134&starting-point-node-id=25%3A1134&scaling=contain).
- A assinatura, o símbolo responsivo à passagem do cursor e a matriz de ícone de 1024 px. [Marca interativa](https://www.figma.com/proto/52ZvISM4GuvRRkJgDq8dmb/?node-id=20-458&starting-point-node-id=20%3A458&scaling=contain) · [Ícone do macOS](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=26-1230).

### Referências visuais e de interação

- **FitFolio** foi a referência de direção para a identidade solicitada. [FitFolio](https://www.fitfolio.com.br/app/download).
- **Eye Tracker** inspirou os dois traços expressivos do símbolo Timbro. [Bencho · Eye Tracker](https://bencho.dev/blocks/eye-tracker).
- **Siri Orb** serviu de referência para o orbe reativo, a prévia com amplitude simulada e os estados de movimento. [SmoothUI · Siri Orb](https://smoothui.dev/docs/components/siri-orb).

### Design e plataforma

- Hierarquia visual, consistência e acabamento de interface. [Impeccable](https://github.com/pbakaus/impeccable) · [Taste Skill](https://github.com/Leonxlnx/taste-skill) · [Skills de Emil Kowalski](https://github.com/emilkowalski/skills).
- Orientações da Apple para ícones de aplicativo e fluxo de ícones em camadas no Xcode. [App icons · Apple Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/app-icons/) · [Icon Composer · Apple Developer](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer).

### Google Meet e identificação de falantes

- Captura separada do áudio e do microfone no macOS. [ScreenCaptureKit · Apple](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-in-macos).
- Sinais disponíveis na interface da reunião. [Exibição de participantes e orador ativo](https://support.google.com/meet/answer/9292748) · [Legendas instantâneas](https://support.google.com/meet/answer/15077804?hl=pt-BR).
- Leitura da aba e comunicação local com o Timbro. [Scripts de conteúdo](https://developer.chrome.com/docs/extensions/develop/concepts/content-scripts) · [Native Messaging](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging).
- Requisitos e metadados da transcrição gerada pelo Meet. [Disponibilidade das transcrições](https://support.google.com/meet/answer/12849897?hl=pt-BR) · [Artefatos de reunião](https://developers.google.com/workspace/meet/api/guides/artifacts) · [Entradas da transcrição](https://developers.google.com/workspace/meet/api/reference/rest/v2/conferenceRecords.transcripts.entries) · [Participantes](https://developers.google.com/workspace/meet/api/reference/rest/v2/conferenceRecords.participants).

## Pranchas visuais

### 01 · Da reunião ao Markdown

![Da reunião ao Markdown](visuais/01-da-reuniao-ao-markdown.png)

### 02 · Acesso e preparação

![Acesso e preparação](visuais/02-acesso-e-preparacao.png)

### 03 · Gravar e concluir

![Gravar e concluir](visuais/03-gravar-e-concluir.png)

### 04 · Aparência e formas clássicas

![Aparência e formas clássicas](visuais/04-aparencia-e-formas-classicas.png)

### 05 · Ícones animados

![Ícones animados](visuais/05-icones-animados.png)

### 06 · Arquivos e instruções da IA

![Arquivos e instruções da IA](visuais/06-arquivos-e-instrucoes.png)

### 07 · Integrações

![Integrações](visuais/07-integracoes.png)

### 08 · Gravação com o Orbe

![Gravação com o Orbe](visuais/08-gravacao-com-orbe.png)

### 09 · Gravação com o símbolo Timbro

![Gravação com o símbolo Timbro](visuais/09-gravacao-com-timbro.png)

### 10 · Estados e movimento

![Estados e movimento](visuais/10-estados-e-movimento.png)

### 11 · Marca e ícone para macOS

![Marca e ícone para macOS](visuais/11-marca-e-icone-macos.png)
