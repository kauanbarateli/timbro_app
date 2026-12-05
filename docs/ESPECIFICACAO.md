# Timbro · Especificação técnica do piloto

**Versão 0.8 · 02/12/2026 · Q1 a Q4 decididas. Vínculo automático do Meet quando a gravação começa com o Firefox como origem (D8). Integrados: captura em duas faixas, pausa e quedas, recuperação e versões, separação de vozes, revisão, ponte, sinais de nome, sugestão de nomes, instalação, ícones e Configurações (tickets 06 a 11, 13 a 15, 17 e 18), teclado, VoiceOver e monitores (ticket 19, sem a verificação no Mac de verdade) e o Parakeet como segundo motor de transcrição (ticket 23, com a Apple como padrão).** Fontes: [plano de execução](../TIMBRO-PLANEJAMENTO-DE-EXECUCAO.md), [documentação visual](../Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/DOCUMENTACAO.md) e [pesquisa de referências](../pesquisa-app-transcricao-reunioes-mac.md). Termos em [CONTEXT.md](../CONTEXT.md).

Marcações: **[prova]** depende das [provas técnicas](PROVAS.md). **[Q1]** a **[Q4]** apontam decisões tomadas em 01/12/2026, registradas na seção 18 e no registro de decisões.

## 1. Problema

Em reuniões no Meet e no WhatsApp, Kauan quer um registro escrito de quem falou o quê, salvo em Markdown no próprio Mac. O áudio fica no computador (a transcrição na nuvem é opcional e vem desligada, ticket 34) e nenhum bot entra na chamada. As ferramentas da pesquisa cobrem partes disso, como controle flutuante, duas faixas e `.md` automático. Nenhuma junta o ícone flutuante, os nomes vindos do Meet e a revisão rápida.

## 2. Solução

Um app para macOS com um ícone flutuante. Um clique abre os controles, e **Iniciar gravação** grava o microfone e o áudio do app da chamada em faixas separadas. Ao encerrar, o app transcreve no Mac, separa as vozes remotas em grupos e salva o `.md` na pasta escolhida.

No Meet pelo Firefox, uma extensão vinculada à aba observa quem está falando e envia nomes ao app, que sugere o nome de cada grupo de voz. A revisão permite ouvir um trecho, confirmar ou trocar nomes e corrigir uma fala. Sem extensão, como no WhatsApp ou num Meet sem vínculo, o fluxo funciona com rótulos **Participante N** e revisão manual.

### Recorte do piloto

| Entra no piloto | Fica para depois |
|---|---|
| Meet no Firefox com extensão. WhatsApp desktop sem extensão. | Chrome e Chromium (ticket 20, adiantado em 02/12). |
| Modo **Local**. | **API** e **Harness** (tickets 21 e 22). |
| Ícone **Redondo** com todos os estados de sessão. | Pílula, Quadrado, Orbe e Timbro com amplitude real (ticket 17). |
| Configurações › Arquivos e o bloco da extensão em Integrações. | Instruções completas e modos externos (ticket 18). |
| Build pessoal com assinatura estável e XPI não listado. | Developer ID, notarização e lojas. |
| — | Transcrição oficial do Meet, OCR da tela, biblioteca de vozes entre sessões, transcrição ao vivo na tela. (O texto passou a ser feito durante a gravação, sem aparecer na tela, no ticket 28.) |

## 3. Histórias de uso

1. Como pessoa em reunião, quero um ícone flutuante sobre todas as janelas, inclusive em tela cheia e em outros Spaces, para iniciar a gravação sem procurar o app.
2. Como pessoa em reunião, quero mover o ícone e encontrá-lo na mesma posição quando o app reabrir.
3. Como pessoa em reunião, quero um item na barra de menus com as mesmas ações, para quando o ícone estiver encoberto.
4. Como pessoa em reunião, quero escolher o microfone e o app de origem antes de gravar, para gravar a chamada certa.
5. Como pessoa em reunião, quero ver o escopo real da captura antes de gravar, como "todo o áudio do Firefox" ou "só a aba do Meet", para não gravar outra aba sem saber. **[prova] [Q1]**
6. Como pessoa em reunião, quero saber qual permissão falta, abrir os Ajustes por um atalho e voltar com **Tentar novamente**.
7. Como pessoa em reunião, quero ver contador, fontes ativas e amplitude enquanto gravo.
8. Como pessoa em reunião, quero pausar e continuar, com o tempo do arquivo descontando a pausa.
9. Como pessoa em reunião, quero ser avisado quando uma fonte parar de chegar, sem perder o que já foi gravado.
10. Como pessoa em reunião, quero ver o avanço real ao encerrar: transcrevendo, separando vozes, sugerindo nomes e gerando Markdown.
11. Como pessoa em reunião, quero que o `.md` seja salvo automaticamente na pasta escolhida, com título, data, duração e falas com tempo e falante.
12. Como pessoa em reunião, quero que a minha voz apareça como **Você** ou com o nome que configurei.
13. Como pessoa em reunião, quero que cada voz remota tenha um rótulo estável na mesma gravação.
14. Como pessoa numa chamada individual, quero informar o nome da outra pessoa uma vez e ele valer para a chamada toda.
15. Como pessoa em reunião, quero abrir a pasta do arquivo com **Ver destino**.
16. Como pessoa em reunião, quero escolher outra pasta quando a escolhida estiver indisponível, sem reprocessar a gravação.
17. Como pessoa em reunião, quero, depois de uma queda do app ou do Mac, escolher entre processar o que foi gravado e descartar.
18. Como pessoa no Meet, quero que iniciar a gravação com o Firefox como origem vincule sozinho a aba da reunião, e ver no app e na extensão que os dois estão ligados à mesma gravação. Quando não houver como decidir a aba, ou com o automático desligado, clico em **Vincular esta aba**.
19. Como pessoa no Meet, quero que a extensão diga por que não consegue vincular: app fechado, ponte não instalada ou nenhuma gravação ativa.
20. Como pessoa no Meet, quero que recarregar a aba mantenha o vínculo enquanto a gravação estiver ativa.
21. Como pessoa no Meet, quero que pausar ou encerrar a gravação suspenda a coleta de sinais.
22. Como pessoa no Meet, quero que apenas a aba vinculada envie sinais.
23. Como pessoa em reunião, quero sugestões de nome apenas quando houver evidência em mais de uma fala, com **Participante N** nos casos incertos. **[Q2]**
24. Como pessoa revisando, quero ver cada grupo com nome atual, sugestão e origem, número de falas e um trecho para ouvir.
25. Como pessoa revisando, quero confirmar ou renomear um grupo e ver a mudança em todas as falas dele.
26. Como pessoa revisando, quero mover uma fala isolada para outro falante quando o agrupamento errar.
27. Como pessoa revisando, quero escolher o nome na lista de participantes do Meet ao renomear.
28. Como pessoa revisando, quero sair sem revisar e manter o arquivo com rótulos provisórios.
29. Como pessoa revisando, quero que a revisão preserve as edições que fiz no arquivo por fora, salvando uma nova versão.
30. Como pessoa preocupada com privacidade, quero que no modo Local nada saia do Mac depois que o modelo estiver baixado, inclusive com a rede desligada.
31. Como pessoa preocupada com privacidade, quero que o áudio temporário seja apagado ao concluir, salvo quando eu pedir para manter. **[Q4]**
32. Como pessoa que usa teclado e VoiceOver, quero operar painel e revisão sem mouse e ouvir o estado atual. Com **Reduzir Movimento**, quero poses estáticas e texto.
33. Como pessoa usuária, quero instalar app e extensão uma vez e ver os dois funcionando depois de reiniciar o Firefox e o Mac.
34. Como pessoa revisando um texto que saiu ruim, quero **Transcrever de novo…** com outro motor enquanto o áudio ainda está no Mac, sem perder os nomes que dei. [ticket 43]

## 4. Arquitetura

Quatro partes no mesmo repositório:

- **App macOS.** SwiftUI para painéis, configurações e revisão. AppKit para o `NSPanel` flutuante, a barra de menus e as janelas.
- **TimbroKit.** Pacote Swift com o núcleo testável sem interface: sessão, captura, processamento, atribuição, exportação e protocolo da ponte.
- **timbro-bridge.** Executável auxiliar embutido no app, aberto pelo navegador (Firefox, Chrome ou Chromium) via Native Messaging.
- **Extensão.** WebExtension em TypeScript, Firefox primeiro; Chrome e Chromium no ticket 20. Um código comum e um manifesto por navegador.

```text
Firefox
  aba do Meet ─ script de conteúdo (Adaptador do Meet)
        │ mensagens da extensão
  background (Vínculo da extensão) ─ Native Messaging (stdio) ─ timbro-bridge ─ socket Unix ─┐
                                                                                           │
App ─ Interface ⇄ Sessão ⇄ Captura · Vínculo · Processamento (Transcrição, Diarização, Atribuição) · Exportação
```

### 4.1 Módulos e interfaces

Cada módulo esconde sua complexidade atrás de uma interface pequena. As interfaces abaixo são o contrato entre tickets.

| Módulo | Responsabilidade | Interface | Falhas que expõe | O que o teste observa |
|---|---|---|---|---|
| **Sessão** | Único dono do estado. Garante uma sessão ativa, liga captura, vínculo, processamento e exportação e persiste o manifesto a cada transição. | `start(source:microphone:)`, `pause()`, `resume()`, `stop()`, `discard()`, `recover(id)`, `state` e `amplitude` observáveis. | Permissão negada, fonte caiu, disco cheio, processo encerrado. | Sequência de estados, manifesto, arquivos da sessão e Markdown final. |
| **Captura** | Grava as duas faixas com horário de host comum. Emite amplitude, quedas e trocas de dispositivo. | Protocolo `AudioSource`: `start(sink:clock:)`, `pause()`, `resume()`, `stop()` e eventos. Cada `AudioChunk` carrega o horário de host do primeiro quadro, e o `TrackPlacer` posiciona as duas faixas pela mesma régua. Implementações: microfone, tap de processo e ScreenCaptureKit, conforme a prova. Falsa: lê um arquivo. | Dispositivo sumiu, permissão, origem fechou. | Faixas alinhadas na linha do tempo, lacunas registradas. |
| **Linha do tempo** | Converte horário de host e relógio de parede em tempo de gravação, descontando pausas. | Tipo de valor puro. | Nenhuma. | Conversões em testes de tabela. |
| **Transcrição** | Faixa para trechos com tempo. | Protocolo `Transcriber`: `transcribe(track:language:vocabulary:) async throws -> [Segment]`. | Modelo ausente, idioma sem suporte. | Trechos retornados. |
| **Transcrição na nuvem** (ticket 34) | As duas faixas para um serviço, opcional. | Protocolo `CloudTranscriber`: `upload(_:)`, `submit(_:job:)`, `status(of:)`, `delete(_:)` e `checkAccess()`. Devolve `CloudTranscript`: trechos e, na faixa com separação, turnos. Implementação: `AssemblyAI`, por HTTP direto. Falsa: um `URLProtocol` sem rede. `CloudRun` compacta, envia, pede, consulta, anota e apaga. | Chave, limite, saldo, rede, prazo, resposta ruim, pedido recusado. | Pedidos ao serviço, registro na pasta, Markdown e aviso. |
| **Diarização** | Faixa remota para turnos por grupo de voz. | Protocolo `Diarizer`: `diarize(track:) async throws -> [VoiceTurn]`. Durante a gravação (ticket 33), `WindowDiarizer`: `diarize(window:) async throws -> WindowVoices`, os turnos e a impressão de cada voz de um pedaço; o `LiveDiarizer` corta a faixa em janelas e o `VoiceLinker`, puro, as liga. Implementação: FluidAudio 0.18.5, offline, nas duas. Falsa: devolve turnos combinados. | Modelo ausente, falha do motor. | Turnos retornados. |
| **Atribuição** | Junta trechos das duas faixas, turnos e sinais e produz o Documento da sessão com rótulos e sugestões. | Função pura `attribute(segments:turns:signals:timeline:rules:) -> SessionDocument`. | Nenhuma. | Documento produzido. |
| **Revisão** | Operações sobre o Documento da sessão. | `confirm(group)`, `rename(group:to:)`, `reassign(utterance:to:)`. Cada uma retorna um novo documento. | Nenhuma. | Documento antes e depois. |
| **Exportação** | Documento para Markdown e gravação no disco. | `render(_:) -> String` (pura) e `export(_:to:) -> ExportResult`. | Pasta indisponível, sem permissão, arquivo editado por fora. | Texto e arquivo no disco. |
| **Vínculo (app)** | Aceita ou recusa o vínculo, valida e guarda sinais e avisa a extensão sobre pausa e fim. | `handle(message) -> [reply]` e estado do vínculo. | Mensagem inválida, sessão errada. | Respostas e sinais aceitos. |
| **Servidor da ponte** | Socket Unix local restrito ao usuário. | Interno ao app. | Socket ocupado. | Conexão de outro usuário recusada. |
| **timbro-bridge** | Repassa quadros entre stdin/stdout e o socket. | Executável sem estado. | App fechado. | `bridge.error` com `app_closed`. |
| **Adaptador do Meet** | Lê o DOM da aba e emite sinais. Todos os seletores do Meet ficam aqui. | `observe(document, onSignal) -> stop`. | Seletor quebrado, que vira **Sem sinal de nomes**. | Sinais emitidos a partir de fixtures de DOM. |
| **Vínculo da extensão** | Máquina de estados do vínculo, porta nativa, sequência e reconexão. | Mensagens entre popup, background e script de conteúdo. | Ponte indisponível, app fechado. | Estados e mensagens enviadas. |
| **Interface** | Painel flutuante, barra de menus, painéis por estado, Configurações e Revisão. | Observa a Sessão. | Nenhuma. | Capturas de tela aprovadas. |

### 4.2 Documento da sessão

O formato abaixo concentra as decisões de rótulo, sugestão e correção. O Markdown e a revisão leem só dele.

```swift
struct SessionDocument {
  var sessionID: UUID
  var title: String
  var startedAt: Date
  var duration: TimeInterval           // linha do tempo, sem pausas
  var sourceLabel: String              // "Google Meet · Firefox", "WhatsApp"
  var speakers: [Speaker]
  var utterances: [Utterance]          // ordenadas por início
  var gaps: [Gap]
  var version: Int
}

struct Speaker {
  var id: SpeakerID
  var kind: Kind                       // .you, .voiceGroup(index)
  var provisionalLabel: String         // "Você" ou "Participante N"
  var suggestion: Suggestion?
  var confirmedName: String?
  // Nome exibido: confirmedName, depois a sugestão aprovada pela regra do [Q2], depois provisionalLabel.
}

struct Suggestion {
  var name: String
  var votes: Int                       // falas do grupo com voto para name
  var totalVotes: Int                  // falas do grupo com algum voto: o "4" de "3 de 4 falas"
  var origins: Set<SignalKind>
  var isApplied: Bool                  // passou no limiar e entra no .md (regra 7, [Q2])
  var isAlternative: Bool              // outro grupo levou o nome, ou é homônimo (regra 4)
}

struct Utterance {
  var id: UUID
  var start: TimeInterval
  var end: TimeInterval
  var text: String                     // como o motor reconheceu
  var cleanedText: String?             // limpo no Mac (11.2); o .md usa este quando existe
  var speakerID: SpeakerID
  var flags: Set<Flag>                 // .inaudible, .overlap, .reassigned
}
```

## 5. Ciclo da sessão

```swift
enum SessionState {
  case ready
  case needsPermission(missing: Set<Permission>)          // .microphone, .systemAudio
  case recording(startedAt: Date)                          // início efetivo, deslocado pelas pausas
  case paused(elapsed: TimeInterval)                       // motivo em Session.pauseReason
  case processing(step: ProcessingStep, progress: Double) // transcribing, separatingVoices, suggestingNames, writingMarkdown
  case saved(file: URL, version: Int, needsReview: Bool)
  case reviewing
  case exportPending(reason: ExportFailure)               // pasta ausente, sem permissão
  case failed(reason: SessionFailure, recoverable: Bool)
  case interrupted(sessionID: UUID)                       // encontrada ao abrir o app
}
```

| De | Ação ou evento | Para | Efeito observável |
|---|---|---|---|
| `ready` | Iniciar, com permissões | `recording` | Contador começa, manifesto criado, faixas abertas. |
| `ready` | Iniciar, sem permissão | `needsPermission` | Painel **Permitir áudio da reunião** com a permissão que falta. |
| `needsPermission` | Tentar novamente, permissões ok | `recording` | Igual ao início normal. |
| `recording` | Pausar | `paused` | Faixas param, pausa registrada, vínculo recebe `collect: false`. |
| `recording` | Mac entra em repouso | `paused` | Igual a Pausar, com motivo `systemSleep` no manifesto. O painel abre sozinho, e Continuar é manual. |
| `paused` | Continuar | `recording` | Gravação segue na mesma posição da linha do tempo. |
| `recording` | Uma fonte para de entregar áudio por 3 s | `recording` | Aviso com o nome da fonte e lacuna registrada. |
| `recording` | A faixa remota segue sem som 4 s depois de iniciar | `recording` | Aviso **Sem áudio do <app>**, que some quando o som chega. |
| `ready` | Iniciar com menos de 500 MB livres | `failed(recoverable: false)` | Falha de armazenamento, sem abrir faixas. |
| `recording` | Disco com menos de 200 MB livres (checagem a cada minuto) | `processing` | Gravação encerrada preservando o trecho. O Markdown anota "Gravação encerrada em HH:MM:SS: pouco espaço livre no disco." |
| `recording`, `paused` | Encerrar | `processing` | Faixas fechadas e vínculo encerrado. |
| `processing` | Concluído | `saved` | Arquivo salvo com nomes e rótulos provisórios. |
| `processing` | Pasta indisponível | `exportPending` | **Escolher outro local**, sem reprocessar. |
| `processing` | Erro do motor | `failed(recoverable: true)` | **Tentar novamente**. As faixas ficam guardadas. |
| `exportPending` | Pasta escolhida | `saved` | Exporta o documento já processado. |
| `saved` | Revisar falantes | `reviewing` | Janela de revisão. |
| `saved`, `reviewing` | **Transcrever de novo…** e um motor [ticket 43] | `processing` | Só com as faixas no disco. O arquivo atual continua como está até o texto novo ficar pronto, e o painel de progresso tem **Cancelar**. |
| `processing` (nova transcrição) | Concluído | `saved(version + 1)` | Texto novo com as mesmas vozes e nomes, `revisado: false`. Com a pasta indisponível, `exportPending`. |
| `processing` (nova transcrição) | **Cancelar**, ou o motor falha | `saved` (mesma versão) | Nada muda no arquivo. Na falha, o painel diz o motivo. |
| `saved` | **Iniciar gravação** na barra de menus | `recording` | A sessão salva é fechada sem esperar a organização (11.1) e outra começa. |
| `saved` | **Nova gravação** no painel | `ready` | Controles, com a sessão salva fechada do mesmo jeito. |
| `reviewing` | Salvar revisão | `saved(version + 1)` | Nova versão do arquivo. Com a pasta indisponível, `exportPending`. |
| `saved`, `reviewing` | Fechar ou sair sem revisar | `ready` | Limpeza do áudio conforme a retenção **[Q4]**. |
| Abertura do app | Sessão no disco em `recording`, `paused`, `processing` ou `failed` de transcrição ou exportação | `interrupted` | **Processar o que foi gravado** ou **Descartar**. Descobrir a sessão não regrava o manifesto, para não renovar o prazo de 7 dias. |
| Abertura do app | Sessão no disco com uma nova transcrição pedida e não terminada [ticket 43] | `interrupted` | **Continuar** ou **Manter a anterior**, que volta a `saved` sem apagar nada. |
| Abertura do app | Sessão no disco em `exportPending` | `saved` ou `exportPending` | A exportação é tentada de novo em silêncio. Se a pasta voltou, o painel mostra **Salvo**. |

Regras: os avisos de fonte não trocam o estado. Ficam em `Session.warning` (`SourceWarning?`, com `onWarningChange`), ao lado de `Session.sourceApp`: sem áudio do app, microfone sem sinal, reunião sem sinal e microfone trocado. A sessão também expõe `levels`, `pauseReason` e `stopReason`, e o manifesto guarda `pauses` e `endReason`. O `startedAt` de `recording` é o início efetivo, para o contador mostrar só o tempo gravado; o manifesto guarda o início real. Durante a gravação, o manifesto é regravado a cada 15 s com as lacunas e a duração do momento, para a recuperação saber o que houve antes de uma queda; o áudio vem sempre dos CAF. A transcrição feita durante a gravação (ticket 28, seção 7) não muda estados: `processing` só usa o que já está pronto e transcreve do arquivo o resto, e a recuperação faz o mesmo com a parte salva. Falha de exportação (`ExportError`) leva a `exportPending`, nunca a `failed(.export)`. Uma sessão salva com **Manter áudio** fica no disco com o estado `kept`, que não vence. **Iniciar** vale em `ready`, `needsPermission` e `saved` [ticket 26]; nos outros estados é ignorado. O manifesto é gravado a cada transição. Uma ação inválida no estado atual é ignorada e registrada no log, sem encerrar o app.

## 6. Captura e linha do tempo

- **Método [prova].** A Prova A decide entre tap de processo do Core Audio e ScreenCaptureKit. A preferência inicial é o tap: ele pede apenas a permissão de gravação do áudio do sistema e permite mirar processos específicos, incluindo, se a prova confirmar, apenas o processo que toca o áudio do Meet. O ScreenCaptureKit captura o áudio por app, então outras abas do Firefox entram. [Core Audio taps](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps) · [Escopo de áudio no ScreenCaptureKit](https://developer.apple.com/videos/play/wwdc2022/10155/)
- **Resultado provisório da Prova A (02/12/2026, sem calls).** O Firefox toca todo o áudio por um único processo, então não há isolamento por aba e vale a D13. `tap-app` é o método padrão e `sck` a alternativa, ambos atrás de `AudioSource`. A deriva entre o microfone e o tap ficou abaixo de 0,1 ms por minuto. Os cenários com call podem rever esta decisão.
- **Microquedas da fonte.** A prova viu quedas de 0,2 a 0,7 s vindas da própria fonte, iguais nos três métodos. Toda inserção de silêncio a partir de 100 ms fica registrada como lacuna no manifesto. O Markdown só anota lacunas a partir de 2 s.
- **Tipos de lacuna.** O manifesto registra cada lacuna com o tipo `startup` (a fonte começou depois do Iniciar), `interruption` (buffers pararam no meio) ou `tail` (a fonte parou antes do Encerrar).
- **Origem e método (ticket 06).** O chip **Áudio da reunião** lista os apps com áudio no momento, com os processos auxiliares agrupados pelo `.app` de fora, e **Só o microfone**, que grava sem faixa remota. A escolha fica salva entre execuções. O escopo ("Todo o áudio do Firefox: outras abas com som entram na gravação") aparece no menu do chip e na dica do mouse. Em qualquer método, ele cobre todas as instâncias do app: com dois perfis do Firefox abertos, o som dos dois entra. Com o ScreenCaptureKit, o filtro inclui todos os processos do app e é refeito quando um abre ou fecha durante a gravação. Até a tela de Ajustes (ticket 18), o método da D5 troca com `defaults write com.kauanbarateli.timbro capture.method screenCaptureKit`.
- **Checagem de nível.** Se a faixa remota não tiver som 4 s depois de iniciar, o painel avisa **Sem áudio do <app>**, e o aviso some quando o som chega. Uma reunião que fala e depois cala não gera aviso.
- **Sem isolamento por aba [Q1].** Se a prova mostrar que só dá para capturar o Firefox inteiro, o piloto grava o Firefox inteiro, e o seletor avisa que outras abas com som entram na gravação.
- **Microfone.** `AVAudioEngine` no dispositivo escolhido, sem processamento de voz.
- **Formato.** CAF, PCM 16 bits, mono, 16 kHz, um arquivo por faixa. O CAF continua legível se o processo cair no meio. Uma hora ocupa cerca de 115 MB por faixa.
- **Faixas contínuas na linha do tempo.** Cada buffer é posicionado pelo horário de host. A pausa não grava nada. A lacuna vira silêncio. Assim, o segundo N de cada arquivo é o segundo N da linha do tempo, e o alinhamento entre faixas dispensa mapa extra. Quando o desvio entre o relógio do dispositivo e o horário de host passar de 20 ms, o gravador insere ou descarta amostras.
- **Queda e troca de dispositivo.** Silêncio não é queda: taps e microfone entregam buffers mesmo sem som. Queda é ficar 3 s sem buffers. Se o microfone escolhido sumir, a captura passa ao microfone padrão e avisa. Se o app de origem fechar, a faixa remota registra lacuna até ele voltar ou a sessão encerrar.
- **Amplitude.** RMS por faixa a no máximo 30 Hz, publicado em `Session.levels`, separado do estado para não redesenhar a interface inteira. O ícone ouve a faixa mais alta e a mede numa escala que se adapta ao ambiente [ticket 27]: o piso é a parte quieta dos últimos 6 s (o ruído), o teto é a parte alta (os picos), com no mínimo 9 dB entre os dois, e abaixo de −50 dBFS é sempre silêncio. Um ruído novo vira piso em poucos segundos, e as barras sobem e descem com a fala tanto numa sala quieta quanto numa barulhenta.
- **Pausa.** O microfone para. O tap e o ScreenCaptureKit seguem abertos, e o gravador descarta o que chega durante a pausa. As faixas continuam na mesma posição da linha do tempo, sem lacuna.
- **Espaço em disco.** O início exige 500 MB livres. A checagem se repete a cada minuto.

## 7. Processamento local

- **Motor de transcrição [prova].** A Prova A2 compara Apple SpeechTranscriber (macOS 26+, sem dependência, desde que `supportedLocales` inclua pt-BR), WhisperKit e Parakeet v3 via FluidAudio. Vence o de menor dependência que atingir o mínimo da prova. [SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer) · [Whisper.cpp](https://github.com/ggml-org/whisper.cpp) · [FluidAudio](https://github.com/FluidInference/FluidAudio)
- **Motor provisório (ticket 05).** Apple SpeechTranscriber, com pt-BR suportado e já instalado no macOS 27.2.1. A interface `Transcriber` recebe também um retorno de progresso, que alimenta a etapa real do painel. A Prova A2 confirma ou troca o motor.
- **Resultado parcial da Prova A2 (02/12/2026, voz sintética).** WhisperKit `large-v3-v20240930_turbo` e Parakeet v3 passaram com folga (WER de 2 a 8%, 1 hora de áudio em 3 min e em 8 s). O `small` do WhisperKit está descartado. A Apple passa com uma voz (6,7% a 10,1%) e reprova com três (17,2% e 20,1%), porque omite falas inteiras das vozes secundárias. Pela regra da prova, o próximo seria o WhisperKit completo, com um passo de preparar o modelo na primeira vez (1,6 GB, cerca de 2,5 min). Nenhum número com voz sintética vale como resultado: a decisão sai das faixas reais ([RESULTADOS-A2](provas/RESULTADOS-A2.md)).
- **Escolha do motor (tickets 23 e 31, D18).** Configurações › Transcrição oferece **Apple** (padrão) e **Parakeet Ultra** (campo `engine` das instruções locais, guardadas em `instructions.local`). O Parakeet só fica escolhível com um modelo na pasta `Modelos`: o Ultra, baixado junto com o modelo CTC pelo botão **Baixar (735 MB)** (632 MB e 103 MB, pela soma dos arquivos no Hugging Face), com progresso e **Tentar de novo**, ou o v3 de quem o baixou antes. Com o Parakeet escolhido, **Idioma** esmaece, porque ele reconhece o idioma sozinho; dos motores deste Mac, só o Ultra usa os **Nomes e termos preferidos** para reconhecer. O motor e o modelo do Parakeet entram nas instruções congeladas do manifesto (`instructions.engine` e `instructions.parakeetModel`) ao iniciar a gravação, e **Tentar novamente** e a recuperação usam os do manifesto; um manifesto de antes do motor existir lê como Apple, e um do Parakeet sem o modelo, como v3. Se o modelo sumir, a sessão não falha: transcreve pela Apple, o painel salvo diz "Sem o modelo do Parakeet, a Apple fez o texto." e o manifesto continua com o Parakeet. Outra falha do Parakeet continua sendo falha. Os trechos do Parakeet saem de `ParakeetSegmenter`, que corta nos fins de frase, nas pausas e aos 30 s pelos tempos dos tokens.
- **Do v3 ao Ultra (ticket 31).** Com só o v3 no disco, ele segue em uso, o cartão do Parakeet diz **v3 em uso**, a seção oferece **Baixar o Parakeet Ultra (735 MB)** e diz que o v3 não usa os termos. Quando o Ultra baixa e carrega, a pasta do v3, que é cache do app, é apagada; se uma gravação que começou com o v3 ainda não virou texto, ela sai depois (ao abrir o app ou Configurações). O download que falha, ou o Ultra que não carrega, deixa o v3 como estava.
- **Termos preferidos no Parakeet (ticket 31).** No Ultra, depois de reconhecer, o app passa a faixa em janelas (cada uma fecha numa pausa depois de 45 s, no máximo 60 s) pelo codificador CTC 110M, com o reforço de vocabulário do FluidAudio, o resgate acústico desligado e similaridade mínima de 0,75, e troca só as palavras que o CTC ouve como o termo, mantendo tempos e pontuação. Numa prova em pt-BR com voz sintética (8 faixas), o WER caiu de 10,3% para 7,2% nas faixas de nomes e roteiro, os termos certos subiram de 48 para 81 de 116, e nenhum termo entrou onde ninguém o disse, com a lista certa, com uma lista errada e com uma lista de uns 80 nomes. Se o reforço falhar, o texto sai sem ele.
- **Termos preferidos na Apple (ticket 38).** O `AppleSpeechTranscriber` não passa a lista ao motor. Medido no corpus do ticket 36, com 0, 5, 30 e 100 termos no `AnalysisContext.contextualStrings`, por arquivo e ao vivo, o `SpeechTranscriber` devolveu o mesmo texto (10 de 115 termos certos e WER de 30,7% em todas as condições). A seção **Transcrição** diz que o motor da Apple não usa a lista para reconhecer ([medidas](evidencias/38/medicoes.md)).
- **Diarização [prova].** FluidAudio, offline, só na faixa remota. Com 3 vozes sintéticas, achou 3 grupos e pôs 89,8% da fala no grupo certo, sem nenhum trecho no falante errado. Turnos de menos de 1,2 s ("Sim.", "Fechado.") ficaram sem grupo, e a sobreposição devolveu dois grupos ao mesmo tempo. A atribuição (seção 9) aceita os dois casos e os manda para a revisão.
- **Antes da diarização (ticket 06).** Toda a faixa remota sai como **Participante 1**, intercalada por tempo com **Você**. `transcricao-bruta.json` guarda `{microphone, remote?}`, e o manifesto ganhou `sourceApp`, `captureMethod` e `gaps`. O progresso da transcrição divide a barra entre as duas faixas.
- **Montagem (ticket 09).** A faixa do microfone vira falas de **Você**. Só a faixa remota é diarizada, e os turnos ficam em `turnos-de-voz.json` para reprocessar sem diarizar de novo.
  - Cada trecho remoto vai para o turno com maior sobreposição. Com tempo por palavra que forma o texto do trecho, o trecho é dividido na fronteira entre turnos. Sem isso, não divide.
  - Duas vozes juntas por mais de 0,25 s: o trecho fica com a de maior sobreposição e leva `[falas sobrepostas]` (marca `overlap`).
  - Trecho sem turno por baixo (a diarização descarta turnos de menos de 1,2 s): herda o grupo do turno mais próximo, o anterior no empate, e leva a marca `uncertainVoice`, que vai só para o `documento.json` e para a revisão.
  - Falas seguidas da mesma voz e da mesma marca, com menos de 2 s de intervalo, são unidas, também as de **Você**.
  - **Participante 1, 2, 3** pela ordem da primeira fala de cada voz. Sem turnos, toda a faixa remota é **Participante 1**.
- **Transcrição durante a gravação (ticket 28).** Com a Apple (o motor congelado no manifesto), cada faixa tem um `LiveTranscriber`, alimentado pelo `TrackRecorder` depois do filtro de pausa e da inserção de silêncio, com as mesmas posições do arquivo. Ele usa `SpeechAnalyzer.start(inputSequence:)` e só os resultados finais, que chegam em janelas de 15 a 18 s. O `.caf` continua sendo a fonte da verdade.
  - A fila entre a thread de captura e o motor é limitada (120 blocos de 0,5 s, 60 s de áudio), copia as amostras na fronteira e nunca bloqueia. Cheia, descarta o mais antigo, e a faixa deixa de valer ao vivo.
  - O que já está finalizado vai para `transcricao-parcial.json` a cada 15 s de áudio e a cada pausa.
  - Ao parar, `processing` usa as faixas prontas direto. Uma faixa que ficou para trás, que falhou ou que não terminou em 60 s sai do arquivo, como antes.
  - Na recuperação, a parte salva é aproveitada: o app recorta a faixa a partir de 1 s antes da marca, transcreve só esse resto e junta, sem as palavras que caem antes da marca. Parte salva ausente, corrompida, de outro motor ou idioma, ou com a marca além do áudio: transcreve a faixa inteira. Falha no recorte: idem.
  - Desliga com `defaults write com.kauanbarateli.timbro processing.liveTranscription -bool false`.
  - O Parakeet continua só depois de parar (próximo passo no ticket 28).
- **Vozes durante a gravação (ticket 33).** A faixa remota também é separada enquanto grava, em janelas de 3 min que repetem 30 s; ao parar, só falta a última, que ouve pelo menos 90 s, e ligar as vozes entre janelas.
  - O `LiveDiarizer` recebe o mesmo áudio que o `LiveTranscriber` da faixa remota, por uma fila própria (cerca de 10 min), e usa o mesmo separador do arquivo em cada janela, com os modelos fora da memória entre uma e outra. Ele roda em prioridade baixa.
  - O `VoiceLinker` dá a cada janela a sua metade da repetição e junta as vozes de janelas diferentes pela distância entre as impressões (o centro de cada voz), num agrupamento hierárquico: limiar 0,7 entre janelas e 0,5 entre duas vozes que uma janela já separou; uma voz que falou menos de 8 s numa janela entra na pessoa mais parecida (até 1,0) em vez de fundar outra. O resultado são os mesmos `VoiceTurn`, e a montagem não muda.
  - Cada janela pronta vai para `vozes-parciais.json`. Na recuperação, só o que falta depois delas é separado, do arquivo.
  - Volta à faixa inteira, como antes, quando a fila perde um trecho, uma janela falha, a última não termina em 3 min, o modelo falta, a recuperação não tem janelas (ou elas não batem com o formato e com o áudio) ou `processing.liveTranscription` está desligado, o mesmo interruptor da transcrição ao vivo. Vale com qualquer motor de transcrição.
- **Modelo de vozes.** 21 MB, fora do app. Só é baixado pelo botão **Baixar (21 MB)** do painel de controles, que aparece enquanto o modelo falta. Sem o modelo, ou com falha do motor, a sessão não falha: sai com **Participante 1**, e o painel salvo diz "As vozes não foram separadas: …" com o motivo. O FluidAudio entra por ligação estática (+15 MB no app em Release). O `timbro-bridge` também leva uma cópia, porque liga o `TimbroKit` inteiro; separar os produtos do pacote é melhoria futura. O binário `NemoTextProcessing`, que o FluidAudio declara, é semeado por `App/Scripts/seed-fluidaudio-artifact.sh` com o SHA-256 conferido, porque o download do SwiftPM trava em algumas redes.
- **Preparo da cópia (ticket 40).** Antes do motor por arquivo (Apple por arquivo, Parakeet, o resto depois do ao vivo, a recuperação e a nuvem), a cópia de cada faixa pode ser preparada (`Processing/Prep`, `AudioPreparation`). O CAF gravado nunca muda; a cópia (`<faixa>-preparada.caf`) fica na pasta da sessão e some depois que o motor a lê. Um passo que falha fica de fora, e o motor lê a faixa como antes. Nada disso tem tela, e o caminho ao vivo não é preparado.
  - **Filtro (ticket 40), desligado por padrão** porque não passou na medida ([evidência](evidencias/40/medicoes.md)): passa-altas Butterworth de 4ª ordem em 80 Hz; nivelamento com um ganho por faixa (fala abaixo de −23 dBFS sobe até lá, no máximo +12 dB e sem levar o ruído acima de −50 dBFS; fala acima de −12 dBFS desce, no máximo 6 dB; menos de 0,5 dB não se aplica); limitador em −1 dBFS com 50 ms de soltura. `defaults write com.kauanbarateli.timbro processing.audioPrep.filter -bool true` liga.
  - **Cancelamento de eco (ticket 41), ligado por padrão**, o primeiro passo da cadeia (eco → passa-altas → detecção de voz → nível → corte): quando o som mostra vazamento, o LocalVQE v1.3 (FluidAudio, Apache-2.0) tira da cópia do microfone o que veio do alto-falante, com a faixa da reunião de referência (no resto de uma faixa recuperada, a referência começa no mesmo instante). Vale no motor por arquivo, na nuvem e em **Transcrever de novo**. O ao vivo não passa pelo cancelamento: se o que o microfone ouviu ao vivo mostrar vazamento (pelo menos 12 palavras de eco pela regra pelo texto), ao parar a faixa do microfone é lida de novo do arquivo, sem o eco. Antes de cancelar, a **porta pelo som** confere o vazamento: nas janelas de 1 s em que a reunião tem som, a correlação das duas formas de onda (passa-altas de 300 Hz) com o microfone atrasado de −50 a 500 ms, somada em blocos de 20 janelas; há vazamento se um bloco chega a 0,05 (nas medidas, com fones no máximo 0,031 e sem fones no mínimo 0,071). Sem vazamento, o motor lê o microfone como foi gravado: com fones e áudio degradado, o cancelador piorava a fala própria quase 5 pontos. Só uma faixa, reunião sem som nenhum, modelo ausente ou falha: o motor lê a faixa como antes. Na medida, tirou 97 a 98 % do vazamento sem fones, piorou a fala própria no máximo 0,8 ponto e custa RTF de 0,03 ([evidência](evidencias/41/medicoes.md)). `processing.audioPrep.echoCancel`.
  - **Corte de silêncio (ticket 39), desligado por padrão** porque não passou na medida ([evidência](evidencias/39/medicoes.md)): o Silero VAD (FluidAudio) acha a fala (com o filtro ligado, no som filtrado e no original); 300 ms de margem antes da primeira fala e depois da última; pausa maior que 1 s vira 400 ms; o que sai é múltiplo de 80 ms; rampas de 4 ms em cada emenda; menos de 500 ms de economia não corta. Um **mapa de tempo** devolve cada fala, palavra e vez de falante ao instante original, inclusive o resultado de um pedido à nuvem retomado depois de uma queda. Uma fala que o motor juntou por cima de uma pausa cortada se divide de volta nela, para não cobrir o que o outro lado disse no meio. Uma faixa sem fala não vai ao motor nem à nuvem. A separação de vozes continua na faixa original. `defaults write com.kauanbarateli.timbro processing.audioPrep.silenceCut -bool true` liga; precisa do Silero (1,1 MB) na pasta `Modelos` do app (`silero-vad/`), que o app nunca baixa sozinho: `make modelos-preparo` baixa.
- **Eco no microfone (ticket 41).** Sem fones, a voz remota vaza para o microfone e apareceria duas vezes. Com as duas faixas e vazamento no som, a cópia do microfone passa pelo cancelamento de eco antes do motor (veja o preparo da cópia). Em qualquer caso, a montagem e **Transcrever de novo** aplicam uma regra pelo texto, **por palavra**: saem do microfone as sequências de pelo menos 3 palavras iguais às da reunião no mesmo instante (folga de 1 s), com até uma diferente entre duas iguais; se são 60 % ou mais da fala e não sobram 3 palavras seguidas fora do eco, a fala inteira sai. Uma resposta de uma ou duas palavras nunca sai, e a regra só age em falas com o tempo de cada palavra. A transcrição bruta guardada não muda. Sozinha, tira 85 a 88 % do vazamento e piora a fala própria no máximo 0,9 ponto; a regra anterior (a fala inteira com texto parecido) a piorava 33 pontos na Apple ([evidência](evidencias/41/medicoes.md)). A recomendação de uso continua sendo gravar com fones.
- **Instruções no modo Local.** Idioma, nome próprio, nomes e termos preferidos (o Parakeet Ultra e a nuvem os usam para reconhecer; o motor da Apple, não, ticket 38; as grafias do **ouvido como** valem em qualquer motor) e formato. A configuração efetiva fica congelada no manifesto (`instructions`) ao iniciar e vale também na recuperação. O idioma só oferece o que o motor aceita no Mac. O formato, por enquanto, só liga e desliga o horário em cada fala.
- **Ouvido como (ticket 37).** Cada termo pode listar como costuma sair errado: `Auralink (ouvido como Or Link, Aura Link)` ("ouvida como" também vale; dentro dos parênteses, vírgula e ponto e vírgula separam grafias). Só o termo vai ao motor, à nuvem e ao Claude. Depois de qualquer motor, também ao transcrever de novo (ticket 43), e antes de o documento ir para o disco e virar Markdown, cada grafia vira o termo, como a pessoa o escreveu: só palavra inteira (um hífen, um ponto, um apóstrofo, um arroba ou uma barra entre letras juntam a palavra à vizinha), sem diferença de maiúsculas, com os acentos contando e qualquer espaço entre as palavras. A grafia mais longa ganha, um termo já escrito certo não muda, e uma grafia repetida em dois termos fica no primeiro. Uma grafia de uma palavra só que o corretor do Mac conhece no idioma da reunião, em minúsculas, não troca nada ("cara" trocaria a palavra comum em quase toda reunião); um nome ouvido errado, uma expressão de várias palavras e o próprio termo com outras maiúsculas trocam, e as palavras que a pessoa ensinou ao corretor não contam como comuns. A seção **Transcrição** avisa a primeira grafia que não troca nada, e por quê. O `documento.json` guarda cada troca na fala (`replacements`), a **Revisar falantes** a mostra, e o `transcricao-bruta.json` guarda o que o motor devolveu. As grafias são congeladas no manifesto com o resto da lista.
- **Transcrever de novo (ticket 43).** Enquanto as faixas estão no disco, o painel do arquivo salvo e a revisão oferecem outro motor: a **Apple**, sempre; o **Parakeet**, se há um modelo na pasta `Modelos` (o Ultra, ou o v3 de quem só tem ele); a **Nuvem**, só com **Transcrever na nuvem** ligado, o aviso confirmado e a chave guardada. Cada um mostra quanto deve demorar, pelas medidas de [evidências/43](evidencias/43/medicoes.md).
  - **A regra do motor congelado fica.** As instruções da gravação continuam congeladas no manifesto, e **Tentar novamente** e a recuperação continuam usando-as. Transcrever de novo é a **escolha explícita de outro motor**: um pedido à parte (`retranscription` no manifesto, com o motor, o modelo ou a nuvem), que vale só para essa passada e some quando ela termina.
  - O motor ouve as mesmas faixas pelo caminho por arquivo da sessão, sem as partes ouvidas ao vivo. Nenhum outro motor assume às escondidas: se o escolhido falha, nada muda, e o painel diz o motivo.
  - Os turnos salvos (`turnos-de-voz.json`) são reaproveitados; sem eles, as vozes são separadas como no processamento normal. Cada grupo do texto novo herda o falante antigo com que mais coincide no tempo, com o nome confirmado; as falas movidas ou decididas na revisão continuam com quem a pessoa escolheu; as sugestões do Meet são recalculadas.
  - Título, data, duração, lacunas, formato, idioma, nome e termos continuam os da gravação. A versão sobe, o arquivo é substituído pela mesma regra da seção 11, volta a **não revisado**, e a organização, se ligada, é refeita sobre o texto novo; sem ela, a limpeza no Mac (11.2), se ligada ao gravar, limpa o texto novo.
  - **Cancelar** volta ao arquivo salvo de antes. Depois de uma queda, a abertura oferece **Transcrição interrompida**, com **Continuar** (na nuvem, consultando o mesmo pedido, sem subir de novo) ou **Manter a anterior**, que deixa o `.md` como estava antes do pedido, organizado ou limpo. Logo antes de gravar o texto novo, a pasta guarda uma cópia do que há no disco (`antes-de-transcrever-de-novo.json`), apagada quando o pedido se cumpre: se a queda veio no meio da escrita, as duas escolhas voltam a ela primeiro, byte a byte; um arquivo que a pessoa editou depois fica como ela deixou.
- **Transcrição na nuvem (ticket 34), opcional e desligada [D21].** **Transcrever na nuvem**, em Configurações › Transcrição, entra no manifesto (`cloud`: serviço, região e modelo) ao iniciar a gravação. Desligada, nada muda.
  - Ligada, a transcrição e as vozes ao vivo continuam rodando no Mac. Ao parar, a etapa **transcrevendo na nuvem** compacta cada faixa em AAC mono (`envio-microfone.m4a`, `envio-remota.m4a`, de 21 a 25 kbps, apagados depois do envio) e a envia à AssemblyAI: `POST /v2/upload`, `POST /v2/transcript` (idioma de Instruções sem a região, `pt`; **Nomes e termos preferidos** como `keyterms_prompt`; `speaker_labels` só na faixa remota) e `GET /v2/transcript/{id}` a cada 3 s. O microfone é **Você**; as vozes da faixa remota viram `VoiceTurn`, e a montagem, as sugestões de nome e a revisão não mudam. Uma faixa sem som algum não é enviada.
  - Padrão: região da União Europeia (`api.eu.assemblyai.com`) e modelo `universal-2`; `defaults write com.kauanbarateli.timbro processing.cloudRegion us` e `processing.cloudModel assemblyai-stt-3-7` trocam.
  - Vale o resultado inteiro ou nenhum. Sem chave, sem rede, com a chave recusada, no limite, sem saldo, no prazo (de 3 a 15 min, conforme o tamanho do áudio) ou com resposta ruim, o motor local faz o texto, e o painel salvo diz "A nuvem não respondeu; a transcrição saiu do motor local." com o motivo.
  - `transcricao-na-nuvem.json` guarda o envio, o pedido e o resultado de cada faixa, cada um escrito antes do passo seguinte: depois de uma queda, a recuperação consulta o mesmo pedido, sem subir o áudio de novo.
  - Cada pedido é apagado no serviço (`DELETE /v2/transcript/{id}`) depois de baixado, de falhar ou de a sessão ser descartada. O que não deu para apagar fica em `Sessoes/nuvem-exclusoes.json` e é tentado de novo ao abrir o app e depois de cada reunião.
- **Transcrição bruta.** Os trechos originais de cada faixa ficam guardados na sessão para reprocessar ou comparar.
- **Modelos.** Baixados uma vez, por ação explícita, para a pasta do app. Depois disso o modo Local funciona sem rede. Os pesos dos preparos (o cancelador de eco do ticket 41, 19,6 MB, e o detector de voz do 39, 1,1 MB) não têm botão: a ação é `make modelos-preparo` (ou `Timbro --baixar-modelos-de-preparo`).
- **Avaliação (ticket 36).** `make eval` mede os motores locais num corpus sintético em pt-BR de duas faixas (`Eval/`), pelo mesmo caminho do app, com WER normalizado, termos, tempo e falas na faixa e na voz certas; `make eval-rapido` confere um clipe de cada conjunto contra pisos versionados. Os dois ficam fora do `make test`. Linha de base em [docs/evidencias/36](evidencias/36/medicoes.md).

## 8. Ponte e extensão

### 8.1 Transporte

- O navegador e o `timbro-bridge` usam Native Messaging: cada mensagem é JSON UTF-8 precedido por 4 bytes de tamanho na ordem nativa. [Native Messaging no Firefox](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Native_manifests) · [no Chrome](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging). A ponte ignora os argumentos com que é chamada (o Firefox passa o manifesto e o ID; o Chrome, a origem da extensão).
- `timbro-bridge` e o app usam o mesmo enquadramento num socket Unix em `~/Library/Application Support/Timbro/ponte.sock`, com permissão `0600`. O app recusa conexões cujo uid, obtido por `getpeereid`, seja diferente do seu.
- Mensagens maiores que 64 KB são recusadas nos dois sentidos.

### 8.2 Contrato v1

Toda mensagem tem `v` e `type`. O esquema JSON e as fixtures compartilhadas, válidas e inválidas, nascem na Prova B e são a fonte única para os testes em Swift e em TypeScript.

Da extensão para o app:

```json
{ "v": 1, "type": "hello", "browser": "firefox", "extensionVersion": "0.1.0" }
{ "v": 1, "type": "link.request", "linkId": "<uuid>", "tabId": 42, "meetingCode": "abc-defg-hij", "meetingTitle": "Revisão de produto", "observedAt": 1764612345678 }
{ "v": 1, "type": "signal", "linkId": "<uuid>", "sessionId": "<uuid>", "seq": 17, "observedAt": 1764612349000, "kind": "speaking", "name": "Bernardo", "state": "start" }
{ "v": 1, "type": "signal", "linkId": "<uuid>", "sessionId": "<uuid>", "seq": 18, "observedAt": 1764612351200, "kind": "caption", "name": "Bernardo", "text": "Envio a primeira versão amanhã." }
{ "v": 1, "type": "signal", "linkId": "<uuid>", "sessionId": "<uuid>", "seq": 19, "observedAt": 1764612352000, "kind": "participants", "names": ["Ana", "Bernardo"] }
{ "v": 1, "type": "link.close", "linkId": "<uuid>", "reason": "tab_closed" }
{ "v": 1, "type": "ping" }
```

Do app para a extensão:

```json
{ "v": 1, "type": "status", "app": "recording", "sessionId": "<uuid>", "linkId": null, "sourceBrowser": "firefox" }
{ "v": 1, "type": "link.ack", "linkId": "<uuid>", "sessionId": "<uuid>", "collect": true, "captionText": true }
{ "v": 1, "type": "link.reject", "linkId": "<uuid>", "reason": "no_session" }
{ "v": 1, "type": "collect", "linkId": "<uuid>", "enabled": false }
{ "v": 1, "type": "link.revoked", "linkId": "<uuid>", "reason": "session_ended" }
{ "v": 1, "type": "pong" }
```

Gerada pela ponte: `{ "v": 1, "type": "bridge.error", "code": "app_closed" }`. Os códigos são `app_closed`, `frame_too_large` (mensagem acima de 64 KB) e `bad_frame` (quadro inválido).

O app envia `status` em resposta a `hello` e também a cada mudança de estado da sessão, para o popup não depender de ser reaberto. `sourceBrowser` diz de qual navegador a gravação tira o áudio da reunião e só aparece com a sessão gravando ou pausada e a **origem** num navegador do contrato: Firefox (também Developer Edition e Nightly), Chrome ou Chromium. Com só o microfone, com outro app ou sem sessão o campo não vai. É com ele que a extensão decide o vínculo automático (8.5).

Quando a conexão da extensão cai, o vínculo fica à espera. A extensão do mesmo navegador que se apresentar de novo (`hello`) o assume, e passa a receber o `collect` e o `link.revoked` dele; a de outro navegador não o herda (ticket 20).

Os casos de borda do contrato (contagem de caracteres por ponto de código, nome inválido, lista longa, `link.request` repetido ou com sessão pausada, mensagem desconhecida) estão decididos na tabela P1 a P12 do [README do Protocol](../Protocol/README.md), que vale como parte desta especificação.

Valores fechados: `app` é `idle`, `recording`, `paused` ou `processing`. `reason` de `link.reject` é `no_session` ou `version`. `reason` de `link.close` é `tab_closed`, `navigated` ou `user`. `reason` de `link.revoked` é `session_ended` ou `relinked_elsewhere`. `sourceBrowser` é `firefox`, `chrome` ou `chromium`. `kind` é `speaking`, `caption` ou `participants`. `text` só existe em `caption` e só é enviado quando `captionText` for verdadeiro **[Q3]**. O padrão é verdadeiro, com opção de desligar em Configurações › Integrações.

### 8.3 Regras de validação no app

1. `v` diferente de 1 gera `link.reject` com `version`, e a mensagem é ignorada.
2. `link.request` sem sessão ativa gera `link.reject` com `no_session`. Com sessão ativa, um novo pedido substitui o vínculo anterior, que recebe `link.revoked` com `relinked_elsewhere`.
3. `signal` com `linkId` ou `sessionId` diferente do vínculo atual é descartado.
4. `seq` menor ou igual ao último aceito para o vínculo é descartado.
5. Sinal recebido com a sessão pausada, ou com `observedAt` dentro de uma pausa, é descartado.
6. Nomes passam por trim e remoção de caracteres de controle e precisam ter de 1 a 100 caracteres. `text` é cortado em 500 caracteres. `names` aceita até 100 nomes.
7. Mais de 20 sinais por segundo num vínculo: o excedente é descartado.

Cada sinal aceito recebe `receivedAt` e `timelineAt` e é acrescentado aos sinais da sessão.

### 8.4 Relógio

Extensão e app rodam no mesmo Mac e compartilham o relógio de parede. `observedAt` é `Date.now()` na página. O app guarda o relógio de parede do início da sessão e as pausas e converte cada sinal para a linha do tempo. A diferença `receivedAt − observedAt` fica no log para diagnóstico e deve ficar abaixo de 100 ms. O atraso das legendas é tratado na atribuição.

### 8.5 Extensão

- Manifest V3. No Firefox, `background.scripts` e ID Gecko fixo `timbro@kauanbarateli`. No Chrome e no Chromium (ticket 20, versão 110 ou superior), `background.service_worker`, ícones PNG e uma `key` que fixa o ID `iheikmjgdpnljaikoanlfnlngmmhdglk`; só a parte pública do par RSA vai no manifesto. O mesmo código gera os dois pacotes, e as diferenças ficam em `Extension/src/platform.ts`. [Background no MV3](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/manifest.json/background)
- **Service worker (Chrome).** A porta nativa aberta o mantém vivo. Se ele adormece, o que guarda por aba (vínculo, sequência e observador de nomes) e a preferência voltam do armazenamento, e ele reconecta e retoma. A espera entre reconexões vai no máximo a 25 s, abaixo dos 30 s de ociosidade, e um `runtime.onStartup` o sobe quando o navegador abre. O Chrome não põe o script de conteúdo em abas já abertas quando a extensão é instalada ou recarregada: recarregue a aba do Meet.
- Permissões: `nativeMessaging`, `storage` e acesso de host apenas a `https://meet.google.com/*`. A leitura das abas do Meet para o vínculo automático (endereço, título e se está tocando som) usa esse mesmo acesso, sem permissão nova. Desde o Firefox 127, esse acesso é concedido na instalação para extensões MV3. A pessoa pode revogá-lo em `about:addons` (no Chrome, em `chrome://extensions`), então a extensão confere a permissão antes de vincular. [host_permissions](https://developer.mozilla.org/docs/Mozilla/Add-ons/WebExtensions/manifest.json/host_permissions)
- O script de conteúdo é declarado para o Meet e fica inerte até o vínculo. Só a aba vinculada observa o DOM e envia sinais.
- **Vínculo automático (D8).** Com o `status` em `recording` e `sourceBrowser` igual ao navegador da extensão, o background envia o `link.request` sem clique. Candidata é a aba num endereço de reunião (`meet.google.com/xxx-xxxx-xxx`) e carregada. Com uma só, é ela; com várias, só a única que estiver tocando som. Sem como decidir, não vincula, e o popup segue pedindo o clique. A extensão reavalia a cada `status` (também o que responde ao `hello`), quando uma página de reunião carrega ou muda de endereço, quando uma aba de reunião começa ou para de tocar e quando a preferência é ligada. Fechar a aba vinculada não passa o vínculo para outra na hora.
- O automático não age com a gravação pausada (espera a retomada), com outro vínculo já ativo no app, sem a permissão do site (quem a pede é o clique) nem, até o fim da sessão, depois de **Desvincular** ou de o app passar o vínculo para outra extensão. Vincular de novo à mão o reativa. A gravação seguinte começa limpa.
- **Vincular automaticamente** é uma chave no pé do popup, ligada por padrão e guardada em `storage.local`. Desligá-la não desfaz o vínculo em curso.
- Recarga da aba: o background guarda `linkId` por aba e retoma o envio sem novo clique enquanto a sessão estiver ativa. Navegar para outra reunião ou fechar a aba envia `link.close`; a reunião nova é então candidata ao vínculo automático.
- Um selo no ícone da barra indica aba vinculada.

Estados do popup, todos novos no design:

| Estado | Quando | Texto e ação |
|---|---|---|
| Fora do Meet | Aba ativa não é `meet.google.com/<código>` | "Abra uma reunião do Meet." |
| Conectando | Porta nativa aberta e ainda sem `status` do app | "Conectando à ponte…", sem botão de vincular. |
| Ponte indisponível | `connectNative` falha | "Instale a ponte em Timbro › Configurações › Integrações." |
| App fechado | Ponte responde `app_closed` | "Abra o Timbro." |
| Sem gravação | `status.app` é `idle` | "Inicie a gravação no Timbro para vincular." |
| Pronto para vincular | Gravação ativa e aba sem vínculo: automático desligado, origem que não é este navegador, várias abas sem som, desvinculada à mão ou pausada | Botão **Vincular esta aba**. |
| Aba vinculada | `link.ack` recebido | "Vinculada à gravação", contador e **Desvincular**. |
| Vinculada em outra aba | Vínculo ativo noutra aba | "Vinculada em outra aba" e **Vincular esta aba**. |
| Pausado | `collect: false` | "Gravação pausada. Sinais suspensos." |
| Sem sinal de nomes | Vinculada e sem `speaking` ou `caption` há 60 s | "Sem sinal de nomes. Ative as legendas do Meet para melhorar as sugestões." |
| Desconectado | Porta nativa caiu | **Reconectar**. |

Em qualquer estado, o pé do popup traz a chave **Vincular automaticamente**, com o texto "Ao gravar o áudio do Firefox no Timbro, vincula a aba da reunião." (no Chrome e no Chromium, o nome do navegador em uso).

### 8.6 Adaptador do Meet [prova]

- `speaking`: mudança do indicador de fala no bloco de um participante, com início e fim e o nome do bloco.
- `caption`: bloco de legenda com nome e texto, emitido quando o bloco para de mudar por 700 ms.
- `participants`: nomes visíveis nos blocos ou no painel de pessoas, emitidos na mudança com intervalo mínimo de 5 s.
- Os seletores e as fixtures de DOM anonimizadas vêm da Prova B. Quando um seletor falha, o adaptador continua com os outros sinais e o popup mostra **Sem sinal de nomes**.
- **Provisório (ticket 13).** Só a B1 rodou. Os seletores ficam todos em `Extension/src/content/meet-selectors.ts`, e as fixtures espelham esses palpites até as amostras de B2 a B9. Quem fala sai da união de duas estratégias: o bloco em destaque (o maior, quando destoa 1,3 vez dos demais) e o indicador de fala.
- **Pausa.** A extensão para de ler a página. Ao retomar, a lista de pessoas e o destaque saem de novo, e a legenda na tela vira só linha de base. Um `speaking` iniciado antes da pausa não ganha fim: quem lê os sinais fecha os turnos abertos no início da pausa.
- **`sinais.jsonl`.** Uma linha por sinal aceito, em ordem de chegada, com as chaves em ordem alfabética: `v`, `linkId`, `seq`, `observedAt`, `receivedAt`, `timelineAt` (sem as pausas), `kind`, e `name`, `state`, `text` ou `names` conforme o tipo. O arquivo é `0600`, e o app nunca recria a pasta da sessão para ele. Formato completo em [docs/evidencias/13](evidencias/13/README.md).

### 8.7 Instalação da ponte

O app registra o host por usuário com o manifesto abaixo. Em instalação estável, `path` aponta para o executável dentro de `/Applications/Timbro.app`. **Remover** apaga o arquivo.

O executável da ponte nunca pode ficar em Desktop, Documentos ou Downloads. Na Prova B, com o binário em `~/Desktop`, o Firefox abriu o processo e ele ficou parado ao carregar, provavelmente pela proteção de pastas do macOS. Em desenvolvimento, `make install-host` copia o executável para `~/Library/Application Support/Timbro/bin/` e aponta o manifesto para lá; `make uninstall-host` desfaz. O `install-host` só substitui o manifesto de teste do ticket 12 e recusa sobrescrever outro. Nos testes, `TIMBRO_BRIDGE_SOCKET` troca o caminho do socket no app e na ponte. **Instalar ponte**, em Configurações › Integrações, faz o mesmo que o `make install-host`, por um arquivo temporário, e recusa sobrescrever um manifesto de outra origem ou uma ponte do Timbro que já funciona em outro lugar. **Testar** confere o manifesto, o executável e o socket; **Remover** apaga só o que é do Timbro. O manifesto da extensão exige Firefox 140 ou superior (`strict_min_version`).

**Navegadores (ticket 20).** O mesmo host `com.kauanbarateli.timbro` vai em `~/Library/Application Support/Mozilla/NativeMessagingHosts/` (com `allowed_extensions`), `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/` e `~/Library/Application Support/Chromium/NativeMessagingHosts/` (com `allowed_origins: ["chrome-extension://iheikmjgdpnljaikoanlfnlngmmhdglk/"]`). O Firefox é registrado sempre; o Chrome e o Chromium, só quando estão no Mac (o app em Aplicativos, ou o `Local State` dele) ou quando já têm a ponte do Timbro, para não criar pastas de navegador que a pessoa não usa. Quem instala um navegador depois clica em **Instalar ponte** de novo. Integrações mostra o estado de cada um. No app, um manifesto de outra origem num navegador é mantido e os outros são registrados, com aviso; uma ponte do Timbro que já funciona em outro lugar bloqueia tudo. Os scripts (`install-host`, `install`) recusam antes de copiar qualquer coisa. Remover apaga só o que é do Timbro, em todos.

**Instalação estável (ticket 15).** `make install` compila em Release, copia o `Timbro.app` para `/Applications` sem sudo e grava o manifesto apontando para o executável de dentro do app. Ele troca o manifesto de desenvolvimento e apaga a cópia em `bin`, e recusa sobrescrever qualquer outro, ou instalar com o Timbro aberto em `/Applications`. `make uninstall` desfaz, sem tocar em sessões nem preferências. Depois do `make install`, o `make install-host` recusa o manifesto de `/Applications`: para voltar à ponte de desenvolvimento, rode `make uninstall` antes. Com o app em `/Applications` e o manifesto ainda na cópia de desenvolvimento, Integrações mostra **Instalada (cópia de desenvolvimento)**, e **Instalar ponte** troca o manifesto e apaga a cópia. O app não se registra para abrir no início de sessão. A extensão sai como XPI não listado: `make ext-package` empacota sem assinatura, junto com o zip do Chrome (`timbro-<versão>-chrome.zip`, para carregar sem compactação), e `make ext-sign` assina na AMO, com as chaves lidas só de `AMO_JWT_ISSUER` e `AMO_JWT_SECRET`.

```json
{
  "name": "com.kauanbarateli.timbro",
  "description": "Ponte do Timbro",
  "path": "/Applications/Timbro.app/Contents/Helpers/timbro-bridge",
  "type": "stdio",
  "allowed_extensions": ["timbro@kauanbarateli"]
}
```

Local: `~/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.json`.

## 9. Atribuição de nomes

Entradas: falas remotas com grupo de voz, sinais da sessão e a regra de aplicação **[Q2]**.

1. **Intervalos de evidência por nome.** Cada par `speaking` início e fim vira um intervalo, deslocado pelo atraso medido na Prova B (300 ms como ponto de partida). Cada `caption` vira o intervalo que termina no seu horário menos o atraso de legenda (1,5 s como ponto de partida) e dura o tempo estimado de leitura do texto. O indicador que não é fala fica de fora: mudanças de três nomes ou mais no mesmo instante (até 50 ms), que são do layout do Meet, e intervalos acesos por mais de 2 minutos, que ficaram presos (reunião real de 02/12/2026).
2. **Voto por fala.** Para cada fala remota de pelo menos 1 s, o nome que cobre pelo menos 60% da sobreposição total com evidências recebe um voto. Quando há texto de legenda, similaridade de pelo menos 0,5 entre legenda e fala vale dois votos para o nome da legenda.
3. **Sugestão por grupo.** O grupo recebe sugestão do nome N quando N tem votos em pelo menos 3 falas distintas, ou em 2 falas em que a legenda de N bate com o texto, e pelo menos 80% dos votos do grupo.
4. **Um nome por grupo.** Se o mesmo nome vencer em dois grupos, só o grupo com mais votos recebe a sugestão. O outro fica provisório, com o nome como alternativa fraca na revisão. Homônimos reais aparecem como alternativa e são resolvidos na revisão.
5. **Você.** Falas do microfone são sempre **Você** ou o nome configurado. Sinais com o seu nome de exibição são ignorados na faixa remota, inclusive o nome completo do Meet que começa pelo nome configurado ("Kauan Barateli" para "Kauan").
6. **Chamada individual.** Com um único grupo remoto e um nome informado no painel (campo **Nome da outra pessoa**, ticket 09) ou na revisão, o nome vale para todas as falas remotas. Com mais de um grupo, o nome é ignorado.
7. **Aplicação [Q2].** Sugestões que passam no limiar entram no primeiro `.md`. As demais aparecem só na revisão, que é opcional.

**Como o ticket 14 leu as regras.** A especificação não definia estes pontos; ficam assim até a Prova B dizer outra coisa:

- **Sobreposição (regra 2).** Para cada nome, é o tempo da fala coberto pela união dos intervalos dele. O indicador e a legenda do mesmo nome contam uma vez. Os 60% são sobre a soma das sobreposições de todos os nomes.
- **Legenda (regra 2).** A similaridade compara pares de palavras seguidas, sem caixa, acento, pontuação nem o "s" do plural, e divide o que os textos têm em comum pelos pares do texto menor: um texto que é pedaço do outro vale 1. Textos com menos de 3 pares usam o coeficiente de Dice sobre pares de letras. Até 02/12/2026 era só o Dice, que derrubava a semelhança entre um bloco de legenda de 500 caracteres e uma fala curta. Por nome e por fala vale o maior voto, de tempo ou de legenda, não a soma.
- **Votos (regra 3).** Os 80% pesam os votos (a legenda vale 2). O texto da revisão conta falas, "3 de 4 falas".
- **Falas incertas.** Falas com `uncertainVoice` não votam.
- **Empate (regra 4).** Com empate entre dois grupos, nenhum leva o nome e os dois ficam com ele como alternativa. Um homônimo é sempre alternativa, mesmo com um grupo só. Return não aceita uma alternativa: a pessoa a escolhe ou a digita.
- **Pausas.** Um indicador de fala aberto numa pausa fecha no início dela, lido do manifesto.

Atrasos, limiares e pesos ficam em `AttributionRules` e são calibrados com os dados reais da Prova B. O replay roda com `TIMBRO_REPLAY_DIR` apontando para a pasta da gravação, no formato de `docs/evidencias/14/README.md`. Métricas, definidas em [PROVAS.md](PROVAS.md#prova-b--identificação): precisão de sugestão (sugestões corretas sobre sugestões feitas) e cobertura de sugestão (tempo de fala remota com sugestão sobre o tempo total de fala remota), sempre informadas juntas e com o número de falas avaliadas.

## 10. Revisão

- O painel **Transcrição salva** mostra **Revisar falantes** quando existe rótulo provisório ou sugestão não confirmada.
- A janela lista os grupos com nome exibido, sugestão e origem ("orador em destaque", "legenda"), número de falas e um botão para ouvir de 5 a 8 s da fala mais longa do grupo.
- Renomear tem autocompletar com os participantes do Meet e os nomes já usados na sessão. **Confirmar** aceita a sugestão.
- Cada fala pode ser movida para outro falante por um menu. A correção manual vence a sugestão.
- **Salvar revisão** grava nova versão, pela mesma regra de versões da seção 11 (`MarkdownExporter.exportNextVersion`). **Sair sem revisar** mantém o arquivo atual. Com mudanças não salvas, **Esc** pergunta antes de descartar.
- Falas com marca (`uncertainVoice`, `overlap`) aparecem para conferir, com **Manter aqui** ou o menu para mover. Durante a revisão, o painel fica fechado.
- Com as faixas no disco, o rodapé tem **Transcrever de novo…** (seção 7), que abre a escolha do motor sobre a janela (Esc volta). As correções feitas até ali, o nome ainda digitado inclusive, vão para o texto novo, e a janela fecha para o painel mostrar o andamento. [ticket 43]
- Teclado: setas entre grupos, Espaço toca o trecho, Return confirma, ⌘S salva, Esc sai.
- A identificação vale só para a sessão. Não existe biblioteca de vozes.

## 11. Markdown e exportação

```md
---
timbro: 1
sessao: 7f9c2e1a-3b4d-4c5e-9f60-1a2b3c4d5e6f
data: 2026-12-01T14:03:22-03:00
duracao: "00:42:10"
origem: Google Meet · Firefox
falantes: [Kauan, Bernardo, Participante 2]
revisado: false
versao: 1
---

# Revisão de produto

## Transcrição

**00:02:13 · Kauan** Vamos revisar o protótipo.

**00:02:18 · Bernardo** Envio a primeira versão amanhã.

**00:02:24 · Participante 2** Eu reviso assim que receber.

**00:05:40 · Participante 2** [inaudível]

> Lacuna de 00:12:03 a 00:12:41: áudio da reunião indisponível.
```

- UTF-8, quebra de linha LF, uma linha em branco entre falas. Tempo em HH:MM:SS da linha do tempo.
- Marcadores `[inaudível]` e `[falas sobrepostas]` quando o processamento detectar. Lacunas viram citação.
- **Título:** o `meetingTitle` do vínculo. Sem ele, "Reunião de 01-12-2026 14h03". Barras e dois-pontos são trocados por hífen.
- **Nome do arquivo:** `<Título>.md`. Em conflito com arquivo de outra sessão, "(2)", "(3)" e assim por diante. Nunca sobrescreve arquivo cujo front matter tenha outro `sessao`. O exportador guarda em `exportacoes.json`, na pasta da sessão, o hash de cada arquivo que escreveu.
- **Gravação atômica:** arquivo temporário na mesma pasta seguido de renomeação.
- **Pasta padrão:** Documentos/Reuniões. A pasta é escolhida em Configurações › Arquivos.
- **Pasta indisponível** (volume removido, pasta apagada, sem permissão): `exportPending`. A sessão fica guardada, **Escolher outro local** exporta sem reprocessar e a exportação é tentada de novo ao abrir o app. A pasta escolhida ali vale só para aquela sessão; o destino padrão muda em Configurações.
- **Nova versão:** se o arquivo no disco ainda tem o hash da última exportação, a revisão o substitui. Se foi editado por fora, a revisão é salva como `<Título> (revisado).md`, e o original fica intacto. Se o arquivo sumiu, a revisão é salva com o nome original.
- Resumo, decisões, tarefas, tópicos e falas limpas vêm da organização pelo Claude (11.1). Sem ela, a **limpeza no Mac** (11.2) pode tirar das falas as muletas e pontuar.

### 11.1 Organização pelo Claude [D19]

- **Quando.** Logo depois que o `.md` é salvo, com **Organizar com o Claude** ligado (Configurações › Organização). Vem desligado para quem instala o Timbro (D20) e ligado no Mac do Kauan. De novo depois de salvar a revisão de falantes, para os nomes novos entrarem. A transcrição continua local: sai do Mac só o texto, nunca o áudio.
- **Como.** Quem organiza se escolhe em Configurações › Organização. O padrão é o **Claude Code do Mac**: o app o roda em modo não interativo (`claude -p`), logado na conta do Kauan, sem ferramentas e numa pasta vazia: o Claude recebe o texto pela entrada padrão e devolve Markdown, sem ler nem escrever arquivos. O uso conta no plano dele. Serve porque o Timbro é de uso pessoal (D2): a documentação proíbe oferecer o login do claude.ai num produto distribuído, e para isso existe a outra escolha, a **Chave da API da Anthropic** (ticket 21).
- **Pela API [ticket 21].** `POST /v1/messages` direto por `URLSession` (não há SDK oficial em Swift), em streaming, com o Claude Opus 5.5 (`claude-opus-5-5`; o modelo e a URL se trocam, esta nas opções avançadas e só `https`, ou `http` para este Mac). Saem só as instruções (as fixas, com as orientações e as seções extras da pessoa) e o texto numerado da reunião; transcrever por API, mandando áudio, fica fora. A chave vive só no Keychain (item `com.kauanbarateli.timbro.anthropic-api`), vai no cabeçalho `x-api-key`, e um redirecionamento não é seguido. Limite de pedidos, servidor ocupado e erro do servidor ganham mais duas tentativas, respeitando o `retry-after` de até 60 s; limite de gasto não. Em `api.anthropic.com`, com os modelos que aceitam, o pedido liga o reserva automático para recusa (`server-side-fallback-2026-07-01`): a tentativa extra é cobrada pelo preço do modelo reserva. Uso cobrado na conta da API.
- **Testar conexão.** Um pedido mínimo com um texto inventado, nunca o de uma reunião, com a mesma chave, URL e modelo; diz se funcionou ou o motivo.
- **O que volta.** Resumo, decisões, tarefas com responsável (e prazo, quando alguém falou), as falas agrupadas por tópico e as falas limpas: erros de transcrição corrigidos, pontuação, frases picadas juntadas, sem mudar o sentido nem quem falou, com o horário de cada fala.
- **Orientações e seções extras [ticket 29].** Em Configurações › Organização ficam as **Orientações** (texto livre, até 1 500 caracteres), até 5 **Seções extras** (nomes de 1 a 40 caracteres, numa linha, sem `#` nem `<<<FIM>>>`, sem repetir entre si nem os quatro títulos fixos, sem diferenciar maiúsculas), quatro sugestões que entram com um clique (**Riscos**, **Perguntas em aberto**, **Próximos passos por pessoa**, **Objeções do cliente**) e **Ver exemplo do arquivo**, que mostra o `.md` organizado na prévia de Arquivos (ticket 35). São instruções da sessão como as outras (seção 7): ficam congeladas no `manifesto.json` ao iniciar a gravação, então **Tentar de novo** e a retomada usam as dela; um manifesto de antes delas abre sem nenhuma.
  - **No pedido.** Vão nas instruções da reunião inteira, da visão geral, dos blocos e da junção, num bloco `<orientacoes>` que diz que elas valem para o conteúdo das seções e não mudam o formato; as regras de formato e o `<<<FIM>>>` vêm depois dele. As partes da transcrição não as recebem. A transcrição continua na entrada, como material. Uma linha que começa com `##` perde os `#`, `<<<FIM>>>` vira "(fim)" e o fecho do bloco é desarmado. Um texto que parece chave de API não é guardado nem enviado.
  - **Conferência.** Um `##` com o nome de uma seção pedida, depois de `## Tarefas` e antes de `## Transcrição`, é a seção extra. Uma que falta ou vem vazia sai como "Nenhum item registrado." e nunca recusa a reunião. Um `##` que não foi pedido fica no texto da seção em que está, e os quatro títulos fixos e as falas numeradas continuam estritos. Na junção dos blocos, cada seção extra é combinada sem repetir.
- **Onde.** O `.md` organizado substitui o da transcrição, com o mesmo nome e pelas regras de nova versão (hash em `exportacoes.json`; arquivo editado por fora não é sobrescrito). O front matter é escrito pelo app, não pelo Claude, e ganha `organizado: true`. A transcrição original continua no `documento.json` da pasta da sessão enquanto ela existir (seção 12); depois disso, fica só a versão organizada.
- **Reunião longa.** A resposta tem limite de tamanho. As falas vão em partes de até 24 000 caracteres. O resumo, as decisões e as tarefas saem de uma passada sobre a reunião inteira até 96 000 caracteres de transcrição (perto de duas horas); acima disso [ticket 26], de blocos de até 48 000, juntados numa chamada final. Cada parte pede a resposta começando em `## Transcrição`, seguida de um `###`, sem notas nem lacunas.
- **Chamadas ao mesmo tempo [ticket 30].** A visão geral (ou os blocos) e as partes entram numa fila só, na ordem do documento, e até três chamadas andam juntas; a junção espera os blocos. O documento sai na ordem da transcrição, qualquer que seja a ordem das respostas, e igual ao da execução em série. Repetições e divisões contam no mesmo limite, e as metades de um pedido passam à frente. O que cada chamada traz vai para o `organizacao.json` assim que ela termina. Uma falha que encerra cancela as outras em andamento. Um limite de pedidos (429) com várias em andamento não encerra: a reunião volta a uma chamada de cada vez, e só para se a chamada sozinha também levar o limite. Com várias, nenhuma parte leva o assunto em andamento: partes vizinhas com o mesmo título viram um assunto só, e a parte que começa sem título continua o anterior. Com uma só, cada parte diz o assunto em andamento, como antes. Dois ajustes, só por `defaults`: `organize.concurrency` (padrão 3, de 1 a 8; 1 volta a uma de cada vez) e `organize.partModel`, o modelo das partes (sem ele, o mesmo das outras chamadas). Uma reunião de cada vez continua valendo: o que anda junto são as chamadas dela.
- **Conferência.** Resposta vazia, cortada, sem as seções ou com falas faltando é recusada, e também fala repetida ou fora de ordem, falas de pessoas diferentes juntas e fala resumida. O que não perde nada passa [ticket 26]: numa parte, o título `## Transcrição` com complemento na mesma linha, ou ausente quando a resposta começa direto num `###` ou numa fala; a fala antes do primeiro `###` fica no assunto em andamento (sem assunto, é recusada); o número como item de lista ou em negrito, e o intervalo com travessão. Réguas, o título da transcrição repetido e notas soltas (a linha inteira entre parênteses, como as de lacuna que o pedido leva, ou em itálico) são ignorados, sem entrar na fala.
- **Repetição [ticket 26].** A falha que repetir pode resolver repete só aquela chamada: resposta recusada ou recusa do modelo, até duas vezes (a resposta recusada, com esforço médio e a categoria da recusa em texto genérico); tempo esgotado, uma; erro do Claude Code, servidor ocupado ou com erro e resposta ilegível da API, duas.
- **Divisão [ticket 26].** Esgotadas as repetições de uma recusa ou de um tempo esgotado, e de imediato num pedido grande demais para a API, o pedido é dividido em duas metades, e cada uma é organizada do mesmo jeito, até 1 500 caracteres (nunca abaixo de uma fala). No tempo esgotado, a divisão para na segunda vez, num quarto do pedido: cada espera são 10 minutos, com a fila parada. A reunião curta que não passa inteira vai em visão geral e partes; um bloco da visão geral se divide como uma parte; se a junção não passa, o app junta os resumos e os itens sozinho. Desistir é o último recurso: encerram na hora só as falhas que repetir não resolve (sem Claude Code, sem login, limite do plano, sem conexão; na API, chave, acesso, crédito, gasto, limite de pedidos numa chamada que andava sozinha, URL, modelo ou pedido inválidos) e o cancelamento.
- **Retomada [ticket 26].** Numa reunião longa, as visões gerais, as partes que passam e os pedidos que se dividiram ficam no `organizacao.json`, presos ao hash do pedido. **Tentar de novo** e a retomada ao reabrir o app continuam de onde parou; se a entrada ou as instruções mudam (um nome trocado ou outras orientações, por exemplo), o pedido muda e é feito de novo.
- **Diagnóstico [ticket 26].** O `organizacao.json` anota a chamada que parou (reunião inteira, visão geral ou um bloco dela, junção, parte k de n, e o trecho, se foi dividida), a recusa, as tentativas e a linha recusada, sem texto. A última resposta recusada fica em `resposta-recusada.txt`, na pasta da sessão: só neste Mac, e some com ela.
- **Outra gravação [ticket 26].** A organização não prende a sessão. No painel de arquivo salvo, **Nova gravação** leva aos controles; **Iniciar gravação** da barra de menus começa direto. A anterior segue na fila, uma reunião de cada vez, e uma falha que estava na tela vira o aviso, com a pasta guardada. O resultado dela não toma o teclado nem troca o painel de gravação: aparece no painel de arquivo salvo da gravação nova ("A reunião anterior foi organizada." ou "Uma reunião anterior não foi organizada."), e o aviso com **Tentar de novo** vem quando esse painel é fechado ou o painel abre de novo.
- **Falha.** Sem Claude Code, sem login, limite do plano, tempo esgotado ou resposta recusada (esgotadas as repetições e as divisões), e pela API também chave ausente, recusada ou sem acesso, conta sem crédito, limite de gasto ou de pedidos, servidor ocupado ou com erro, URL inválida e sem rede: fica o `.md` da transcrição, e o painel avisa com **Tentar de novo**. No painel de arquivo salvo, o botão fica junto do motivo, e fechar esse painel no **X** (ou sair da revisão sem salvar) guarda a falha em vez de apagar a pasta. Com a sessão já fechada, o painel pronto abre com **Reunião não organizada**, **Tentar de novo** e **Entendi**. **Entendi** fica com o Local por escolha explícita: a transcrição fica e nada mais sai. Nada se perde.
- **Logs.** Nem o texto enviado nem a resposta vão para o log. De uma chamada que falha vão só a categoria, a chamada e a tentativa, e de uma divisão, a chamada; da API, a categoria da falha, o código HTTP e o consumo; nunca a chave. De cada chamada vai uma linha com o tipo, a parte, a tentativa, o resultado, a duração, os tokens, o modelo e quantas andavam ao mesmo tempo, e outra com o total da reunião [ticket 30].

### 11.2 Limpeza no Mac [ticket 42]

- **Quando.** Com **Limpar a transcrição no Mac** ligado (Configurações › Organização) e a organização pelo Claude desligada na hora de salvar; com o Claude ligado, é ele quem limpa. A escolha é uma instrução da sessão (seção 7): fica congelada no `manifesto.json` ao iniciar a gravação e vale na recuperação. Vem desligada (D22).
- **Modelo.** O modelo de linguagem do Apple Intelligence no próprio Mac (Foundation Models, `SystemLanguageModel` com as guardas próprias para transformar texto): sem rede, sem chave e sem custo. Só em português. Sem ele (Apple Intelligence desligado, Mac sem ele, modelo ainda não pronto ou outro idioma), o interruptor fica desligado e explicado.
- **Como.** Fala por fala; uma fala longa vai em pedaços de até 600 caracteres, cortados em fim de frase. Cada pedaço abre uma conversa nova com o mesmo pedido: apagar hesitações, repetições e muletas, aplicar autocorreções e pontuar, sem acrescentar nem trocar palavras.
- **Conferência.** A resposta é comparada com o pedaço original, palavra por palavra, e recusada se: ficar vazia; sobrar um "hum"; perder a troca de uma autocorreção; inventar mais de uma palavra, ou um número, um nome ou uma negação; apagar mais do que muletas, repetições e o que a autocorreção trocou; perder negação, número, nome ou termo preferido; mexer numa pergunta; ou copiar o exemplo do pedido. O pedaço recusado fica como foi reconhecido.
- **Caminho.** O `.md` da transcrição é salvo primeiro. A limpeza roda depois, uma reunião de cada vez, e espera enquanto outra grava ou é processada. No fim, o `.md` ganha a próxima versão, pelas regras da seção 11 (o arquivo editado por fora fica, e a limpa sai em `<Título> (limpo).md`), com `limpo: true` no front matter. Quem fala e os horários não mudam. O `documento.json` guarda o texto reconhecido (`text`) e o limpo (`cleanedText`).
- **Retomada.** O andamento fica em `limpeza.json`, fala por fala: depois de fechar o app ou de um `kill -9`, continua da fala que faltava. A pasta da sessão fica até a limpeza terminar, mesmo com a sessão fechada, e então vale a retenção.
- **Painel.** **Limpando no Mac…**, com a porcentagem; depois **Limpa no Mac.** (dizendo quantas falas ficaram como foram reconhecidas), **Nada mudou na limpeza** ou **Não limpei no Mac:** com o motivo. A falha não pede ação: a transcrição está salva. O VoiceOver ouve o começo e o fim.
- **Revisão.** Salvar a revisão leva o texto limpo junto; se a limpeza estava andando, continua sobre a versão revisada, aproveitando o que já saiu. A janela de revisão mostra o texto reconhecido.
- **Transcrever de novo** (seção 7). O texto novo entra na limpeza no lugar do anterior, que não grava mais por cima; se a nova transcrição não sai, ou depois de **Manter a anterior**, a limpeza do texto salvo continua de onde parou. A limpeza que terminou com a revisão aberta vai junto.
- **Logs.** Só contagens e a categoria da falha.

## 12. Armazenamento, privacidade e permissões

- **Pasta da sessão:** `~/Library/Application Support/Timbro/Sessoes/<id>/` com `manifesto.json`, `microfone.caf`, `remota.caf`, `sinais.jsonl`, `transcricao-bruta.json`, `turnos-de-voz.json`, `documento.json` e `exportacoes.json`; com a organização pelo Claude (11.1), também `organizacao.json` e, depois de uma recusa, `resposta-recusada.txt`; com a limpeza no Mac (11.2), `limpeza.json` enquanto ela não termina; só enquanto uma **Transcrever de novo** grava o texto novo, `antes-de-transcrever-de-novo.json`. Durante a gravação com a Apple e depois de uma queda, também `transcricao-parcial.json` (o texto já finalizado, ticket 28), apagado quando o `documento.json` fica pronto. Durante uma gravação com origem, e depois de uma queda, também `vozes-parciais.json` (as janelas de vozes já ouvidas, com a impressão de cada voz, ticket 33), apagado junto. Com a transcrição na nuvem (ticket 34), `transcricao-na-nuvem.json` e, só durante o envio, `envio-*.m4a`; o que falta apagar no serviço fica fora da pasta da sessão, em `Sessoes/nuvem-exclusoes.json`.
- **Retenção [Q4].** A pasta da sessão é apagada quando a revisão é salva ou dispensada, salvo com **Manter áudio** ligado (desligado por padrão). Sessões interrompidas (uma nova transcrição que não terminou, ticket 43, entre elas), com exportação pendente ou com revisão em aberto ficam até 7 dias e são limpas ao abrir o app, com aviso. A sessão fechada cuja organização falhou fica até uma nova tentativa dar certo ou até **Entendi**, no máximo esses 7 dias.
- **Permissões.** Microfone (`NSMicrophoneUsageDescription`). Áudio do sistema: com tap, a permissão de gravação de áudio do sistema (`NSAudioCaptureUsageDescription`); com ScreenCaptureKit, a de gravação de tela e áudio do sistema. Reconhecimento de fala (`NSSpeechRecognitionUsageDescription`), se o motor exigir, e acesso à pasta Documentos na primeira exportação. Permissão negada leva a `needsPermission` com atalho para o painel certo dos Ajustes. A permissão do áudio do sistema não tem API pública de consulta: o app usa `TCCAccessPreflight` e `TCCAccessRequest` (D17). Se esses símbolos sumirem, ela fica como não decidida e a checagem de nível cobre o caso.
- **Licenças.** Um bloco **Licenças** em Configurações › Sobre (ticket 35; antes ficava no fim de Instruções), em vez de uma tela própria (ticket 23). Traz cinco itens:
  - o Parakeet Ultra (Moondream, pós-treino do Parakeet TDT 0.6B v3 da NVIDIA, CC-BY-4.0, convertido para Core ML pela Fluid Inference, com o codificador em 8 bits) [ticket 31];
  - o Parakeet CTC 110M, que reforça os nomes e termos preferidos (NVIDIA, CC-BY-4.0, convertido para Core ML pela Fluid Inference; baixa junto com o Ultra) [ticket 31];
  - o Parakeet TDT 0.6B v3 (NVIDIA, CC-BY-4.0), para quem o baixou antes; o Timbro não o baixa mais;
  - os pesos da separação de vozes: o pipeline Community-1 do pyannote, com a segmentação, os embeddings do WeSpeaker ResNet34 e os parâmetros PLDA do VBx da BUT Speech@FIT. A licença é CC-BY-4.0, os pesos foram convertidos para Core ML pela Fluid Inference, e o bloco traz as três citações que o `NOTICE.md` do repositório `FluidInference/speaker-diarization-coreml` pede;
  - o FluidAudio (Apache-2.0), que inclui o fastcluster (BSD de 2 cláusulas).

  O WhisperKit entra no bloco se for adotado.
- **Assinatura estável.** O macOS associa as permissões à assinatura do app. Com assinatura ad-hoc, cada build pede as permissões de novo. O app usa uma identidade Apple Development, que exige entrar com o Apple ID no Xcode.
- **Download público (D20).** O `.zip` da página sai com assinatura ad hoc: o macOS pede as permissões de novo a cada versão, e a primeira abertura passa por Ajustes do Sistema › Privacidade e Segurança › **Abrir mesmo assim**.
- **Sem App Sandbox e sem notarização no piloto.** Simplifica o socket, os taps e a gravação em qualquer pasta.
- **Logs.** `os.Logger` com nomes, textos e caminhos marcados como privados. Legenda e transcrição nunca vão para o log.
- **Modo Local.** Nenhuma chamada de rede além do download explícito de modelo, com a transcrição na nuvem desligada. A limpeza no Mac (11.2) usa o modelo do Apple Intelligence que já está no Mac, sem rede.
- **Organização pelo Claude [D19].** Com **Organizar com o Claude** ligado, o texto de cada reunião vai à Anthropic pelo Claude Code logado ou pela API com uma chave, conforme a escolha; a organização nunca envia áudio. Desligado, o texto não sai do Mac.
- **API (ticket 21).** Só organiza o texto: mandar áudio é só pela transcrição na nuvem. A chave fica só no Keychain, nunca em preferências, arquivo, log ou mensagem de erro. Configurações diz que sai só o texto, que o áudio fica no Mac e que o uso é cobrado na conta da API. **Testar conexão** envia um texto inventado, nunca o de uma reunião nem áudio.
- **Transcrição na nuvem (ticket 34).** O único caminho em que o áudio sai do Mac. Vem desligada; o aviso fica junto do interruptor e, na primeira vez, pede confirmação. A chave fica só no Keychain (item `com.kauanbarateli.timbro.assemblyai-api`), nunca em preferências, arquivo, log ou mensagem de erro, e pode ser removida na janela. **Testar** consulta a lista de transcrições, sem enviar áudio e sem cobrar. O áudio enviado segue as regras da AssemblyAI até a exclusão, que o app pede logo depois; no endpoint da UE, os arquivos não são usados para treinar modelos. O log público leva só duração, tamanho, tempo de cada etapa e o código do erro.
- **Harness (ticket 22).** Um servidor MCP local e só de leitura sobre os `.md` da pasta de destino (`timbro-mcp`). Sem chave nem login no app. O texto de uma reunião só sai quando um pedido feito no Claude o lê.
- **Gravação visível.** O ícone flutuante e o item da barra de menus mostram o estado de gravação. O indicador de microfone do macOS também aparece. Avise os participantes de que a reunião está sendo gravada.

## 13. Relação com os quadros

| Fluxo | Quadro de referência | Estado no código | O que muda ou falta |
|---|---|---|---|
| Ícone recolhido | 02 · [Ícone recolhido](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-93) | `ready`, painel fechado | Nada. |
| Controles rápidos | 02 · [Controles rápidos](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-95) | `ready`, painel aberto | Os chips **Microfone** e **Áudio da reunião** abrem menus de dispositivo e de origem, com o escopo da captura no menu de origem. |
| Permissão | 02 · [Permissão de áudio](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-109) | `needsPermission` | Texto diz qual permissão falta. Atalho **Abrir Ajustes** além de **Tentar novamente**. |
| Gravando | 03 · [Gravação em andamento](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-97) | `recording` | Linha de vínculo ("Meet vinculado · Firefox" ou "Sem extensão") e aviso de fonte sem sinal. |
| Pausado | 03 · [Gravação pausada](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-99) | `paused` | Motivo quando a pausa veio do repouso. |
| Processando | 03 · [Preparando Markdown](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-101), 08 e 09 | `processing(step)` | Etapas reais: transcrevendo, separando vozes, sugerindo nomes, gerando Markdown. |
| Salvo | 03 · [Arquivo salvo](https://www.figma.com/design/52ZvISM4GuvRRkJgDq8dmb/?node-id=6-103) | `saved` | Botão **Revisar falantes**. Com organização a mostrar, o link **Nova gravação** (ticket 26). |
| Falha | 10 · Orbe em falha | `failed` | Novo painel no layout da permissão, com ícone de atenção. |
| Exportação pendente | — | `exportPending` | Novo painel no layout da permissão: "Pasta indisponível" e **Escolher outro local**. |
| Sessão interrompida | — | `interrupted` | Novo painel no layout da permissão: **Processar o que foi gravado** e **Descartar**. |
| Revisão de falantes | — | `reviewing` | Nova janela na linguagem das Configurações. |
| Popup da extensão | — | estados da seção 8.5 | Novo, com o símbolo adaptado para a barra do navegador. |
| Configurações | 04 a 07 | — | Desde o ticket 35, com barra lateral nativa, como nos Ajustes do Sistema, no lugar da faixa de abas escura do topo; a janela se redimensiona (mínimo 780 × 500, largura máxima 1040). O conteúdo leva a identidade das pranchas (decisão do Kauan, 04/12): monocromático, título grande e uma linha em cinza por seção, rótulos acima dos campos, botão principal preto, controle segmentado cinza-claro, divisórias finas e cartões de prévia escuros à direita. O claro e o escuro seguem o macOS (decisão de 02/12); o painel e o ícone flutuante continuam escuros. Seções: **Geral**, que as pranchas não têm, com **Abrir ao iniciar sessão** (`general.openAtLogin`, ligado por padrão): só o Timbro de `/Applications` se registra (`SMAppService.mainApp`), uma vez, no primeiro uso; depois disso o app só registra ou remove pelo interruptor, e o que se mudar em Ajustes do Sistema vale. **Ícone**, com os cinco formatos, prévia animada e **Usar este formato** (`appearance.iconStyle`, ticket 17). **Transcrição**, com o motor (Apple ou Parakeet, com o download do modelo, ticket 23), **Idioma**, **Seu nome**, **Nomes e termos preferidos** e **Transcrição na nuvem** (ticket 34: **Transcrever na nuvem**, o serviço, a chave com **Salvar**, **Testar** e **Remover chave**, o aviso de privacidade, a confirmação da primeira vez e o custo). **Arquivos**, com a pasta, **Horário em cada fala**, **Manter áudio** (`files.keepAudio`) e o exemplo do arquivo, em **Transcrição** ou **Organizado**. **Organização**, com **Organizar com o Claude**, **Limpar a transcrição no Mac** (ticket 42, 11.2), a escolha entre o **Claude Code do Mac** e a **Chave da API da Anthropic** (`files.organizationProvider`, ticket 21: com a API, chave, modelo, URL nas opções avançadas e **Testar conexão**), as **Orientações** e as **Seções extras** (ticket 29, 11.1). **Integrações**, com a **Extensão do navegador** (estado, **Instalar ponte**, **Testar** e **Remover**) e o **Conector do Claude** (estado, **Instalar no Claude Desktop**, **Instalar no Claude Code** e **Remover**, ticket 22). **Sobre**, com a versão e **Licenças** (ticket 23). Feita em código, comparada com as pranchas exportadas, sem o Figma (tickets 18 e 35; lado a lado em `docs/evidencias/35/`); aprovada pelo Kauan em 04/12. O método de captura segue sem controle na janela. |
| Ícones animados | 05, 08, 09 e 10 | poses do ícone | Cinco formatos (Redondo, Pílula, Quadrado, Orbe, Timbro) com a amplitude real de `Session.levels` (ticket 17). Feitos em código, medidos pelas pranchas exportadas; falta a aprovação. Nos cartões da seção Ícone, o ícone grafite ganha uma faixa de tela clara só no tema escuro; no claro vai direto no cartão. |

As telas novas são implementadas direto em SwiftUI e no popup com a identidade existente. A aprovação é por captura de tela, sem desenhar antes no Figma (decisão D10). Para implementar quadros existentes, carregar `figma:figma-design-to-code` antes de qualquer `get_design_context` e consultar `figma:figma-swiftui`.

### 13.1 Como validar acessibilidade e movimento

- **Foco e teclado.** Aberto pela pessoa (clique no ícone, menu, VoiceOver), o painel vira a janela-chave sem ativar o app: o app da frente continua o mesmo, o teclado vai ao painel e o botão principal recebe o foco. Esc fecha o painel e devolve o teclado ao app da frente. Um painel que abre sozinho (arquivo salvo, falha, permissão, gravação interrompida) não toma o teclado, para uma tecla digitada no Meet não apertar um botão. Tab percorre os botões na ordem visual, Espaço e Return os acionam, e o foco aparece num anel branco de 1,5 pt, sem animação. Os menus **Microfone** e **Áudio da reunião** só entram no Tab com a Navegação por teclado completa do macOS.
- **VoiceOver.** O ícone anuncia o estado ("Timbro, gravando, 12 minutos"). Cada transição de estado gera um anúncio, com prioridade alta nos urgentes (repouso, falha, disco), sem repetir o progresso da transcrição. A revisão lê grupo, nome e número de falas. Os controles de Configurações têm rótulo, valor e agrupamento.
- **Monitores, Spaces e tela cheia.** O ícone aparece em todos os Spaces e sobre apps em tela cheia. Se o monitor do ícone sai, o ícone vai para uma tela visível; quando o monitor volta, o ícone volta à posição guardada. O painel aberto vai atrás do ícone.
- **Reduzir Movimento.** Ligar a opção nos Ajustes troca as animações por uma pose fixa por estado, mantendo o texto. Validar alternando com o app aberto.
- **Amplitude real.** Tocar uma sequência conhecida de tons e silêncio: o Orbe e as barras do símbolo Timbro variam nos tons e voltam ao repouso no silêncio. Um som constante sem pausas vira o piso da escala em poucos segundos, e as barras descem [ticket 27]. A amplitude redesenha apenas a camada do glifo, fora do `@Observable`. O relógio de animação (30 quadros por segundo) só existe gravando, processando e escrevendo. Repouso (o do Orbe incluído), pausado, salvo, falha e Reduzir Movimento são imagens paradas, e o salvo volta ao repouso depois de 2,5 s. Medido com o `top` no build Debug: 3,7 a 5,1 pontos de um núcleo de custo da animação gravando, 0% em repouso. Falta medir no Instruments com o painel recolhido durante a gravação; se pesar, a primeira alavanca é baixar para 20 quadros.

## 14. Registro de decisões

| # | Decisão | Alternativa considerada | Motivo |
|---|---|---|---|
| D1 | macOS 26 ou superior, apenas Apple Silicon. | macOS 15+ do plano. | App pessoal num Mac com macOS 27.2. O 26 libera o SpeechAnalyzer e APIs atuais sem custo. |
| D2 | Sem sandbox, notarização ou lojas no piloto. | Developer ID e notarização. | Uso pessoal. Reavaliar se houver distribuição. |
| D3 | Assinatura com identidade Apple Development estável. | Assinatura ad-hoc. | As permissões do macOS persistem entre builds. |
| D4 | Projeto gerado por XcodeGen e núcleo num pacote Swift. | `.xcodeproj` versionado. | Agentes editam YAML sem conflito no `project.pbxproj`, e o núcleo roda `swift test` sem o app. |
| D5 | Tap de processo por app (`tap-app`) como padrão e ScreenCaptureKit como alternativa. Provisório até os cenários com call. | ScreenCaptureKit primeiro, como no plano. | O tap pede uma permissão mais restrita. A Prova A mostrou que nenhum método isola a aba no Firefox. **[prova]** |
| D6 | Faixas contínuas na linha do tempo, em CAF 16 kHz mono. | Arquivos por trecho e um mapa de tempo. | Alinhamento trivial, e o CAF sobrevive à queda do processo. |
| D7 | Native Messaging e socket Unix restrito ao usuário. | WebSocket em localhost. | Só a extensão autorizada abre a ponte, e o app não escuta porta de rede. |
| D8 | Script de conteúdo declarado para o Meet, inerte até o vínculo. Iniciar a gravação com o Firefox como origem vale como consentimento: a extensão vincula sozinha a aba da reunião, quando há como decidir qual. **Vincular automaticamente** vem ligado e se desliga no popup; **Desvincular** vale até o fim da sessão (revista em 02/12, a pedido do Kauan). | `activeTab` com injeção no clique, como no plano. Exigir sempre o clique em **Vincular esta aba**, como valeu até 02/12. | O script declarado sobrevive à recarga sem novo clique. Escolher o Firefox como origem e iniciar a gravação já é o gesto que manda gravar a reunião, e o clique a mais é um passo fácil de pular, que deixa o `.md` sem nomes. Nada é lido da página sem gravação, e a preferência volta ao clique. |
| D9 | Novo pedido de vínculo substitui o anterior. | Recusar enquanto houver vínculo. | Um clique resolve a troca de reunião. |
| D10 | Telas novas feitas direto em código e aprovadas por captura de tela. | Desenhar antes no Figma. | Velocidade, com a identidade já definida. |
| D11 | Front matter YAML no Markdown. | Apenas título e falas. | Útil no Segundo Cérebro e identifica a sessão dona do arquivo. |
| D12 | Somente o modo Local no piloto. | Três modos já no piloto. | API e Harness não estão no caminho crítico. |
| D13 | Sem isolamento por aba, gravar o Firefox inteiro com aviso no seletor **[Q1]**. | Exigir um perfil dedicado do Firefox, ou bloquear o Firefox. | Mantém o fluxo simples. Basta não tocar som em outras abas durante a call. |
| D14 | Sugestões acima do limiar entram direto no primeiro `.md` **[Q2]**. | Primeiro arquivo só com rótulos provisórios até a revisão. | Menos atrito. A revisão fica para os casos incertos. |
| D15 | A extensão envia o texto da legenda, ligado por padrão e desligável **[Q3]**. | Desligado por padrão, ou só nome e horário. | É o sinal mais forte de autoria, e o texto não sai do Mac. |
| D16 | Áudio apagado ao salvar ou dispensar a revisão, pendentes por 7 dias, **Manter áudio** desligado **[Q4]**. | Manter sempre, ou apagar logo após o primeiro arquivo. | Preserva a revisão com trechos de áudio sem acumular gravações. |
| D17 | Consultar e pedir a permissão do áudio do sistema pelo framework privado TCC (`TCCAccessPreflight`, `TCCAccessRequest`). | Descobrir só pela falha ou pelo silêncio do tap. | Não há API pública. Vale porque o app não vai para a loja (D2). Se os símbolos sumirem, a checagem de nível cobre. |
| D18 | Parakeet como segundo motor, escolhido em Configurações, com a Apple como padrão até as faixas reais da call (decisão do Kauan, 02/12). No ticket 31, o v3 deu lugar ao Ultra, com os termos preferidos. | Trocar o padrão já, ou esperar as faixas reais para mexer no motor. | A Apple reprova com 3 vozes sintéticas. O Parakeet já roda pelo FluidAudio do app, pesa 735 MB com o CTC e permite transcrever a mesma gravação pelos dois motores na call. Na voz sintética em pt-BR, o Ultra sem termos empata com o v3 nas quatro faixas curtas do roteiro (5,2% contra 4,9% de WER) e erra menos nas duas longas (3,0% a 3,1% contra 5,4% a 5,6%); os termos preferidos melhoram o acerto dos nomes. Pela regra da prova, o WhisperKit continua sendo o próximo se o Parakeet não passar em pt-BR real. |
| D19 | Organizar cada reunião com o Claude logo depois de salvar, pelo Claude Code do Mac (`claude -p`) logado na conta do Kauan, trocando o `.md` pela versão organizada (decisão do Kauan, 02/12). | Modo API com chave (Q5), ou só o conector MCP, em que o Claude lê quando se pede. | Automático e sem custo além do plano. A transcrição segue local, e sai só o texto. Vale por ser uso pessoal (D2). |
| D20 | Distribuir o Timbro a outras pessoas por uma página na Vercel (pasta `site/`): o app em `.zip` com assinatura ad hoc e sem notarização, com o passo **Abrir mesmo assim** explicado; a extensão como XPI assinado pela AMO sem listagem, e, para o Chrome e o Chromium, um zip para carregar sem compactação (ticket 20); os arquivos versionados em `site/downloads/`. **Organizar com o Claude** vem desligado para quem instala (decisão do Kauan, 02/12). | Developer ID e notarização; publicar na loja do Firefox; GitHub Releases. | Grátis e sem tornar o repositório público. A assinatura ad hoc não leva o nome nem o e-mail do certificado do Kauan. Desligada, a organização não manda reuniões de outras pessoas ao Claude sem elas escolherem. |
| D21 | Transcrição na nuvem opcional, pela AssemblyAI, desligada por padrão, com o motor local rodando como reserva (ticket 34, pedido do Kauan, que não vai usá-la agora). Região da União Europeia e `universal-2` por padrão. | Soniox, ElevenLabs ou Deepgram; ligada por padrão; só a nuvem, sem reserva. | A AssemblyAI tem pt-BR, separação de vozes e lista de termos no mesmo pedido. As duas faixas são cobradas por hora de áudio: cerca de US$ 0,32 por hora de reunião, ou US$ 0,42 com termos preferidos. A UE guarda o processamento na região e não usa os arquivos para treinar. |
| D22 | **Limpar a transcrição no Mac** com o modelo do Apple Intelligence, trecho a trecho e com conferência, só quando o Claude não organiza (ticket 42, pedido do Kauan a partir do estudo do VoxtMini). Vem **desligada**. | Vir ligada quando o modelo está disponível; só regras, sem modelo; outro modelo local baixado. | Sem rede, sem chave e sem download. Em 56 falas sintéticas, nada inventado chegou ao arquivo, mas o melhor pedido falhou em 12,5% e o escolhido em 17,9%, acima do limite de 1 em 20 para vir ligada; a falha que sobra é a autocorreção não aplicada (`docs/evidencias/42/medicoes.md`). |

## 15. Decisões de teste

Um bom teste observa comportamento externo: estados, arquivos, mensagens e Markdown. Ele não depende de detalhes internos. O ciclo é TDD (vermelho, verde, refatorar) nos módulos do núcleo e na extensão.

| Costura | Como o teste entra | O que observa |
|---|---|---|
| **Sessão → Markdown** (principal) | Dirige a Sessão pela interface pública com fonte, relógio, transcritor e diarizador falsos e uma pasta temporária. | Sequência de estados, manifesto, faixas, sinais aceitos e Markdown comparado com arquivo-ouro. Cobre pausa, lacuna, queda do processo, pasta indisponível, arquivo editado por fora e sinais em pausa. |
| **Contrato da ponte** | Fixtures JSON compartilhadas, válidas e inválidas, lidas pelos testes Swift e TypeScript. Testes de enquadramento com leitura parcial e limite de tamanho. | Mensagem aceita ou recusada e resposta produzida. |
| **Adaptador do Meet** | Fixtures de DOM anonimizadas da Prova B e mutações roteirizadas, com vitest e um DOM simulado. | Sinais emitidos. |
| **Atribuição com dados reais** | Replay dos turnos de diarização e sinais gravados na Prova B. | Precisão e cobertura de sugestão. O teste trava regressão. |

Fixtures de áudio são sintéticas, geradas com as vozes do comando `say` do macOS. Áudio e transcrição de reuniões reais não entram no repositório. Testes de interface no piloto são capturas de tela aprovadas por Kauan e um teste de fumaça que abre o app.

## 16. Critérios de aceite do piloto

1. Num Meet pelo Firefox com 3 pessoas, a gravação gera um `.md` com as falas de **Você** e dos participantes em ordem e com tempo, salvo na pasta escolhida sem interação extra.
2. Microfone e áudio remoto ficam em faixas distintas e alinhadas com erro de até 100 ms no início e no fim de uma sessão de 15 minutos.
3. As vozes remotas formam grupos separados. Uma renomeação na revisão chega a todas as falas do grupo e ao arquivo como nova versão.
4. Com a extensão vinculada, os nomes sugeridos atingem a meta de precisão definida pela Prova B, informada com a cobertura e o número de falas. Sem evidência suficiente, o arquivo mantém **Participante N**.
5. Sinais recebidos em pausa, de outra aba ou de vínculo encerrado não entram na sessão.
6. Com a extensão fechada ou desconectada, a gravação, a separação de vozes e a revisão manual continuam funcionando.
7. Uma chamada individual no WhatsApp gera o arquivo, e o nome informado uma vez vale para a chamada toda. Uma chamada em grupo gera grupos revisáveis.
8. Pausar três vezes produz um arquivo cujo tempo desconta as pausas.
9. Encerrar o app à força durante a gravação permite, ao reabrir, processar o que foi gravado.
10. Com a pasta de destino removida, o app permite escolher outra e salva sem reprocessar.
11. Com os modelos instalados e a rede desligada, o modo Local gera o arquivo.
12. App e extensão continuam funcionando depois de reiniciar o Firefox e o Mac.

## 17. Fora do escopo do piloto

Chrome e Chromium, modos API e Harness, importação da transcrição oficial do Meet pela REST API, captura de imagem e OCR, notarização e lojas, biblioteca de vozes entre sessões, transcrição ao vivo na tela (desde o ticket 28, o texto é feito durante a gravação, mas só aparece no arquivo), detecção automática de chamadas, várias sessões simultâneas e Macs Intel.

## 18. Perguntas em aberto

| # | Pergunta | Situação |
|---|---|---|
| Q1 | Se não houver isolamento por aba, o piloto grava todo o áudio do Firefox com aviso no seletor? | **Decidida em 01/12/2026:** sim (D13). |
| Q2 | Sugestões que passam no limiar entram direto no primeiro `.md`? | **Decidida em 01/12/2026:** sim. Grupos incertos ficam como **Participante N**, e a revisão é opcional (D14). |
| Q3 | A extensão pode enviar ao app o texto da legenda junto do nome? O dado não sai do Mac. | **Decidida em 01/12/2026:** sim, ligado por padrão e desligável (D15). |
| Q4 | O áudio é apagado quando a revisão é salva ou dispensada, com sessões pendentes guardadas por 7 dias e **Manter áudio** desligado por padrão? | **Decidida em 01/12/2026:** sim (D16). |
| Q5 | Formato do modo API, como compatível com OpenAI ou outro provedor. | **Decidida em 02/12/2026 (D19):** a organização automática usa o Claude Code logado na conta do Kauan (seção 11.1, ticket 24). A alternativa, para quem instala pela página, saiu no ticket 21: a Messages API da Anthropic, com a chave no Keychain e o Claude Opus 5.5 (estimativa de cerca de US$ 0,30 por uma reunião de 3h). Ela só organiza o texto; a transcrição na nuvem é outra escolha (ticket 34, D21). |
| Q6 | Contrato do Harness: nome, endereço, autenticação, dados aceitos, prazo e resposta. | **Decidida em 02/12/2026:** a IA chega primeiro por MCP. O Timbro expõe um servidor MCP local, só leitura, sobre as reuniões salvas, e o Claude Desktop ou o Claude Code, logados na conta do Kauan, o consomem. O Timbro não guarda chave nem login, e nada sai do Mac sem um pedido feito no app da IA. Ferramentas, formato e instalação ficam no ticket 22. |
