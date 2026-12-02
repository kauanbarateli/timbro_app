# Prova A2 · Resultados do motor local

**Status: parcial.** Rodada de madrugada, sem você, com **voz sintética**. WhisperKit (três modelos), Parakeet v3 e a diarização do FluidAudio estão medidos. O SpeechTranscriber da Apple foi medido em 02/12 às 07h, com você diante do Mac (não pediu permissão nenhuma). **Faltam** as faixas das calls reais e a conferência da amostra. A recomendação abaixo é **provisória**.

**Voz sintética é otimista.** A voz do `say` é limpa, regular e sem eco, sem sotaque, sem hesitação, sem codec de call e sem gente falando por cima. Os números daqui servem para **descartar o que claramente não serve** (o `small` do Whisper, por exemplo) e para medir **tempo, memória e tamanho**, que não dependem da voz. **A decisão final do motor e da diarização sai das faixas reais das calls** (cenários A1 a A8 da Prova A e a faixa remota da B3), com a transcrição de referência conferida à mão. Nenhum WER ou porcentagem de diarização desta página vale como resultado da prova.

O executável é `spikes/engines` (`timbro-engines`). O que rodar de manhã e nas calls está em [spikes/engines/ROTEIRO.md](../../spikes/engines/ROTEIRO.md). Resultados brutos (JSON, textos, logs) em `~/TimbroProvas/A2/`, fora do git.

## Recomendação provisória

**Motor de transcrição.** Pela regra da prova, a ordem é Apple, WhisperKit, Parakeet, e o primeiro que passar vence.

1. **A Apple não passou nas faixas de 3 vozes.** Com uma voz, fica entre 6,7% e 10,1% de WER. Com três, vai a 17,2% e 20,1%, acima do limite de 15%. O motivo são as omissões: ela some com falas inteiras das vozes secundárias ("Combinado. Eu reviso…", "Concordo. Fechado."). A faixa remota de uma call tem várias vozes, e a voz sintética é o caso otimista. Ela continua no app até a troca, porque é rápida (1 hora em 26 s), não baixa nada e passa com uma voz. A decisão final segue esperando as faixas reais.
2. **Pela regra, o próximo é o WhisperKit com `large-v3-v20240930_turbo`** (o modelo completo, 1,6 GB no disco). Passou folgado em tudo nesta rodada: WER de 3,0% a 5,9%, fator de tempo real 0,05 (1 hora de áudio em 3 min), erros concentrados em nomes e termos em inglês. Escolho o completo, e não o quantizado de 632 MB, porque nas faixas limpas os dois empatam, mas numa rodada que saiu errada por acidente (ver seção 6) o completo perdeu bem menos (25% contra 38%). Ficou um indício de que o quantizado degrada mais em áudio ruim, que é o que uma call de verdade tem. Vale confirmar nas faixas reais; se empatar, o quantizado economiza 1 GB de disco.
3. **Parakeet v3 fica como reserva leve.** É a opção mais rápida (fator 0,002, 1 hora em 8 s) e a mais econômica (modelo de 469 MB), com WER de 2,4% a 7,7%. Foi o mais sensível ao ruído (7,7% contra 5,9% na faixa de 3 vozes com ruído) e só foi testado com voz sintética. A ficha do modelo diz que o português do treino vem principalmente de Portugal, e isso só se mede com pt-BR real. **Decisão de 02/12:** o Parakeet entrou no app como segundo motor, escolhido em Configurações, com a Apple como padrão (ticket 23, D18 da especificação). Assim a mesma gravação da call pode ser transcrita pelos dois. O WER do app sobre as faixas sintéticas é igual ao daqui.
4. **`whisperkit small` está descartado:** 15,5% de WER na faixa longa (141 palavras omitidas), 14,2% com ruído e só 11 a 15 dos 18 nomes e termos.

**Diarização.** **FluidAudio offline** (segmentação Pyannote Community-1, embeddings WeSpeaker, agrupamento VBx). Com 3 vozes sintéticas distintas achou **exatamente 3 grupos** e pôs **89,8%** do tempo de fala no grupo certo (mínimo 85%), com 1 grupo na faixa de 1 voz (11 trechos, 10 min e 1 hora também em 1 grupo). **Nenhum segundo de fala foi para o falante errado**: os 10,2% restantes ficaram **sem grupo**, e são os dois turnos mais curtos ("Sim.", 0,8 s, e "Fechado.", 1,1 s) mais as bordas encurtadas dos outros. É um desempenho de piso: as três vozes sintéticas são muito diferentes entre si, e a call real tem vozes parecidas, microfone ruim e codec. **Fica provisória até a call de 3 pessoas.** Se a diarização real ficar abaixo de 85%, vale o plano da prova: **Participante 1** para toda a faixa remota, com revisão por fala, e reestimar o ticket 09.

**O que isso muda nos outros tickets.**

- **05 (microfone para Markdown).** Nada muda: continua com a Apple. Se o WhisperKit entrar, o app precisa de um passo de "preparar o modelo" na primeira vez (a primeira carga levou **2,5 min**, com o download de 1,6 GB e a compilação do Core ML; depois, **7 a 8 s** a cada abertura do modelo).
- **09 (separar participantes).** A atribuição precisa aceitar fala **sem grupo** (turnos de menos de uns 1,2 s, as interjeições tipo "sim" e "certo") e **dois grupos ao mesmo tempo** (a diarização marcou os dois falantes no trecho de sobreposição). Esses casos entram na revisão em vez de herdar um nome à força.
- **Memória.** Em 16 GB cabem com folga, em sequência: diarização (até 0,9 GB de pico em 1 hora) e WhisperKit completo (1,9 GB de variação de memória do sistema). Não rodar os dois ao mesmo tempo.

## Prova A2 · 02/12/2026 · MacBook Air M5, 16 GB, macOS 27.2.1, Xcode 27.2, Swift 6.4.2 · WhisperKit 1.1.1, FluidAudio 0.18.5

### 1. Como foi medido

**Faixas sintéticas** (`scripts/gerar-audio.py`), todas a partir do [roteiro falado](../PROVAS.md#roteiro-falado), em CAF de 16 kHz mono, com as vozes pt-BR do `say`: Luciana (Você), Eddy (Teste B) e Grandma (Teste C).

| Faixa | Duração | O que é |
|---|---|---|
| `1voz` | 79,0 s | Os 12 turnos lidos pela Luciana. |
| `3vozes` | 77,2 s | Os mesmos turnos, alternando entre as 3 vozes, com pausas de 0,35 a 0,9 s. Gabarito de quem fala quando em `3vozes.verdade.json`. |
| `1voz-ruido`, `3vozes-ruido` | iguais | As anteriores com ruído de sala (marrom, 15 dB abaixo da fala) e corte de agudos em 6 kHz. |
| `3vozes-sobreposicao` | 80,9 s | A `3vozes` com o turno 10 no meio: B e C falam juntos por 3 s. |
| `longa` | 625,5 s | A `1voz` repetida 8 vezes. |
| `hora` | 3753,2 s | A `longa` repetida 6 vezes (`scripts/gerar-hora.py`). |

**Métricas.**

- **WER:** distância de edição entre palavras, com texto normalizado (minúsculas, sem pontuação, acentos mantidos, números de 0 a 99 por extenso). Referência é o texto do roteiro. Mostro S/D/I (substituições, remoções, inserções).
- **Nomes e termos:** 18 ocorrências na referência (Timbro, Markdown, Mac, Aparência, Arquivos, Integrações, Instruções, Firefox, Meet, WhatsApp, Orbe, Participante 1 e 2, Figma, protótipo, ícone flutuante, modo local). Conta quantas aparecem no texto reconhecido, sem diferenciar acento.
- **Fator de tempo real:** tempo de processamento dividido pela duração do áudio, **com o modelo já carregado e compilado** (segunda passada nas faixas curtas; passada única nas longas, depois de o modelo estar no cache). A carga fria é mostrada à parte.
- **Memória:** duas medidas por execução, cada motor em um processo só. **Pico do processo** (`phys_footprint`, o que o Monitor de Atividade chama de Memória, amostrado a cada 50 ms) e **variação do sistema** (aumento máximo da memória em uso no Mac inteiro: memória de apps mais fixa mais comprimida). A segunda existe porque o Core ML carrega parte do modelo **fora do processo**, e o pico do processo sozinho engana (190 MB para um modelo de 624 MB). A variação do sistema é **só indicativa**: soma o ruído de outros apps e, em alguns casos, não enxerga pesos mapeados de arquivo (o `small` deu +18 MB, valor que não confio).
- **Diarização:** quadros de 10 ms, trechos em que mais de um falante de referência fala ficam **fora da conta**, correspondência um a um entre falantes e grupos que maximiza o tempo certo. "Fala no grupo certo" = tempo no grupo certo dividido pelo tempo de fala avaliado (69,2 s nas faixas de 3 vozes).

**Configuração dos motores.** WhisperKit: idioma forçado em pt, temperatura 0, sem prompt de vocabulário, sem VAD. Parakeet v3: sem dica de idioma. Ambos com a configuração padrão. A Apple: `SpeechTranscriber` em pt-BR, só resultados finais.

### 2. Transcrição

WER e, entre parênteses, nomes e termos reconhecidos (de 18 nas faixas curtas, de 144 na `longa` e de 864 na `hora`).

| Motor e modelo | `1voz` | `1voz-ruido` | `3vozes` | `3vozes-ruido` | `longa` | `hora` |
|---|---|---|---|---|---|---|
| WhisperKit `large-v3-v20240930_turbo` | 4,1% (15) | 4,1% (15) | 4,7% (15) | 5,9% (15) | 3,2% (121) | 3,0% (727) |
| WhisperKit `large-v3-v20240930_turbo_632MB` | 2,4% (17) | 5,3% (14) | 5,9% (15) | 5,9% (15) | 2,7% (130) | não rodou |
| WhisperKit `small` | 4,7% (15) | 5,3% (15) | 8,9% (12) | 14,2% (11) | **15,5%** (107) | não rodou |
| Parakeet v3 | 4,7% (16) | 2,4% (16) | 4,7% (15) | 7,7% (13) | 5,6% (130) | 5,4% (773) |
| Apple SpeechTranscriber | 7,7% (14) | 10,1% (13) | **17,2%** (11) | **20,1%** (8) | 7,1% (108) | 6,7% (668) |

- **Mínimo da prova (WER ≤ 15%):** passam WhisperKit completo, WhisperKit quantizado e Parakeet em todas as faixas. A Apple falha nas duas faixas de 3 vozes (17,2% e 20,1%), e o `small` falha na `longa` (15,5%) e passa raspando com ruído (14,2%).
- **As diferenças de 1 a 3 pontos entre os modelos grandes estão no ruído** da amostra (a transcrição de referência tem só 169 palavras nas faixas curtas, e 1 palavra são 0,6 ponto). Não dá para ordenar WhisperKit completo, quantizado e Parakeet por WER com estes dados. O que os separa é tempo, memória e peso, na seção 3.
- **Nomes e termos são o ponto fraco de todos.** Erram, sempre ou quase: **Markdown** (saiu "EmarskDome", "maskdown", "mask done"), **Meet** ("Mac", "MET", "match") e **Orbe** ("orb", "org"). Nos modelos menores e com ruído, erram também Figma, Firefox, WhatsApp e "ícone flutuante". O quantizado de 632 MB acertou Markdown e Orbe na `1voz`, o que explica os 17 de 18 dele ali, mas não repetiu nas outras faixas. O motor da Apple e o viés de vocabulário (prompt do Whisper, contexto da Apple) ainda não foram testados e são o caminho natural para melhorar isso.
- **A `longa` repete o mesmo texto 8 vezes**, então a contagem de termos nela (144) é a da `1voz` multiplicada por 8; o que ela mede é estabilidade em áudio comprido, não vocabulário novo. O Parakeet teve 35 inserções na `longa` e 188 na `hora` (5,4%), contra 12 e 56 do WhisperKit.

### 3. Tempo, memória e tamanho

| Motor e modelo | Modelo no disco | Carga fria (1ª vez: download e compilação) | Carga com cache | Fator de tempo real (`hora`) | 1 hora de áudio em | Pico do processo | Variação do sistema |
|---|---|---|---|---|---|---|---|
| WhisperKit `large-v3-v20240930_turbo` | 1584 MB | 151 s | 7 a 8 s | 0,048 | 179 s | 489 MB | +1875 MB |
| WhisperKit `large-v3-v20240930_turbo_632MB` | 624 MB | 163 s | 8 a 9 s | 0,047 (`longa`) | cerca de 3 min | 190 MB (`longa`) | +1603 MB (`longa`) |
| WhisperKit `small` | 479 MB | 51 s | 6 a 7 s | 0,047 (`longa`) | cerca de 3 min | 142 MB (`longa`) | +18 MB (`longa`, não confio) |
| Parakeet v3 | 469 MB | 46 s | 0,1 a 0,2 s | 0,002 | 8 s | 294 MB | 0 a +414 MB |
| Diarização offline | 21 MB | 20 s | 0,2 s | 0,003 | 12 s | 863 MB | +690 MB (`longa`) |
| Apple SpeechTranscriber | do sistema (0 MB) | 0 s | 0 s | 0,007 | 26 s | 236 MB | +1188 MB |

- **Mínimo da prova (fator ≤ 0,3, 60 min em até 18 min):** todos passam por uma margem enorme. O WhisperKit completo processa 1 hora em 3 min (0,05, seis vezes abaixo do limite).
- **Pico de memória de processo na primeira carga** (compilação do Core ML): 792 MB no completo, 750 MB no quantizado, 509 MB no `small`. Em uso normal cai para 150 a 490 MB.
- O pico residente de 700 MB que o `hora` mostra para os dois motores vem do **meu carregador de áudio**, que mantém três cópias da faixa inteira (3 × 240 MB). O app real lê em pedaços e não terá isso.
- A variação do sistema do Parakeet na `hora` deu 0 MB, o que mostra o limite dessa medida: ela rodou logo depois do WhisperKit, com o sistema em outro estado. A rodada da `longa` deu +414 MB. Conclusão: o Parakeet fica abaixo de meio GB e o WhisperKit completo perto de 1,8 GB, com incerteza de uns 300 MB.
- **A diarização pesa 673 MB no pico em faixas curtas e 770 a 863 MB em 10 min a 1 hora**, quase todo do próprio processo (o modelo em disco tem só 21 MB). O crescimento de 10 min para 1 hora é pequeno (93 MB); o teto com 2 ou 3 horas não foi medido.
- A **carga fria** do WhisperKit completo inclui o download de 1,6 GB (a uns 30 MB/s, cerca de 1 min). O quantizado, que baixa só 0,6 GB, levou ainda mais (163 s), então a compilação do Core ML para o Neural Engine, feita uma vez, passa de 1,5 min nos dois.

### 4. Diarização

Diarização offline do FluidAudio, `timbro-engines diarize`, pontuada com `score-diar`.

| Faixa | Grupos achados (de 3 vozes) | Fala no grupo certo | Observação |
|---|---|---|---|
| `3vozes` | 3 (todos com mais de 1 s) | **89,8%** de 69,2 s | Voz→S1, Teste B→S2, Teste C→S3. |
| `3vozes-ruido` | 3 | **89,8%** de 69,2 s | O ruído não mudou nada. |
| `3vozes-sobreposicao` | 3 | **89,9%** de 69,2 s | O trecho em que B e C falam juntos (3 s) fica fora da conta. |
| `1voz` (80 s), `longa` (10 min), `hora` (1 h) | 1 | | Uma voz não foi dividida em vários grupos. |

- **Por turno** (`3vozes`): cobertura de 72% a 98% em todos os turnos de 2,6 s ou mais, **sempre no grupo certo**. Os turnos 5 ("Sim.", 0,8 s) e 12 ("Fechado.", 1,1 s) ficaram com **0% de cobertura**. Dos 7,0 s de fala sem grupo (10,2% do avaliado), 1,9 s são esses dois turnos e o resto são bordas encurtadas (o turno 9, de 4,9 s, teve 72%). Nenhum segundo foi para o falante errado.
- **Sobreposição:** no trecho de 3 s em que B e C falam ao mesmo tempo a diarização devolveu **dois trechos simultâneos** (S3 e S2), ou seja, ela vê os dois falantes. Os turnos ao redor continuaram nos grupos certos.
- Uma faixa de só 4 s com as duas vozes juntas (`sobreposicao.caf`) devolveu "nenhuma fala detectada": a diarização offline não serve para trechos tão curtos. Numa call real o trecho é a faixa remota inteira.
- **Não medido:** vozes parecidas (duas mulheres, dois homens), mais de 3 pessoas, voz que entra no meio, call com codec e eco. É por aí que a porcentagem real deve cair, e a call de 3 pessoas é o teste.
- **Alternativas do mesmo pacote, sem rodar:** LS-EEND (até 10 falantes, em fluxo) e Sortformer (até 4 falantes, mais estável, "às vezes perde fala"). Só entram se a diarização offline falhar nas calls reais.

### 5. Licenças

| Componente | Código | Pesos | O que isso exige |
|---|---|---|---|
| Apple SpeechTranscriber | Framework do macOS | Modelo de idioma do sistema | Sem licença à parte. O app não distribui os pesos. |
| WhisperKit 1.1.1 (Argmax) | MIT | `argmaxinc/whisperkit-coreml`: MIT, conversão do Whisper da OpenAI (`openai/whisper-large-v3-turbo`, MIT) | Manter o aviso de copyright. |
| Parakeet TDT 0,6B v3 via FluidAudio 0.18.5 | FluidAudio: Apache-2.0 | `FluidInference/parakeet-tdt-0.6b-v3-coreml`: **CC-BY-4.0** (modelo de origem `nvidia/parakeet-tdt-0.6b-v3`, também CC-BY-4.0) | **Atribuição** à NVIDIA e à Fluid Inference, num aviso no app. |
| Diarização offline (FluidAudio 0.18.5) | Apache-2.0 | `FluidInference/speaker-diarization-coreml`, cartão com licença "other", **por artefato**: os da Community-1 em **CC-BY-4.0** (pyannote, WeSpeaker, BUT Speech@FIT, Fluid Inference); os da geração antiga seguem pyannote segmentation-3.0 (MIT) e WeSpeaker (CC-BY-4.0) | **Atribuição** aos autores dos modelos, num aviso no app. |

Todas permitem uso pessoal e comercial. As licenças dos pesos foram lidas nos metadados públicos do Hugging Face em 02/12/2026; a divisão por artefato da diarização vem da documentação do FluidAudio e do cartão do modelo, e vale conferir o aviso exato antes de publicar o app. Para um app pessoal, o único custo é manter uma tela de "Licenças" com as atribuições.

### 6. Limites desta rodada

- **Voz sintética.** Ver o início da página. Os 2 a 6% de WER aqui não são a taxa que se espera de voz humana em call.
- **A Apple foi medida só com voz sintética**, nas mesmas faixas dos outros motores, em 02/12 às 07h. O macOS não pediu Reconhecimento de Fala. Os S/D/I mostram o padrão: 10/18/1 na `3vozes` e 23/11/0 com ruído, contra no máximo 2 omissões dos outros motores.
- **Defeito do gerador, achado e corrigido.** A primeira versão da `3vozes` usou os nomes soltos `Eddy` e `Grandma`, que o `say` resolve para outro idioma. Duas das três vozes falavam português com voz de outro idioma e o WER saiu de 25% a 66%. Corrigido para o nome completo com idioma (`Eddy (Português (Brasil))`), com uma conferência no gerador que recusa voz que não seja pt-BR, e os resultados de 3 vozes foram refeitos. Aquele resultado errado ficou, por acaso, como um teste de áudio ruim (fala em português com voz estrangeira): o completo teve 24,9%, o quantizado 37,9%, o Parakeet 43,2% e o `small` 65,7%. **Não é um teste controlado**, só um indício de que o modelo completo aguenta mais áudio difícil. Os arquivos estão em `~/TimbroProvas/A2/resultados/descartados-voz-errada/`.
- **Uma amostra pequena.** São 169 palavras por faixa curta e 12 turnos. Diferenças de 1 a 3 pontos de WER não significam nada.
- **Não testado:** Parakeet `ultra` (variante do mesmo modelo, listada no FluidAudio), viés de vocabulário, Core ML em outras máquinas, mais de uma hora de áudio.

### 7. O que falta para fechar a prova

1. **Apple SpeechTranscriber nas faixas reais** (as sintéticas já foram medidas).
2. **Faixas reais** da Prova A (A1 a A8, remota e microfone) com a transcrição de referência do trecho lido, repetindo WhisperKit completo, Parakeet e Apple. Ver [ROTEIRO.md](../../spikes/engines/ROTEIRO.md#4-repetir-nas-faixas-reais-a-decisão).
3. **Diarização na call de 3 pessoas** (faixa remota da B3), com o gabarito de quem falou quando.
4. **Amostra da transcrição vencedora conferida por você.**
5. **Decisão na especificação, seção 7** (D5 é da Prova A; a escolha do motor vai na seção 7). Esta página não altera a especificação.
