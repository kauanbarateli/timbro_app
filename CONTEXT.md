# Timbro · Glossário

Termos do domínio usados na especificação, nos tickets, na interface e no código. A coluna **No código** dá o nome a usar em identificadores Swift e TypeScript. A interface e os documentos usam o termo em português.

| Termo | No código | Significado |
|---|---|---|
| **Sessão** | `Session` | Uma gravação, do Iniciar ao arquivo salvo e revisado. Só existe uma ativa por vez. Tem uma pasta própria no Mac. |
| **Faixa** | `Track` | Um dos dois arquivos de áudio da sessão. A **faixa do microfone** tem a sua voz. A **faixa remota** tem o som do app da chamada. |
| **Origem** | `SourceApp` | O app cujo áudio vira a faixa remota, como Firefox ou WhatsApp. |
| **Escopo da captura** | `CaptureScope` | O que de fato entra na faixa remota: só o processo da aba do Meet, o app inteiro ou o sistema inteiro. Aparece no seletor antes de gravar. |
| **Linha do tempo** | `Timeline` | O tempo da gravação, sem contar as pausas. Todos os horários do Markdown e dos sinais são convertidos para ela. |
| **Pausa** | `Pause` | Intervalo em que nada é gravado e os sinais da extensão são descartados. |
| **Lacuna** | `Gap` | Trecho em que uma faixa deveria ter áudio e não teve, como dispositivo desconectado ou app da chamada fechado. Vira silêncio na faixa e nota no Markdown. |
| **Trecho** | `Segment` | Saída bruta do motor de transcrição: texto com início e fim. |
| **Transcrição durante a gravação** | `LiveTranscriber` / `StreamingTranscriber` | Com a Apple, cada faixa é transcrita enquanto grava; ao parar, só o que faltar sai do arquivo. O texto não aparece na tela. |
| **Parte salva** | `PartialTranscript` | Os trechos já finalizados de cada faixa, com a marca de até onde cobrem, guardados na sessão para a recuperação (`transcricao-parcial.json`). |
| **Vozes durante a gravação** | `LiveDiarizer` / `WindowDiarizer` | A faixa remota é separada em vozes enquanto grava, em janelas de alguns minutos; ao parar, só falta a última e ligar as vozes entre janelas (`VoiceLinker`). |
| **Janela de vozes** | `DiarizedWindow` | Um pedaço da faixa remota já separado: turnos e, de cada voz, uma impressão (um vetor que a identifica entre janelas). As prontas ficam em `vozes-parciais.json` até o documento sair. |
| **Transcrição na nuvem** | `CloudTranscriber` / `CloudRun` | Opcional e desligada por padrão (**Transcrever na nuvem**, em Configurações › Transcrição). Ao parar, as faixas vão à AssemblyAI, compactadas em AAC; o motor local é a reserva. A transcrição é apagada no serviço depois de baixada. |
| **Pedido na nuvem** | `CloudJob` / `CloudRecord` | O que se pede de uma faixa ao serviço. O envio, o identificador do pedido e o resultado de cada faixa ficam em `transcricao-na-nuvem.json`, para uma queda retomar o mesmo pedido; o que falta apagar lá fica em `nuvem-exclusoes.json` (`CloudDeletions`). |
| **Fala** | `Utterance` | Trecho contínuo atribuído a um falante. Vira uma linha do Markdown. |
| **Ouvido como** | `heardAs` / `TermAliases` | Grafias que o motor costuma escrever no lugar de um nome ou termo preferido, como em `Auralink (ouvido como Or Link)`. Depois de qualquer motor, cada uma vira o termo no documento e no `.md`, e a fala guarda a troca (`TermReplacement`). |
| **Grupo de voz** | `VoiceGroup` | Conjunto de falas da faixa remota que a diarização atribui à mesma voz. |
| **Rótulo provisório** | `provisionalLabel` | "Participante N", dado a um grupo de voz sem nome confirmado. A numeração segue a ordem da primeira fala. |
| **Você** | `Speaker.you` | Falante da faixa do microfone. Usa o nome configurado quando existir. |
| **Vínculo** | `Link` | Ligação entre uma aba do Meet e a sessão ativa. A extensão o cria sozinha quando a gravação começa com o Firefox como origem (**vínculo automático**, D8), ou ele nasce do clique em **Vincular esta aba**. Existe no máximo um por sessão. |
| **Sinal** | `Signal` | Evento observado pela extensão na aba vinculada: orador em destaque (`speaking`), legenda com nome (`caption`) ou lista de participantes (`participants`). |
| **Sugestão** | `Suggestion` | Nome proposto para um grupo de voz, com a contagem de falas que o sustentam e a origem dos sinais. |
| **Revisão** | `Review` | Etapa em que a pessoa confirma ou renomeia grupos e corrige falas isoladas. |
| **Transcrever de novo** | `Retranscription` / `RetranscriptionChoice` | Enquanto o áudio está no disco, outro motor ouve a mesma gravação: o texto vira a próxima versão, com as mesmas vozes e nomes (`Relinking`). É a escolha explícita de outro motor; o congelado na gravação não muda. |
| **Documento da sessão** | `SessionDocument` | Modelo com falantes, falas, lacunas e versão. O Markdown é sempre gerado a partir dele. |
| **Versão** | `version` | Cada Markdown salvo de uma sessão. A revisão e a organização geram novas versões. |
| **Organização** | `Organization` / `MeetingOrganizer` | A reunião salva reescrita pelo Claude: resumo, decisões, tarefas, assuntos e falas limpas (seção 11.1). A **versão organizada** substitui a da transcrição no arquivo. |
| **Quem organiza** | `OrganizationProvider` | **Claude Code do Mac** (padrão), logado no plano, ou **Chave da API da Anthropic**, pela Messages API. Nos dois, sai só o texto. |
| **Orientações** | `guidance` / `OrganizationGuidance` | Texto livre, em Configurações › Organização, que diz ao Claude o que destacar nos arquivos organizados. Vale para o conteúdo das seções, nunca para o formato. |
| **Seção extra** | `extraSections` | Título pedido pela pessoa, além de Resumo, Decisões e Tarefas, que sai no `.md` organizado antes da Transcrição. Sem nada a dizer, traz “Nenhum item registrado.” |
| **Limpeza no Mac** | `localCleanup` / `TranscriptCleaner`, `CleanupQueue` | Sem o Claude, o modelo do Apple Intelligence tira das falas as muletas, as repetições e as autocorreções, no próprio Mac (seção 11.2). Fala por fala, e só entra o que passa pela **conferência** (`CleanupGuard`); o resto fica como foi reconhecido. |
| **Ponte** | `Bridge` / `timbro-bridge` | Executável auxiliar que o navegador abre por Native Messaging e que repassa mensagens ao app por um socket local. |
| **Conector** | `ClaudeConnector` / `timbro-mcp` | Servidor MCP local e só de leitura sobre as reuniões salvas, que o Claude Desktop ou o Claude Code abrem. Em Configurações › Integrações ele é o **Conector do Claude**. |
| **Modo de processamento** | `ProcessingMode` | **Local** (padrão), **API** ou **Harness**. A **API** (ticket 21) só organiza o texto, e o **Harness** é o conector. A transcrição é local, a não ser com **Transcrição na nuvem** ligada, que não é um modo. Configurações não mostra o modo (ticket 35): a escolha da API fica em Organização, e o conector, em Integrações. |
| **Formato do ícone** | `IconStyle` | A forma do ícone flutuante, escolhida em Configurações › Ícone: **Redondo** (padrão), **Pílula**, **Quadrado**, **Orbe** ou **Timbro**. Os três primeiros são as formas clássicas; os outros dois são os ícones animados. |
| **Pose** | `IconPose` | O que o ícone flutuante mostra, uma por estado da sessão: repouso, gravando, pausado, processando, escrevendo, salvo e falha. Com **Reduzir Movimento**, cada pose é uma imagem fixa. |
| **Amplitude** | `IconAmplitude` | O nível de áudio da captura (`Session.levels`), em decibéis, medido numa escala que se adapta ao ambiente (o ruído e os picos dos últimos segundos, `IconAmplitudeScale`) e suavizado por um medidor (`IconAmplitudeMeter`) para mexer as barras, o orbe e o balão. Só a prévia da seção Ícone usa amplitude simulada (`SimulatedAmplitude`). |

## Termos a evitar

- "Speaker" ou "locutor" na interface. Use **falante**.
- "Chunk" para áudio. Use **trecho** para texto e **buffer** só dentro da captura.
- "Bot". O Timbro nunca entra na chamada.
