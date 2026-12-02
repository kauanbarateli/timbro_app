# Timbro · Planejamento de execução

**Objetivo.** Entregar um app nativo para Mac que grava reuniões a partir de um ícone flutuante, separa as falas e salva uma transcrição Markdown no computador. Uma extensão de navegador usa sinais do Google Meet para ajudar a nomear quem falou. A prioridade de implementação e validação é **Firefox → Google Chrome → Chromium**. Este plano atualiza a ordem de navegadores indicada no guia visual.

**Primeira entrega utilizável.** No Mac de uso diário, gravar uma reunião real do Meet no Firefox, com microfone e áudio remoto separados, revisar os nomes sugeridos e salvar um `.md` local. Repetir o fluxo no WhatsApp usando identificação manual quando necessário. A versão completa inclui os três navegadores, os cinco estilos de ícone e os modos Local, Harness e API.

**Estimativa inicial.** O piloto no Firefox leva **16–23 dias úteis de execução**, com uma pessoa dedicada. O escopo completo leva **25–38 dias úteis**, cerca de **5–8 semanas**, antes de eventuais prazos de revisão de lojas. Reestimar ao fim dos testes de captura, nomes e modelos. O piloto pode ser instalado como build de teste.

[Documentação visual](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/DOCUMENTACAO.md) · [Da reunião ao Markdown](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/visuais/01-da-reuniao-ao-markdown.png) · [Figma](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=30-1264) · [Pesquisa de aplicativos e referências](pesquisa-app-transcricao-reunioes-mac.md)

## 1. Fluxo de uso

1. Abrir o **Timbro.app**. O ícone flutuante aparece e dá acesso às ações de gravação e às configurações. A barra de menus oferece um ponto de acesso quando o flutuante estiver recolhido ou encoberto.
2. Escolher microfone e aplicativo de origem. Conferir os indicadores das duas fontes e revisar permissões do macOS quando necessário. Selecionar **Iniciar gravação**.
3. No Meet, abrir a extensão no navegador e usar **Vincular esta aba**. App e extensão mostram a mesma sessão vinculada. Em uma chamada do WhatsApp no desktop, selecionar o áudio do WhatsApp no próprio Timbro.
4. Na gravação, acompanhar contador, fontes e amplitude. **Pausar**, **Continuar gravação** e **Encerrar** ficam disponíveis nos estados correspondentes. Se uma fonte cair, o painel informa qual deixou de chegar.
5. Ao encerrar, o app processa o áudio, organiza os blocos de fala e salva automaticamente uma transcrição com os nomes conhecidos e os rótulos provisórios. **Revisar falantes** permite ouvir amostras, confirmar nomes e corrigir uma fala isolada. Ao concluir a revisão, o app salva a versão atualizada.
6. O Timbro confirma o caminho salvo e oferece **Ver destino**. Se a pasta estiver indisponível, conserva a sessão e permite escolher outro local sem reprocessar a gravação.

## 2. Arquitetura

| Parte | Responsabilidade |
|---|---|
| App nativo | SwiftUI para configurações e revisão, AppKit para o painel flutuante e integração com janelas e barra de menus. Um coordenador controla os estados e garante uma sessão ativa por vez. |
| Captura | Microfone e som remoto separados. Primeira opção com ScreenCaptureKit. Comparar um Core Audio process tap com captura dedicada do microfone se os testes apontarem vantagem de isolamento ou estabilidade. |
| Processamento | Transcrição com horários e diarização das vozes remotas. Combinar os resultados pela linha do tempo da sessão, associar evidências de nomes e aplicar correções manuais. |
| Extensão WebExtensions | Lê sinais visíveis da aba vinculada do Meet e envia eventos de nome e horário. Um código comum em TypeScript, com empacotamento por navegador. |
| Ponte local | Um executável auxiliar recebe Native Messaging do navegador e se comunica com o app por um canal local restrito ao usuário. |
| Arquivos e integrações | Sessões temporárias recuperáveis, exportação atômica para a pasta escolhida, preferências do app e credenciais no Keychain. Transcrição e formatação externas passam por adaptadores. |

**Base proposta.** Apple Silicon e macOS 15+ para o primeiro recorte, a confirmar contra o SDK, as dependências e os Macs de teste. Começar no Mac atual e testar a versão mínima antes de impor esse requisito na distribuição. Reservar targets distintos no Xcode para o app e a ponte. Manter os builds das extensões, estados de teste e documentação no mesmo repositório. [Captura no macOS](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-in-macos) · [Captura por Core Audio taps](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps)

### 2.1 Gravação nativa

- Gravar os canais de **microfone** e **reunião** em arquivos temporários distintos, com referência de início comum. Usar horários monotônicos para os trechos e registrar pausas, mudanças de dispositivo e lacunas de captura. O tempo de fala no Markdown segue a linha do tempo do áudio gravado.
- Selecionar o aplicativo da chamada. O ScreenCaptureKit filtra o vídeo por janela, mas captura o áudio no nível do aplicativo. Assim, outra aba do Firefox pode entrar no áudio. O vínculo com a aba serve para atribuição de nomes. O protótipo técnico vai testar outra aba tocando áudio, chamada minimizada e troca de fonte. Se houver mistura, informar no seletor e validar o uso de uma instância dedicada à chamada. A captura do sistema inteiro, se oferecida, exige seleção explícita. [Escopo do áudio no ScreenCaptureKit](https://developer.apple.com/videos/play/wwdc2022/10155/)
- Gravar somente áudio por padrão. Imagens de janelas, slides e OCR ficam como extensão futura de produto. Tratar vazamento da saída pelo microfone nos testes com e sem fones. Detectar silêncio, perda de dispositivo, falta de espaço e interrupção em repouso. Se apenas parte da sessão tiver áudio válido, permitir exportar o trecho disponível com indicação de lacuna.
- Escrever por trechos e atualizar o estado da sessão ao longo da captura. Testar reabertura após encerramento inesperado, descarte e tentativa de exportação novamente. Encerrar a escrita e a coleta da extensão assim que a sessão for interrompida ou pausada.

### 2.2 Extensão do Meet e ponte com o Mac

| Navegador | Build e instalação |
|---|---|
| **Firefox · piloto** | Manifest V3 com `background.scripts` e ID Gecko fixo. Registrar host por usuário em `~/Library/Application Support/Mozilla/NativeMessagingHosts/`, com `allowed_extensions`. Carregar temporariamente durante o desenvolvimento e preparar XPI assinado para instalação persistente no Firefox estável. |
| **Google Chrome** | Manifest V3 com `background.service_worker`. Manifesto do host no diretório de Native Messaging do Google Chrome, com `allowed_origins` e ID estável. Usar build de teste no piloto e preparar o canal de distribuição da extensão. |
| **Chromium** | Usar o mesmo build-base do Chrome com o manifesto do host no diretório do Chromium. Validar instalação, ID e reconexão no Chromium real. Registrar compatibilidade testada por versão e distribuição. |

[Background no Manifest V3](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/manifest.json/background) · [Native Messaging no Firefox](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Native_manifests) · [Native Messaging no Chrome e Chromium](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging) · [Assinatura Firefox](https://extensionworkshop.com/documentation/publish/signing-and-distribution-overview/)

1. **Vincular por ação explícita.** A extensão usa acesso restrito à aba do Meet em que a pessoa clicou. O script da página envia eventos pelo processo de segundo plano, que abre o canal com o host nativo. A seleção só vale para a sessão local ativa. Trocar de reunião, fechar a aba ou encerrar a gravação invalida o vínculo. Retomar pede reconexão quando necessário. [Permissão temporária de aba](https://developer.chrome.com/docs/extensions/develop/concepts/activeTab) · [Comunicação com o host no Firefox](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/API/runtime/connectNative)
2. **Ler sinais da interface.** Testar destaque de orador, nome associado à legenda quando exposto e alterações de estado da reunião. Isolar os seletores do Meet em um adaptador, com amostras sintéticas para testes. A documentação do Google confirma o destaque e as legendas, e a disponibilidade de um nome ligado ao momento da fala ainda precisa ser medida no navegador. [Visualização de participantes](https://support.google.com/meet/answer/9292748) · [Legendas instantâneas](https://support.google.com/meet/answer/15077804?hl=pt-BR)
3. **Enviar o mínimo.** Contrato versionado com identificador opaco da sessão, identificador do vínculo, número de sequência, instante observado, tipo do sinal e nome exibido. O app valida formato, sessão e aba, deduplica e descarta eventos de pausas, vínculos encerrados e outras abas. O envio padrão fica restrito a sinais de nome e atividade.
4. **Alinhar os relógios.** Medir o deslocamento entre o relógio da aba e o da gravação no vínculo e na reconexão. Testar tolerância a legendas atrasadas, mudança de orador, falas curtas e compartilhamento de tela. A linha do tempo do áudio continua funcionando quando o navegador suspende o processo, recarrega a aba ou perde a ponte.
5. **Instalar e diagnosticar.** O app detecta os navegadores instalados e orienta o registro do host por usuário. O executável usa caminho absoluto em instalação estável. Verificar restrição por ID de extensão, canal acessível só ao usuário local, atualização e remoção limpa do registro. Na interface, distinguir **App fechado**, **Ponte indisponível**, **Aba vinculada**, **Sem sinal de nomes** e **Desconectado**.

### 2.3 Identificação de quem fala

- **Sua voz.** Aplicar **Você** ou o nome configurado à faixa do microfone pessoal. Em microfone compartilhado ou com eco, permitir corrigir trechos. A pista separada fornece a origem, e a identidade vem da configuração e da revisão.
- **Outras pessoas.** A diarização agrupa vozes na faixa remota como **Participante 1**, **Participante 2** e assim por diante. Cada grupo recebe um rótulo consistente na mesma gravação. Em chamadas individuais, permitir informar o nome da pessoa uma vez.
- **Sugestão no Meet.** Cruzar horários dos sinais visuais com trechos de áudio e exigir evidência consistente em mais de um trecho antes de propor associação. Separar homônimos quando houver pistas distintas e pedir revisão se o sinal for insuficiente. Sinalizar sobreposição ou áudio inaudível quando detectados. A lista de presença ajuda a selecionar um nome, e a atribuição usa os sinais de fala.
- **Revisão.** Exibir grupo, nome atual, sugestão com origem, amostra de áudio e número de falas. Confirmar ou renomear aplica ao grupo. Permitir reatribuir um trecho isolado quando o agrupamento estiver errado. Correções manuais têm prioridade. Enquanto não houver confirmação, a exportação pode manter rótulos provisórios. A identificação vale para aquela sessão, sem criar uma biblioteca de assinaturas de voz.
- **Importação oficial opcional.** Depois da reunião, avaliar a Google Meet REST API para quem conectar a conta e tiver acesso à transcrição nativa. Entradas com ID do participante, texto, início e fim podem reforçar ou corrigir sugestões. Essa etapa fica após o piloto. O Google anunciou o fim da Media API de tempo real em **15/01/2027**. [Entradas da transcrição](https://developers.google.com/workspace/meet/api/reference/rest/v2/conferenceRecords.transcripts.entries) · [Artefatos e permissões](https://developers.google.com/workspace/meet/api/guides/artifacts) · [Notas de versão do Meet](https://developers.google.com/workspace/meet/release-notes)

## 3. Layouts, estados e componentes

Usar a identidade monocromática do Figma como referência. Reaproveitar os assets de marca e o ícone macOS de 1024 px ou `.icns`. Preservar espaçamentos, contraste e geometria dos controles, com recursos nativos de interação quando couber. As pranchas existentes registram **39 telas em 11 imagens**. As superfícies de extensão e revisão de falantes completam o fluxo.

| Superfície | Construção e aceite visual |
|---|---|
| Ícone flutuante e painel rápido | Mesmas ações de iniciar, pausar, retomar, encerrar e abrir Configurações. Manter posição estável quando o painel abre, permitir movimentação e testar múltiplos monitores, Spaces e tela cheia. Informar gravação ativa de forma legível. [Acesso e preparação](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/visuais/02-acesso-e-preparacao.png) |
| Captura e conclusão | Implementar permissões pendentes, pronto, gravando, pausado, processando, gerando Markdown, salvo, falha e recuperação. Mostrar avanço por etapa real e possibilitar saída clara em cada estado. [Gravar e concluir](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/visuais/03-gravar-e-concluir.png) |
| Redondo, Pílula e Quadrado | Reaproveitar a mesma lógica de gravação nas três formas e preservar a onda visual e o nome na pílula. Em **Aparência**, manter prévia e aplicação persistente. [Formas clássicas](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/visuais/04-aparencia-e-formas-classicas.png) |
| Orbe monocromático | Movimento discreto em repouso, resposta à amplitude ao gravar, processamento sem mudar o espaço ocupado, transição breve na conclusão e falha legível. Usar amplitude simulada somente na prévia. [Prévia dos ícones animados](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/visuais/05-icones-animados.png) · [Gravação com Orbe](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/visuais/08-gravacao-com-orbe.png) |
| Símbolo Timbro | Os dois traços do símbolo viram barras de áudio durante a captura. Variar altura conforme amplitude real e manter a silhueta estável. Pausa e processamento usam poses próprias. [Gravação com Timbro](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/visuais/09-gravacao-com-timbro.png) · [Estados e movimento](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/visuais/10-estados-e-movimento.png) |
| Configurações | Preservar **Aparência**, **Arquivos**, **Integrações** e **Instruções**. Adicionar o status da extensão como bloco separado em **Integrações**, com link para instalar, testar e desvincular. Mostrar destino, prévia Markdown, instruções editáveis, modo atual e teste de conexão. [Arquivos e instruções](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/visuais/06-arquivos-e-instrucoes.png) · [Integrações](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/visuais/07-integracoes.png) |
| Popup da extensão e revisão | Desenhar os dois fluxos novos no Figma usando a mesma identidade. Popup com ação de vincular, estado e ajuda. Revisão com lista de falantes, trecho reproduzível, confirmação, renomeação e saída sem revisão. Validar também telas vazias e recuperação. |
| Marca e acessibilidade | Aplicar o ícone do macOS no app e adaptar o símbolo para a barra de ferramentas. Usar foco visível, teclado, rótulos de VoiceOver e estados que façam sentido em repouso. Com **Reduzir Movimento**, usar poses estáticas e feedback textual. [Marca e ícone macOS](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/visuais/11-marca-e-icone-macos.png) |

**Skills na execução.** Usar Impeccable para hierarquia, legibilidade e estados, Taste Skill para consistência e acabamento e **emil-design-eng**, **animate** e **animation-performance** para transições e amplitude. Suspender animações de prévias fora de vista. Durante a gravação, o ícone flutuante continua reagindo à amplitude mesmo com os controles recolhidos. A amplitude deve atualizar o desenho sem recalcular a interface inteira. As skills estão na biblioteca em `/Users/kauanbarateli/Documents/Projeto | Cérebro/Skills`.

## 4. Processamento, armazenamento e integrações

| Modo | Comportamento planejado |
|---|---|
| **Local · padrão** | Carregar os modelos após instalação ou download explícito. Comparar `whisper.cpp` com um candidato Core ML para pt-BR e testar FluidAudio para diarização offline. Medir velocidade, memória, precisão e licença do código e dos pesos antes de escolher. Os modelos e sessões ficam no Mac. |
| **API** | Configurar URL, modelo e chave no Keychain. **Testar conexão** usa uma solicitação técnica sem áudio de reunião. Indicar se a integração está configurada para receber áudio ou apenas o texto. Em falha, permitir tentar novamente ou utilizar o modo Local por escolha explícita. |
| **Harness** | Definir o contrato técnico do conector com nome do ambiente, endereço, autenticação, tipos de dados aceitos, prazo e formato da resposta. Começar pelo envio opcional de texto para padronização. Habilitar envio de áudio apenas se o conector suportar e a pessoa selecionar esse comportamento. |

[Whisper.cpp](https://github.com/ggml-org/whisper.cpp) · [FluidAudio e diarização local](https://github.com/FluidInference/FluidAudio/blob/main/Documentation/Diarization/GettingStarted.md)

- **Instruções.** Salvar orientações para próximas transcrições e congelar a configuração efetiva no início da sessão. No Local, implementar opções claras de idioma, nomes preferidos e formato, além de mostrar quais instruções são aplicáveis ao modo disponível. API e Harness podem usar instruções livres para padronização. Preservar a transcrição bruta para recuperar ou comparar a saída do processamento.
- **Arquivo.** Gerar um Markdown por reunião em UTF-8, com título, data, falas em ordem, tempo de gravação e rótulo de cada falante. Separar os blocos com linhas em branco. Usar gravação atômica e evitar sobrescrever arquivos de outra sessão. Se o arquivo tiver sido editado externamente, exportar a revisão como nova versão. Um resumo ou texto formatado pela IA entra em seção própria.
- **Privacidade e recuperação.** Manter os temporários em área privativa do app. A proposta é limpar o áudio ao concluir ou dispensar a revisão, com opção de apagar imediatamente ou manter o áudio explicitamente. Sessões interrompidas ou à espera de revisão ficam recuperáveis por até sete dias, prazo a confirmar. Credenciais e conteúdo de reunião ficam fora de logs de diagnóstico. Indicar quando a pessoa está gravando e quando o modo escolhido envia dados a um serviço.

Exemplo de Markdown gerado

```md
# Revisão de produto

## Transcrição

**00:02:13 · Kauan** Vamos revisar o protótipo.

**00:02:18 · Bernardo** Envio a primeira versão amanhã.

**00:02:24 · Participante 2** Eu reviso assim que receber.
```

## 5. Backlog, sequência e cronograma

| Fase | Esforço | Trabalho e dependências | Critério de saída |
|---|---:|---|---|
| **0 · Prova técnica** | 3–4 dias | Configurar Xcode, gravar amostras reais no Mac, comparar captação, demonstrar ponte Firefox, verificar sinais do Meet e testar modelos com amostras pt-BR. | Duas faixas válidas, um evento do Firefox recebido pelo app e relatório de isolamento, precisão e custo de processamento. |
| **1 · Gravação e Markdown** | 5–7 dias | App nativo, painel, permissões, fontes, início/pausa/retomada, temporários, processamento local e arquivo configurável. Depende da captura validada na fase 0. | Uma chamada completa vira Markdown, incluindo caso de pasta indisponível e retomada de sessão interrompida. |
| **2 · Falantes e revisão** | 4–6 dias | Diarização, alinhamento, rótulos provisórios, amostras e edição manual. Depende da linha do tempo da fase 1. | Três pessoas aparecem em grupos separados em cenário controlado. Uma renomeação aplica ao grupo certo e chega ao Markdown. |
| **3 · Firefox e sinais do Meet** | 4–6 dias | Popup, vínculo de aba, reconexão, adaptador de sinais, sugestões e fallback. Depende da prova da ponte e do formato de sessão. | **Piloto Firefox.** Uma call real de Meet gera arquivo local com revisão de nomes. O app também funciona sem extensão no WhatsApp. |
| **4 · Layout completo** | 3–5 dias | Cinco estilos, estados de gravação, assets macOS, configurações de arquivo e instruções, animações e acessibilidade. Pode avançar junto à fase 3 depois de estabilizar os estados. | Todos os estilos mantêm os mesmos controles e as configurações persistem após fechar o app. |
| **5 · API e Harness** | 3–5 dias | Credenciais, teste de conexão, contrato de dados, tratamento de falha e uso das instruções. Depende de definir os serviços de teste e o contrato do Harness. | Cada modo mostra seu destino de dados e consegue gerar Markdown em um caso real ou homologado. |
| **6 · Chrome, Chromium e instalação** | 3–5 dias | Portabilidade do background, IDs e registro do host. Assinar e notarizar app e helper para distribuição. Testar instalação limpa, atualização e recuperação em cada navegador. | App instalável e extensão testada nos três navegadores, com instruções de instalação e checklist de entrega. |

**Caminho crítico.** Captura íntegra → processamento e Markdown → diarização → Firefox → associação de nomes em chamada real. Se o Meet não fornecer sinais confiáveis, entregar o fluxo local com revisão manual e manter a sugestão automática em validação. A estimativa prevê que o projeto comece com um repositório novo. Confirmar se existe um checkout de implementação antes de duplicá-lo.

**Distribuição.** Planejar assinatura Developer ID e notarização para o app e seus executáveis auxiliares. Preparar XPI assinado para Firefox estável e testar o caminho suportado para Chrome e para a distribuição de Chromium utilizada. A aprovação das lojas e o acesso às contas de assinatura têm cronograma próprio. [Notarização do macOS](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) · [Distribuição Firefox](https://extensionworkshop.com/documentation/publish/signing-and-distribution-overview/) · [Distribuição Chrome](https://developer.chrome.com/docs/webstore/cws-dashboard-distribution/)

## 6. Matriz de teste e definição de pronto

| Caso | Resultado exigido |
|---|---|
| Meet Firefox com 2 e 4 pessoas | Microfone e som remoto em canais distintos. Nomes sugeridos apenas com evidência e revisão disponível. Registrar resultado com e sem legenda e com apresentação ativa. |
| Meet Chrome e Chromium | Mesmo roteiro do Firefox, incluindo extensão instalada, vínculo, múltiplas abas, recarga e reconexão da ponte. Anotar versões testadas. |
| WhatsApp individual e em grupo | Áudio remoto gravado. É possível nomear a pessoa em uma chamada individual e revisar grupos em uma chamada coletiva. Exportação funciona quando há participantes sem nome. |
| Outra aba com música e chamada minimizada | Confirmar o comportamento observado em cada navegador e separar falha de áudio de falha de nomes. O aplicativo mostra o escopo real da captura antes de gravar. |
| Trechos sobrepostos e nome duplicado | Preservar rótulos provisórios quando a associação for incerta. Corrigir nome de um trecho sem alterar os demais. |
| Pausa, horas longas e perda de dispositivo | Testar reuniões de 15 e 60 minutos, pausas repetidas, headset desconectado, repouso e falha do processo. Confirmar resgate da sessão e arquivos utilizáveis. |
| Registros e exportação | Testar acentos, nomes repetidos, pasta movida, conflito de nome e arquivo editado fora do app. Confirmar que o modo Local, com modelos já instalados, funciona com rede desativada. |
| Segurança da extensão e dos modos remotos | Eventos de outra aba, sessão ou extensão não entram na gravação. Verificar que conexão, erros e diagnósticos não incluem chaves ou conteúdo de reunião. Demonstrar o comportamento quando a pessoa nega a permissão do app ou do navegador. |
| Interface e acessibilidade | Testar teclado, VoiceOver, Reduzir Movimento, tela cheia, dois monitores e estados de foco. Comparar com Figma e gravar evidências com dados fictícios. |

No piloto, medir transcrição em pt-BR contra amostras revisadas, erro de alinhamento, precisão dos nomes sugeridos e cobertura de nomes. Medir separadamente tempo de processamento, memória e tamanho dos temporários. Registrar os resultados por Mac e cenário. Para decidir se as sugestões ficam habilitadas no piloto, adotar como meta inicial pelo menos **95% de acerto entre os trechos que recebem sugestão** em uma amostra conferida de chamadas com câmeras, legendas e layouts variados. A métrica deve vir com o número de trechos avaliados e a cobertura observada. Um arquivo com nomes provisórios é resultado válido quando a evidência for insuficiente.

## 7. Instruções para começar a execução

1. Abrir a documentação visual e a pesquisa. Usar o Xcode completo já localizado em `/Applications/Xcode.app` e registrar o Mac e as versões de Firefox, Chrome e Chromium a testar.
2. Implementar uma prova de **captura em dois canais** e outra de **evento do Meet no Firefox recebido no Mac**. Repetir em chamada com duas pessoas, outra aba reproduzindo áudio e uma pausa. Julgar separadamente o que pode ser capturado e o que pode receber um nome.
3. Registrar os resultados da prova em uma nota com versões, observações e decisões de arquitetura. Usar **grill-me** ou **grill-with-docs** na entrevista de lacunas como retenção, escolha do Harness e versão mínima.
4. Consolidar o backlog das fases e começar pela primeira fatia vertical que entrega um Markdown local. Planejar revisão de acabamento com as skills de design após estabilizar captura e estados.
