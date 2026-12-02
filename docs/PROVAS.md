# Timbro · Roteiro das provas técnicas

**Versão 0.1 · 01/12/2026.** As provas respondem o que a [especificação](ESPECIFICACAO.md) marca como **[prova]**. Cada uma tem um artefato descartável em `spikes/`, um roteiro curto e uma decisão por resultado. Os resultados vão para `docs/provas/RESULTADOS.md` com o modelo do fim deste arquivo.

## Ambiente de referência

| Item | Valor verificado em 01/12/2026 |
|---|---|
| Mac | Apple M5, 16 GB de memória, 337 GB livres |
| macOS | 27.2.1 (26B131) |
| Xcode | 27.2 (27B52), Swift 6.4.2. O `xcode-select` aponta para as Command Line Tools, então os comandos usam `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. |
| Firefox | 161.0 |
| WhatsApp | 26.46.74 |
| Chrome e Chromium | Não instalados. Fora das provas do piloto. |
| Node | 26.13.0, com npm e pnpm. `web-ext` entra como dependência de desenvolvimento. |

Os arquivos gravados ficam em `~/TimbroProvas/<prova>/<cenário>/`, fora do repositório. Avise todos os participantes das calls de teste de que a chamada será gravada.

| Prova | Precisa de você | Precisa de call real |
|---|---|---|
| A · Captura | Sim, para rodar os cenários e conceder permissões. | Sim: Meet com mais 1 pessoa e uma chamada no WhatsApp. |
| A2 · Motor local | Só para conferir uma amostra da transcrição. | Não. Usa as gravações da A e da B. |
| B · Identificação | Sim, para conduzir a call. | Sim: Meet com mais 2 pessoas, ou 2 dispositivos com contas diferentes. |

**Calls do dia a dia.** Há calls todos os dias. Os cenários naturais (A3, A4, A5, A8, B5, B7, B8, B9 e o piloto) podem rodar nelas, desde que os participantes sejam avisados da gravação. Os cenários que medem precisão contra uma referência (A1, A2, A6, B3, B4 e B6) pedem 15 minutos combinados com o roteiro lido, ou a anotação manual dos turnos de uma call natural.

## Prova A · Captura

**Pergunta.** Dá para gravar o microfone e o áudio do Meet no Firefox em faixas distintas e alinhadas, com pausa, e o que exatamente entra na faixa remota?

**Artefato.** `spikes/capture`: executável Swift de linha de comando.

```text
timbro-spike list
    Lista microfones e processos de áudio com bundle ID, PID e se estão tocando som agora.
timbro-spike record --mic <uid|default> --method <tap-app|tap-pid|sck> --source <bundle ID ou PID> --out <pasta> --minutes <n>
    Grava microfone.caf, remota.caf, linha-do-tempo.json (início, pausas, trocas de dispositivo, lacunas) e niveis.csv (RMS a cada 100 ms por faixa).
    Teclas: p pausa e continua, q encerra.
timbro-spike analyze <pasta>
    Duração de cada faixa, RMS por trecho e defasagem entre faixas por correlação cruzada de um bipe.
```

O executável roda pelo Terminal, então o macOS pede as permissões para o Terminal. Isso basta para a prova.

**Dados de teste.** O [roteiro falado](#roteiro-falado) e um bipe curto tocado pelo celular da outra pessoa no início e no fim de cada cenário. Para a música do cenário A3, qualquer vídeo com som contínuo.

**Identificar o processo do Meet.** Com o Meet tocando áudio e um vídeo tocando noutra aba, `timbro-spike list` mostra quais processos do Firefox estão tocando som. Dois processos distintos indicam que o tap por PID pode isolar a aba do Meet.

| Cenário | Passos | Resultado esperado | Medida |
|---|---|---|---|
| A1 · Meet com fones | Call de 2 pessoas no Firefox, com fones. 3 min do roteiro com `tap-app`, depois com `tap-pid` e com `sck`. | Sua voz só no microfone. A voz remota só na faixa remota. | Duração das faixas, voz cruzada audível (sim ou não). |
| A2 · Meet sem fones | Igual ao A1 com alto-falante. | A voz remota vaza para o microfone. O bipe aparece nas duas faixas. | Defasagem do bipe entre faixas e nível do vazamento em dB. |
| A3 · Outra aba com som | Durante a call, um vídeo toca noutra aba do Firefox. Repetir com cada método. | Registrar se o vídeo entra na faixa remota. | Por método: entra ou não, e RMS do vídeo com os participantes calados. |
| A4 · Chamada minimizada | Minimizar o Firefox e trocar de Space por 1 min. | A captura continua. | Lacuna registrada (sim ou não). |
| A5 · Troca de dispositivo | Trocar o microfone no meio, por exemplo do interno para fones Bluetooth, e trocar a saída de som. | A gravação continua e a troca vai para a linha do tempo. | Duração da lacuna e faixa que caiu. |
| A6 · Pausas | Pausar e continuar 3 vezes em 5 min. | Faixas com a mesma duração, igual ao tempo total menos as pausas. | Diferença de duração entre as faixas. |
| A7 · WhatsApp | Chamada individual no WhatsApp desktop com `tap-app` na origem `net.whatsapp.WhatsApp` ou com o método vencedor do A1. | Duas faixas válidas. | Iguais ao A1. |
| A8 · Sessão longa | 15 min de call com bipes no início e no fim. Se der, 60 min. | Deriva pequena. | Defasagem do bipe no início e no fim, memória e tamanho por minuto. |

**Resultado mínimo para seguir.** A1, A6 e A7 passam com algum método, e o A8 mostra defasagem de até 100 ms em 15 min.

**Decisão após o resultado.**

| Resultado | Decisão |
|---|---|
| `tap-pid` no processo do Meet deixa o vídeo de fora no A3 | Escopo padrão no Firefox: "só a aba do Meet". O seletor escolhe o processo que está tocando o áudio da reunião. |
| Só `tap-app` ou `sck` funcionam, com o vídeo entrando | Gravar o Firefox inteiro com aviso no seletor **[Q1]**. |
| Tap não captura o Firefox | Usar ScreenCaptureKit por app e conferir o A3 com ele. |
| Nenhum método por app funciona | Captura do sistema inteiro com seleção explícita e aviso. Reestimar. |
| Vazamento audível no A2 | Recomendar fones no painel e ativar a deduplicação de eco da especificação, seção 7. |
| Defasagem acima de 100 ms no A8 | Priorizar a correção de deriva no gravador no ticket 07. |
| Captura para no A4 | Registrar a limitação e avisar no painel. Reestimar. |

## Prova A2 · Motor local

**Pergunta.** Qual motor local transcreve pt-BR com qualidade e velocidade suficientes no M5 com 16 GB, e a diarização separa 3 vozes remotas?

**Artefato.** `spikes/engines`: executável que recebe uma faixa e roda cada candidato, gravando texto, tempo de processamento e pico de memória.

**Candidatos.**

1. Apple SpeechTranscriber. Antes de tudo, conferir em tempo de execução se `SpeechTranscriber.supportedLocales` contém pt-BR, comparando identificadores BCP 47. A lista pode vir vazia em alguns ambientes. [SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer)
2. WhisperKit com `large-v3-turbo` e um modelo menor para comparar velocidade.
3. Parakeet TDT v3 via FluidAudio. O português dele foi treinado principalmente com dados de Portugal. [Ficha do Parakeet v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3)
4. Diarização: FluidAudio na faixa remota da call de 3 pessoas da Prova B. [Diarização no FluidAudio](https://github.com/FluidInference/FluidAudio/blob/main/Documentation/Diarization/GettingStarted.md)

**Dados de teste.** Faixas do A1 e do A7 e a faixa remota da B3. A referência é o [roteiro falado](#roteiro-falado).

**Métricas.** WER com texto normalizado (minúsculas, sem pontuação). Acertos nos nomes e termos do roteiro. Fator de tempo real (tempo de processamento dividido pela duração do áudio). Pico de memória. Tamanho do modelo. Licença do código e dos pesos. Na diarização, número de grupos encontrados e porcentagem do tempo de fala no grupo certo.

**Resultado mínimo.** WER de até 15% no roteiro lido, fator de tempo real de até 0,3 (60 min processados em até 18 min) e 3 vozes em 3 grupos com pelo menos 85% do tempo de fala no grupo certo.

**Decisão.** Entre os motores que atingem o mínimo, vence o de menor dependência, nesta ordem: Apple, WhisperKit, Parakeet. Se nenhum atingir o WER, usar o WhisperKit com o maior modelo que caiba em tempo real 0,5 e registrar a perda. Se a diarização não atingir o mínimo, manter **Participante 1** para toda a faixa remota no piloto, com revisão por fala, e reestimar o ticket 09.

## Prova B · Identificação

**Pergunta.** Quais sinais de quem está falando o Meet expõe a uma extensão no Firefox, com que precisão, cobertura e atraso, e a ponte Native Messaging funciona com um host Swift?

**Artefato.** `spikes/meet-signals`:

- Extensão MV3 de prova, carregada como temporária por `web-ext run` ou `about:debugging`. O popup tem **Vincular esta aba** e **Salvar amostra do DOM**, que exporta a parte relevante da página com os nomes trocados por marcadores.
- Host nativo de prova em Swift que acrescenta cada mensagem recebida, com `receivedAt`, a `~/TimbroProvas/B/<cenário>/sinais.jsonl` e responde `link.ack`.
- `timbro-spike record` da Prova A rodando ao mesmo tempo, para medir o atraso entre o sinal e o início da fala na faixa remota.
- Rascunho do contrato v1 (esquema JSON e fixtures) da especificação, seção 8.2, ajustado ao que a prova mostrar.

**Dados de teste.** Call com 3 participantes: você, **Teste B** e **Teste C**, com nomes de exibição fixos. Cada pessoa lê o [roteiro falado](#roteiro-falado) na ordem anunciada. A verdade de referência é a ordem dos turnos mais o início de cada fala, marcado na faixa remota.

| Cenário | Passos | O que medir |
|---|---|---|
| B1 · Ponte | Registrar o host, abrir o Meet e clicar em **Vincular esta aba**. Repetir com o host sem conseguir falar com o app. | `hello` e `link.request` chegam ao host. O caso sem app retorna `app_closed`. Não precisa de call. |
| B2 · Censo do DOM | Com legendas desligadas e depois ligadas, nos layouts em grade e em destaque, salvar amostras do DOM. | Quais sinais existem: indicador de fala por bloco, legenda com nome, lista de participantes. Seletores estáveis. |
| B3 · Turnos roteirizados | 3 pessoas, 5 turnos cada de 8 a 15 s, mais 2 respostas curtas abaixo de 2 s e 1 trecho de 3 s com duas pessoas falando juntas. | Cobertura, precisão e atraso por tipo de sinal. |
| B4 · Legendas | Repetir metade do B3 com legendas ligadas e metade com elas desligadas. | Diferença de precisão e cobertura com e sem legenda. |
| B5 · Tela compartilhada | Teste B compartilha a tela durante 3 turnos. | Sinais continuam? Mudança de layout quebra seletores? |
| B6 · Nomes iguais | Teste C muda o nome de exibição para o mesmo de Teste B durante 3 turnos. | Como os sinais distinguem as duas pessoas. |
| B7 · Recarga | Recarregar a aba do Meet no meio da call. | O script volta, o vínculo é retomado e quanto tempo fica sem sinal. |
| B8 · Aba em segundo plano | Focar outra aba por 2 min e depois minimizar o Firefox por 2 min. | Sinais continuam e com que atraso. |
| B9 · Background ocioso | Deixar o vínculo aberto por 10 min sem interação. | O background e a porta nativa continuam vivos. |

**Métricas.** Medir separadamente:

- **Cobertura de sinal:** turnos de pelo menos 2 s com algum sinal de nome sobreposto, depois da correção de atraso, divididos pelo total de turnos.
- **Precisão de sinal:** sinais cujo nome é o da pessoa que estava falando, divididos pelo total de sinais de nome.
- **Atraso:** mediana e percentil 90 de `observedAt` menos o início real da fala.
- **Precisão de sugestão:** grupos de voz com sugestão correta divididos pelos grupos com sugestão, rodando a atribuição da especificação, seção 9, sobre a diarização da Prova A2.
- **Cobertura de sugestão:** tempo de fala remota em grupos com sugestão dividido pelo tempo total de fala remota.

Toda métrica vai acompanhada do número de turnos ou falas avaliados.

**Resultado mínimo.** A ponte funciona (B1). Pelo menos um tipo de sinal atinge 95% de precisão de sinal com atraso p90 de até 2 s, numa amostra de pelo menos 30 turnos.

**Decisão após o resultado.**

| Resultado | Decisão |
|---|---|
| Precisão de sugestão de pelo menos 95% | Sugestões ligadas e aplicadas direto no primeiro arquivo **[Q2]**. |
| Precisão de sugestão entre 80% e 95% | Sugestões aparecem só na revisão, sem entrar no primeiro arquivo. |
| Abaixo de 80% ou nenhum sinal de fala legível | Sugestões desligadas. A extensão envia só a lista de participantes, que vira opções de nome na revisão. O ticket 14 encolhe. |
| Legenda muito melhor que o orador em destaque | O popup recomenda ligar as legendas do Meet. O texto da legenda já vai ao app por padrão **[Q3]**. |
| Sinais param em segundo plano (B8) | O popup avisa para manter a aba do Meet aberta, e o app registra o trecho sem sinais. |
| Background suspenso com a porta aberta (B9) | Manter a porta viva com `ping` periódico e reconectar sozinho. |
| Recarga sem retomada (B7) | Retomada fica no ticket 12 como requisito, não como melhoria. |

## Roteiro falado

Cada pessoa lê seu turno quando chegar a vez. Os termos técnicos testam a transcrição.

| Turno | Pessoa | Texto |
|---|---|---|
| 1 | Você | Vamos começar a revisão do protótipo do Timbro. A ideia é gravar a reunião e salvar tudo em Markdown no Mac. |
| 2 | Teste B | Na semana passada fechamos o ícone flutuante e as quatro abas de configuração: Aparência, Arquivos, Integrações e Instruções. |
| 3 | Teste C | Eu ainda tenho dúvida sobre a extensão do Firefox. Ela consegue ler o nome de quem está falando no Meet? |
| 4 | Você | Essa é a prova de identificação. Se o sinal não for confiável, o arquivo sai com Participante 1 e Participante 2. |
| 5 | Teste B | Sim. |
| 6 | Teste C | E no WhatsApp a revisão é manual, certo? A gente escolhe o nome de cada voz depois da chamada. |
| 7 | Você | Certo. A revisão mostra um trecho de cada grupo e aplica o nome em todas as falas daquele grupo. |
| 8 | Teste B | Eu envio a primeira versão do protótipo amanhã, com o Orbe e o símbolo reagindo à amplitude real. |
| 9 | Teste C | Combinado. Eu reviso assim que receber e mando os ajustes pelo Figma. |
| 10 | Teste B e Teste C | Os dois falam ao mesmo tempo por cerca de 3 s, cada um repetindo a própria frase anterior. |
| 11 | Você | Último ponto: o modo local precisa funcionar sem internet depois que o modelo estiver baixado. |
| 12 | Teste C | Concordo. |
| 13 | Teste B | Fechado. Encerramos por aqui. |

Para a Prova A, com duas pessoas, você lê os turnos ímpares e a outra pessoa lê os pares.

## Modelo de registro

```md
## Prova A · <data> · <Mac e versões>

| Cenário | Método | Passou | Medida | Observação |
|---|---|---|---|---|
| A1 | tap-pid | sim | duração 180,02 s e 180,01 s | sem voz cruzada |

**Decisões:** <decisão e motivo>
**Muda a estimativa?** <sim ou não, e quanto>
```
