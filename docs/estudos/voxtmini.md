# Estudo: a transcrição do VoxtMini comparada à do Timbro

05/12/2026. Fonte: [hehehai/VoxtMini](https://github.com/hehehai/VoxtMini), commit `bf501a6` (0.1.0-beta.12). Li o código e a documentação sem compilar nem rodar nada. O Timbro de referência é a `main` em `3d94a4f`.

## 1. Resumo

O VoxtMini é um app de **ditado**: a pessoa aperta um atalho, fala de alguns segundos a uns dois minutos, e o texto limpo é colado onde está o cursor. O Timbro é um **gravador de reunião**: grava duas faixas (microfone e áudio do app da reunião) por horas, separa quem falou e entrega um Markdown.

Por isso quase tudo no VoxtMini serve a dois objetivos: responder rápido em frases curtas e limpar a fala com um modelo de linguagem que roda no Mac. Ele não separa falantes, não lida com duas fontes e não foi feito para uma hora de áudio.

Quatro coisas dele servem ao Timbro:

- **Cuidado com o áudio antes do motor:** filtro, nivelamento e corte de silêncio, aplicados numa cópia, nunca na gravação guardada.
- **Dicionário completo:** os termos vão ao motor, os apelidos "ouvido como" corrigem o texto depois e há uma guarda contra termos inventados.
- **Avaliação versionada:** cada ajuste de motor foi decidido com números.
- **Limpeza da fala sem nuvem obrigatória.**

## 2. Como o VoxtMini transcreve

### 2.1 Arquitetura

- **App:** em Go, sobre o framework MyGo.
- **Ajudante em Swift (`voxtmini-helper`):** captura o microfone (PCM16 mono a 16 kHz), cuida dos atalhos, roda o Apple Speech e cola o texto.
- **Motores locais:** rodam em servidores C++ sobre MLX (`sglang-omni`), um processo por modelo, falando por HTTP e WebSocket em loopback. Cada abertura recebe um token aleatório pelo stdin, e o servidor recusa pedidos sem ele ou vindos de página web.
- **Modelos de linguagem:** rodam num terceiro processo (`voxtmini-llm`, MLX e llama.cpp).

### 2.2 A cadeia do áudio (`internal/dsp`, `internal/vad`)

A ordem é captura → passa-altas → detecção de voz → nível → corte (arquivo) ou porta (ao vivo) → motor. A gravação guardada no histórico é sempre a original.

- **Passa-altas:** Butterworth de 4ª ordem em 80 Hz. Atenua −16 dB em 50 Hz e −10 dB em 60 Hz, e não mexe em nada acima de 200 Hz. Tira o zumbido da rede elétrica e o ronco antes da detecção de voz, para eles não levantarem o piso de ruído.
- **Detecção de voz em duas camadas:**
  - Um detector de energia com piso de ruído adaptativo (quadros de 20 ms). A fala só começa com 60 ms acima do piso, o que rejeita clique de teclado; há histerese e 300 ms de cauda.
  - O Silero VAD v6, como modelo.
  - A detecção roda no áudio filtrado e no original, e vale como fala o que qualquer uma achar: o filtro só pode fazer guardar mais.
  - É conservadora de propósito. Mandar um segundo de silêncio custa pouco; cortar a primeira sílaba custa uma palavra errada.
- **Nivelamento:**
  - Fala abaixo de −23 dBFS sobe até lá, no máximo +12 dB, sem levantar o ruído acima de −50 dBFS. Fala acima de −12 dBFS desce, no máximo −6 dB.
  - No arquivo é um ganho só. Ao vivo, o ganho segue a fala e fica parado no silêncio, para não subir em cima do ruído.
- **Limitador:** de pico, em −1 dBFS.
- **Corte de silêncio no arquivo (`Compact`):** tira o silêncio do começo e do fim, e encurta pausas de mais de 1 s para 400 ms. Pausas curtas ficam, porque carregam ritmo e pontuação. Cada corte leva 4 ms de rampa para não estalar. **Sem fala nenhuma, nada vai ao motor.**
- **Porta ao vivo (`Gate`):** segura o silêncio inicial e solta quando a fala começa, levando junto um pequeno trecho de antes.

### 2.3 Motores

- **Qwen3-ASR 1.7B 8-bit** é o padrão. Erra 2,6% no conjunto de avaliação dele e leva 0,65 s, na mediana, para um trecho de 6,5 s.
- **Qwen3-ASR 0.6B 4-bit** é a versão rápida: erra 6,0% e leva 0,22 s.
- **Whisper large-v3-turbo, large-v3 e small** são experimentais e só transcrevem arquivos, em janelas de 30 s cortadas num momento quieto.
- **Apple Speech** roda pelo ajudante.
- **Serviços remotos** são opcionais, escolhidos por recurso, com a chave no Keychain:
  - OpenAI (upload e Realtime), Doubao, Aliyun, Gemini (Live e por arquivo), StepFun, Z.ai e Xiaomi MiMo;
  - também um servidor próprio na rede local ou no Tailscale. Endereço público em `http://` é recusado, e o nome é conferido na hora de conectar.
  - "Automático" nunca escolhe um serviço remoto.

### 2.4 Ao vivo e por arquivo

- **Durante a gravação:** um WebSocket devolve o texto parcial mais ou menos uma vez por segundo.
- **Ao parar:** **o resultado por arquivo é o que vale.** O áudio inteiro é reconhecido de novo, agora com o dicionário como contexto, e o texto ao vivo é só uma prévia.
- **Ditado longo:** passado um limite, o áudio é reconhecido em pedaços em segundo plano. Cada pedaço termina no meio da pausa mais longa que o Silero achar, para que ao parar só sobre o resto.
- **Pedido por arquivo:**
  - leva a dica de idioma;
  - leva os termos do dicionário, um por linha, os mais recentes primeiro (até 500 termos e 8 000 caracteres; no modelo rápido, só 30);
  - tem um limite de tokens proporcional ao tamanho do áudio;
  - áudio de mais de 60 s é cortado no trecho mais quieto de 100 ms, com o idioma do primeiro pedaço imposto aos outros.
- **Dica de idioma, decidida com números:** o idioma principal da pessoa vai sempre como dica. Sem dica, um ditado misto que começava em inglês saiu com 60% de erro, porque o modelo traduziu todo o chinês para inglês.

### 2.5 Dicionário (`internal/dict`, `internal/omni/echo.go`)

- **Termos:** vão ao motor como contexto e, depois, como glossário ao modelo de linguagem.
- **Apelidos ("ouvido como"):**
  - O termo "Auralink" tem o apelido "Or Link", que é o que o motor escreve; a troca acontece no texto reconhecido.
  - Em escrita latina vale só a palavra inteira, sem diferença de maiúsculas, com qualquer quantidade de espaços. Ganha o apelido mais longo, e um termo já escrito certo não muda.
  - O histórico guarda o texto como foi reconhecido e o que foi trocado.
- **Guarda contra o eco do dicionário:**
  - Em áudio sem fala, o Qwen3-ASR escreve o próprio contexto: um ditado real terminou em "Voxt, Omni, SGLang.", três termos que ninguém disse.
  - A correção: quando o texto termina numa frase feita só de termos, o mesmo áudio é reconhecido de novo sem contexto, e saem os termos que essa segunda versão não tem.
  - Medido: o eco caiu de 32 em 32 tentativas para 0 em 32, sem mudar nenhum texto com fala.
- **O que o dicionário vale, medido:**
  - O modelo padrão escreveu certo 10 dos 11 termos da pessoa com o dicionário, contra 1 sem ele.
  - O erro geral caiu de 7,7% para 3,1–4,4%.
  - Com 130 termos, o pedido demora o dobro; por isso o modelo rápido recebe só os 30 mais recentes.

### 2.6 Limpeza com modelo de linguagem

- **Modelos:** Qwen3.5 4B ou 2B no Mac, o Apple Intelligence ou um serviço remoto.
- **O que faz:** tira "é", "hum" e "tipo", aplica as autocorreções ("terça, não, quarta" vira "quarta") e pontua.
- **Como pede:**
  - um exemplo de fala e sua resposta limpa vai antes, como conversa anterior;
  - a fala vai em partes quando passa de 300 caracteres ou muda de idioma;
  - há prazos de progresso: 15 s para o primeiro token e 5 s entre tokens.
- **Falhas:** se uma parte falha, fica o texto reconhecido, com aviso.
- **Regras por app ou site:** no Slack, por exemplo, tudo em minúsculas e sem ponto final.
- **Cache do prompt:** a regra do glossário fica fixa no prompt de sistema, e os termos citados vão num bloco no começo da mensagem. Com 130 termos, o primeiro token caiu de 2,4 s para 0,5 s.

### 2.7 Resto do caminho

- **Entrega:** cola no app da frente e confere se o campo mudou. Se não mudou, o texto fica na área de transferência e num cartão.
- **Histórico:** em SQLite com busca, com a gravação guardada, **Tentar de novo** e perguntas de acompanhamento sobre uma entrada.
- **Modelos:**
  - catálogo com a revisão do Hugging Face fixada e SHA-256, mais um espelho para download;
  - uma biblioteca compartilhada com outros apps do mesmo autor;
  - o modelo é descarregado depois de 10 minutos ocioso, há um orçamento de memória entre os apps e um aviso de memória curta.
- **Avaliação (`docs/eval.md`):**
  - **Material:** 29 clipes sintéticos (Qwen3-TTS, 169 s) e 2 longos, todos versionados.
  - **Erro:** normalizado (números por extenso, maiúsculas, pontuação e "hum" fora).
  - **Termos:** quantos termos saíram escritos certo.
  - **Limpeza:** sobrou "hum"? perdeu uma autocorreção? inventou palavras? trocou de idioma? copiou o exemplo?
  - **Tempos** e uma regressão rápida.
  - Cada decisão de ajuste está escrita ao lado dos números que a justificaram.

## 3. Diferenças principais

| Tema | VoxtMini | Timbro |
|---|---|---|
| Uso | Ditado curto colado no cursor | Reunião longa, Markdown numa pasta |
| Fontes | Um microfone | Microfone e áudio do app da reunião, alinhados no tempo |
| Quem falou | Não tem | Vozes separadas durante a gravação (T33), revisão de falantes (T10) e nomes do Meet (T14) |
| Motor local | Qwen3-ASR (MLX), Whisper, Apple | Apple ao vivo (T28) e Parakeet Ultra por arquivo (T31, FluidAudio) |
| Ao vivo | Prévia; ao parar, refaz tudo por arquivo (8,6 s de espera para 100 s de fala) | O texto ao vivo já é o final, com pontos de salvamento; espera de 1–2 s ao parar |
| Nuvem | Sete serviços por recurso, mais servidor na rede local | AssemblyAI na UE, desligada por padrão (T34) |
| Áudio antes do motor | Passa-altas, detecção de voz, nivelamento, limitador, corte de silêncio | Nada: a faixa vai crua a 16 kHz; só há silêncio inserido nas quedas |
| Eco sem fones | Não se aplica | A montagem descarta a fala do microfone parecida com uma remota no mesmo instante (similaridade ≥ 0,6) |
| Termos | Contexto do motor, apelidos, glossário e guarda do eco | **Nomes e termos preferidos**: reforço CTC só no Ultra, enviados à nuvem e às instruções do Claude; o motor da Apple não recebe |
| Limpeza do texto | Modelo de linguagem no Mac ou Apple Intelligence | Claude (Code ou API); sem o Claude, o `.md` sai com "hum" e "né" |
| Histórico | Lista no app, busca, refazer, perguntar | `.md` numa pasta; o conector MCP (T22) deixa o Claude ler e buscar as reuniões |
| Modelos | Fixados por SHA, espelho, descarga ociosa, orçamento de memória | Parakeet de 735 MB pelo FluidAudio; carregado a cada transcrição e solto depois |
| Avaliação | Conjunto versionado, tabela de números, regressão rápida | Provas por ticket (A2 sintética, B real fora do git) e WER nos testes opcionais |

Uma escolha em que o Timbro está certo e o VoxtMini não serviria: **refazer tudo por arquivo ao parar**. Para um ditado de 100 s, isso custa 8,6 s. Numa reunião de uma hora, seriam minutos de espera, e o T28 e o T33 existem justamente para evitar isso.

## 4. Features candidatas para o Timbro

Em ordem de recomendação. "Medir antes" quer dizer que a feature só deve ser ligada para todos se a avaliação do item 1 mostrar ganho.

| # | Feature | Ganho para reunião | Custo | Risco |
|---|---|---|---|---|
| 1 | Avaliação de transcrição versionada | Base para decidir os itens 4 a 7 com números | Médio | Baixo |
| 2 | "Ouvido como" nos termos preferidos | Nomes de colegas e produtos certos em qualquer motor | Baixo | Baixo |
| 3 | Termos preferidos também no motor da Apple | O motor padrão passa a ouvir a lista | Baixo | Baixo (verificar a API) |
| 4 | Corte de silêncio antes do motor | Menos espera com o Parakeet, menos custo na nuvem | Médio | Médio |
| 5 | Filtro e nivelamento na cópia que vai ao motor | Microfone baixo ou com zumbido mais legível | Baixo | Médio (medir antes) |
| 6 | Cancelamento de eco com a faixa da reunião | Microfone limpo sem fones, sem perder a fala própria sobreposta | Médio-alto | Médio (medir antes) |
| 7 | Limpeza local sem o Claude | `.md` sem "hum" para quem não usa o Claude | Médio-alto | Alto (inventar ou mudar sentido) |
| 8 | Transcrever de novo com outro motor | Salvar uma reunião em que a Apple errou muito | Médio | Baixo |

### 1. Avaliação de transcrição versionada

- **O quê:** um `make eval` que roda cada motor sobre um conjunto fixo de reuniões sintéticas em pt-BR, com duas faixas, e escreve uma tabela:
  - erro normalizado (números por extenso, maiúsculas, pontuação, "hum" e "né");
  - termos escritos certo;
  - tempo depois de parar;
  - falas atribuídas à voz certa.
- **Regressão rápida:** confere um clipe de cada tipo contra pisos e entra no `make test`.
- **Por quê:** o Timbro já tem as peças (`RealParakeetTests`, `RealVocabularyBoostTests`, a Prova A2 sintética), mas espalhadas por ticket. O VoxtMini mostra o valor de juntá-las: todo ajuste dele saiu de uma linha da tabela.
- **Cuidado:** as falas de `say -o` ficam fora do git, como já faz o `gerar-termos.py` do T31. O VoxtMini evitou o `say` porque a licença das vozes não deixa claro que se pode redistribuir o que elas geram.

### 2. "Ouvido como" nos Nomes e termos preferidos

- **O quê:** cada termo ganha apelidos opcionais ("Or Link" → "Auralink"). Depois de **qualquer** motor (Apple, Parakeet v3 ou Ultra, nuvem), o texto troca os apelidos pelo termo.
- **Regras:** palavra inteira, sem diferença de maiúsculas; ganha o apelido mais longo; um termo já escrito certo não muda.
- **Revisão de falantes:** mostra o que foi trocado.
- **Por quê:** hoje só o Ultra corrige termos, e por um caminho estatístico. Um apelido é determinístico, vale para a Apple, que é o motor padrão, e resolve o nome que o motor sempre erra do mesmo jeito.
- **Onde:** TimbroKit puro, na costura Sessão → Markdown; TDD direto.

### 3. Termos preferidos também no motor da Apple

- **O quê:** passar a lista ao `SpeechAnalyzer` como contexto (`AnalysisContext`, `contextualStrings`). Precisa confirmar no SDK do macOS 26 que o `SpeechTranscriber` usa esse contexto.
- **Por quê:** hoje `settings.model.termsReachEngine` só é verdadeiro no Ultra. A Apple é o motor da transcrição ao vivo.
- **Custo:** pequeno, se a API existir. Medir com o item 1, porque o VoxtMini viu que uma lista longa piora o modelo pequeno.

### 4. Corte de silêncio antes do motor, com mapa de tempo

- **O quê:** antes do Parakeet e da nuvem, detectar a fala com o Silero VAD.
  - O FluidAudio, que o Timbro já usa, tem `VadManager` com Silero, e também um VAD FSMN.
  - Pausas longas encurtam e pausas curtas ficam, como faz o `Compact`.
  - Um mapa de tempo devolve cada fala ao instante verdadeiro, para o alinhamento das duas faixas e das vozes continuar certo.
  - **Faixa sem fala nenhuma não vai ao motor.** Exemplo: o microfone ficou mudo a reunião inteira.
- **Por quê:** numa reunião, a faixa do microfone fica em silêncio boa parte do tempo, enquanto os outros falam. Cortar o silêncio reduz o tempo do Parakeet depois de parar e, na nuvem, o que se paga por hora de áudio enviado.
- **Risco:** cortar o começo de uma palavra. Ser conservador, como o VoxtMini (rampa de 4 ms, nada perto da fala), e medir.

### 5. Filtro e nivelamento na cópia que vai ao motor

- **O quê:** passa-altas em 80 Hz, nivelamento da fala (até +12 dB, sem levantar o ruído) e limitador em −1 dBFS. Só na cópia que vai ao motor; o CAF gravado não muda.
- **Por quê:** microfone de notebook longe da boca e zumbido de 60 Hz são comuns em reunião, e a faixa remota varia de pessoa para pessoa.
- **Medir antes:** o Parakeet foi treinado com áudio variado e pode não ganhar nada. O VoxtMini não publica o ganho isolado do filtro. Comparar na Prova B, com e sem.

### 6. Cancelamento de eco com a faixa da reunião como referência

- Este item **não vem do VoxtMini**: apareceu ao conferir o FluidAudio.
- **O quê:** o FluidAudio tem o **LocalVQE** (Apache-2.0), que cancela eco, tira ruído e reverberação de fala a 16 kHz. Ele precisa de uma referência do que o alto-falante tocou, e é exatamente a faixa da reunião que o Timbro já grava.
- **Por quê:** hoje, sem fones, a montagem descarta pelo texto a fala do microfone parecida com uma remota no mesmo instante. Isso perde a fala de quem usa o Mac quando ela se sobrepõe à remota. Cancelar o eco no sinal limparia o microfone antes do motor e da separação de vozes.
- **Riscos e custos:** CPU durante a gravação (ou só ao parar, por arquivo), mais um modelo para baixar, e medir com o Kauan sem fones.

### 7. Limpeza local sem o Claude

- **O quê:** um passo opcional que tira "hum", "né" e "tipo", aplica autocorreções e pontua, com o modelo da Apple no Mac (Foundation Models, macOS 26), sem custo e sem rede.
  - A fala vai em trechos curtos, porque a janela de contexto é pequena.
  - Se um trecho falha, fica o texto como foi reconhecido.
- **Por quê:** quem baixa o Timbro pelo site e não usa o Claude recebe hoje a transcrição crua.
- **Risco alto:** um modelo pequeno pode inventar ou mudar o sentido. Antes de ligar, usar as checagens do VoxtMini:
  - sobrou "hum"?
  - perdeu uma autocorreção?
  - inventou palavras?
  - trocou de idioma?
  - copiou o exemplo?
- Só vale com o Apple Intelligence ligado.

### 8. Transcrever de novo com outro motor

- **O quê:** enquanto o áudio existe (antes de salvar a revisão, ou com **Manter áudio**), oferecer **Transcrever de novo** com o Ultra ou com a nuvem. É o mesmo espírito do **Tentar de novo** do histórico do VoxtMini.
- **Por quê:** hoje o motor fica congelado no começo da gravação, e uma reunião que a Apple transcreveu mal fica assim.

### Fora da transcrição, mas apareceu no estudo

- **Cache do prompt no modo API (T21):** a organização não marca `cache_control` em nada.
  - As orientações e as instruções são iguais em todas as chamadas de uma reunião longa, e o T30 manda até três ao mesmo tempo.
  - Pôr a parte fixa no começo, com cache, reduziria custo e espera, como o glossário do VoxtMini mostrou (2,4 s → 0,5 s no primeiro token).
  - Medir só com a reunião inventada, porque chamada real gasta o dinheiro do Kauan.

## 5. O que não serve ao Timbro

- Colar no cursor, atalhos globais, traduzir e reescrever, palavra que encerra a gravação.
- Silenciar a saída do Mac durante a gravação: a reunião precisa do som.
- Qwen3-ASR ou Whisper como motor, por enquanto:
  - exigiriam outro runtime (MLX em C++);
  - o Parakeet Ultra já cobre o pt-BR;
  - nenhum dos dois separa vozes.
  - Só faria sentido se a avaliação do item 1 mostrar erro alto em reuniões misturando português e inglês.
- Guarda contra o eco do dicionário: o problema é de motores que recebem os termos como texto de prompt. O reforço do Ultra é outro mecanismo, e a prova do T31 não viu termo inventado. Volta a valer se um motor desse tipo entrar.
- Histórico com busca dentro do app: o Timbro escreve `.md` e o conector MCP já deixa o Claude ler e buscar as reuniões.

## 6. Plano (05/12)

O Kauan pediu as oito features, cada uma medida antes de ser feita. Elas viraram os tickets 36 a 43 do [backlog](../BACKLOG.md):

| Feature | Ticket |
|---|---|
| Avaliação de transcrição versionada | 36 |
| "Ouvido como" | 37 |
| Termos no motor da Apple | 38 |
| Corte de silêncio | 39 |
| Filtro e nivelamento | 40 |
| Cancelamento de eco | 41 |
| Limpeza local | 42 |
| Transcrever de novo | 43 |

Cada ticket mede primeiro e registra os números em `docs/evidencias/NN/medicoes.md`. A medição decide se a feature vem ligada por padrão, pelos critérios do ticket. Os resultados entram na seção 7 conforme chegam.

## 7. Medições (05/12)

As medições usaram um M5 de 10 núcleos com as quatro sessões medindo ao mesmo tempo. Os tempos são um teto, não o melhor caso. Todo o material é sintético, e nada saiu do Mac.

### 43 · Transcrever de novo

[Medições completas](../evidencias/43/medicoes.md).

- **Onde fica a ação:** no painel do arquivo salvo e na revisão, que são as telas em que o áudio ainda está no disco e alguém está olhando para a reunião. Uma sessão fechada com **Manter áudio** não tem tela; oferecer a ação ali pediria uma lista de reuniões.
- **Tempo por hora de áudio, por faixa:**

  | Motor | Tempo |
  |---|---:|
  | Apple por arquivo | 33 s |
  | Parakeet v3 | 9 s |
  | Parakeet Ultra | 9 s |
  | Ultra com termos | 14 s |
  | Separação de vozes | 24 s |

  Uma hora de reunião (duas faixas) sai em cerca de 1 min com a Apple e 20 s com o Parakeet.
- **Vozes:** a separação de vozes não depende do texto. O texto novo é religado aos turnos salvos e herda os nomes dados na revisão. Quem falou fica tão certo quanto antes: 98–100% das palavras com três vozes; 82% com seis, porque a separação juntou duas vozes, o que trocar de motor não muda.
- **Decisão:** construído e ligado. A ação só aparece com as faixas no disco, e a nuvem só aparece ligada, confirmada e com chave.

### 42 · Limpeza local sem o Claude

[Medições completas](../evidencias/42/medicoes.md).

- **Modelo:** o da Apple (Foundation Models), disponível neste Mac, com janela de 8 192 tokens.
- **Conjunto e variantes:** 56 falas inventadas, 32 para ajustar e 24 de reserva, testadas com 11 variantes de pedido.
- **Resultado:**

  | Pedido | Falhas |
  |---|---:|
  | Escolhido (instruções estritas, um exemplo como conversa) | 10 de 56 (17,9%) |
  | Melhor variante | 7 de 56 (12,5%) |

  - A melhor variante reescrevia frases e apagava mais palavras, por isso não foi a escolhida.
  - A falha que sobra é quase sempre uma autocorreção não aplicada: "doze, quer dizer, treze" fica como foi dito.
  - Com a conferência por trecho, que é a mesma lista de checagens do VoxtMini, **nenhuma palavra inventada chegou ao arquivo**: a fala recusada fica como foi reconhecida.
- **Tempo:** limpar uma hora de reunião leva cerca de 5 min (de 4 a 9 com a máquina disputada), depois de o `.md` já estar salvo.
- **Decisão:** construído e **desligado por padrão**. O critério para vir ligado era no máximo 1 falha em 20 casos, sem nada inventado. A opção fica em Configurações › Organização e só vale com a organização pelo Claude desligada.

### 36 · Avaliação de transcrição versionada

[Medições](../evidencias/36/medicoes.md) · [resultados por clipe](../evidencias/36/resultados.md) · corpus em [`Eval/`](../../Eval/README.md).

- **O que existe agora:**
  - `make eval` (completo, cerca de 16 min) e `make eval-rapido` (contra pisos), os dois fora do `make test`;
  - 17 clipes sintéticos em duas faixas, com 603 falas e 347 ocorrências de termos;
  - o áudio é gerado por `Eval/gerar.py` em `~/TimbroProvas/36/`, fora do git, e gerar duas vezes dá os mesmos bytes.
- **Linha de base:**

  | Motor | WER | Termos certos | RTF |
  |---|---:|---:|---:|
  | Apple (arquivo e ao vivo) | 22,9% | 37 de 347 | 0,010 |
  | Parakeet v3 | 12,5% | 96 de 347 | 0,007 |
  | Parakeet Ultra | 11,7% | 94 de 347 | 0,006 |
  | Ultra com termos | 10,6% | 166 de 347 | 0,008 |

- **Por conjunto, Apple contra Ultra:**

  | Conjunto | Apple | Ultra |
  |---|---:|---:|
  | Limpo | 13,7% | 0,6% |
  | Misto pt/en | 58,7% | 17,3% |
  | Degradado | 22,2% | 5,5% |

  O Parakeet erra bem menos que a Apple em tudo.
- **Sem fones:** o erro fica entre 68% e 74%, porque a voz remota vaza no microfone. Isso confirmou que a regra do eco pelo texto prevista na especificação nunca foi implementada; ela passou para o ticket 41.

### 37 · "Ouvido como"

[Medições](../evidencias/37/medicoes.md).

- **Os erros se repetem:** dentro de um motor, o Ultra escreveu "Kishaba" seis vezes. Entre motores, os erros mudam. Vários são palavras comuns ("cara", "embargo").
- **Regra nova, que o VoxtMini não tem:** uma palavra comum sozinha não vira termo. Sem ela, "cara" virou "Caracará"; com ela, não houve nenhuma troca indevida em 132 mil palavras de texto sem os termos.
- **Ganho**, com apelidos aprendidos numa voz e aplicados em outra (termos certos de 73):

  | Motor | Antes | Depois |
  |---|---:|---:|
  | Ultra com termos | 18 | 35 |
  | Ultra | 11 | 28 |
  | v3 | 13 | 18 |
  | Apple | 5 | 5 |

- **Decisão:** sempre ligado, também no **Transcrever de novo**.

### 38 · Termos no motor da Apple

[Medições](../evidencias/38/medicoes.md).

- **A API existe:** `AnalysisContext.contextualStrings` e `SpeechAnalyzer.setContext`.
- **Mas não muda nada:** em pt-BR, o `SpeechTranscriber` devolveu o mesmo texto, letra por letra, com 0, 5, 30 e 100 termos, por arquivo e ao vivo. Foram 10 de 115 termos certos em todos os casos.
- **O `DictationTranscriber`** usa um pouco a lista (de 4 para 6 termos de 50), mas erra muito mais (61% de WER).
- **Decisão:** não ligado. O app deixou de prometer a lista ao motor da Apple: só o Parakeet Ultra e a nuvem a usam. O teste opcional refaz a medida numa versão nova do macOS.

### 40 · Filtro e nivelamento

[Medições](../evidencias/40/medicoes.md).

- **O quê:** passa-altas, nivelamento da fala (até +12 dB, só com o piso abaixo de −50 dBFS) e limitador, numa cópia que vai ao motor. A faixa gravada não muda.
- **WER, faixa crua contra o filtro inteiro** (material sintético limpo e degradado: fala baixa, zumbido, ruído):

  | Motor | Limpo | Degradado |
  |---|---:|---:|
  | Parakeet Ultra | 3,3% → 4,2% | 5,4% → 5,3% |
  | Apple | 15,0% → 14,8% | 17,2% → 17,8% |

  O critério pedia 5% relativo de ganho no degradado sem piorar o limpo mais que 0,3 ponto, nos dois motores. Nenhum cumpriu. O nivelamento só agiu nas faixas de fala baixa, e nelas os dois motores ficaram iguais ou piores: já lidam bem com fala baixa em silêncio. A separação de vozes também não mudou.
- **Custo:** cerca de 0,2 ms por segundo de áudio.
- **Decisão:** construído e **desligado por padrão** (`processing.audioPrep.filter`).

### 39 · Corte de silêncio

[Medições](../evidencias/39/medicoes.md).

- **O quê:** o Silero VAD acha a fala; pausas maiores que 1 s viram 400 ms; um mapa de tempo devolve cada palavra ao instante verdadeiro.
- **Faixa sem fala nenhuma não vai ao motor.** Do microfone de quem quase só ouve, sai cerca de 82% do áudio sem perder fala.
- **Tempo depois de parar, no Ultra:** o microfone de quem quase só ouve cai de cerca de 6 s para 1,3 s (faixa de 9 min). Numa faixa de fala contínua, o tempo **aumenta**: o detector custa cerca de 4 a 5 s por hora de faixa e quase nada sai.
- **Nuvem:** a AssemblyAI cobra pela duração, então uma hora do microfone de quem só ouve pouparia cerca de US$ 0,13.
- **O que a medida achou e a construção corrigiu:**
  - O mapa deixava uma palavra puxada para dentro da pausa saltar até 96 s. Agora cada palavra fica no pedaço em que passa mais tempo.
  - Sem a pausa, a Apple juntava numa fala só o que se disse antes e depois dela, e a fala levada de volta cobria o que o outro lado disse no meio. Na faixa certa caíam de 575 para 474 de 603 falas. Agora a fala se divide na parte cortada, e são 584.
- **Critério:** WER sem piorar mais que 0,5 ponto em nenhum conjunto e erro de tempo (percentil 95) até 50 ms. Reprovou nos dois: +0,7 ponto no Ultra limpo, +1,0 ponto na Apple microfone e 80 ms de erro. Os 50 ms estão abaixo do ruído dos próprios motores: só empurrar o áudio 1,28 s, sem cortar, já dá 80 ms no Ultra.
- **Decisão:** construído e **desligado por padrão** (`processing.audioPrep.silenceCut`).

### 41 · Cancelamento de eco

[Medições](../evidencias/41/medicoes.md) · [a porta pelo som](../evidencias/41/porta.md) · [`make eval` com os preparos](../evidencias/41/eval/resultados.md).

- **Cancelamento (LocalVQE v1.3, a faixa da reunião como referência):** sem fones, tira 98% do vazamento no Ultra e 97% na Apple. A fala própria piora no máximo 0,8 ponto (Ultra, com fones). Custa um RTF de 0,03 (pior caso 0,048). A v1.2, mais barata, reprovou na fala própria com fones (+1,7 ponto). Não foi preciso alinhar a referência: o modelo aguenta até 250 ms de atraso.
- **A porta pelo som:**
  - No `make eval`, o cancelador piorava o microfone com fones: +4,6 pontos no Ultra e +5,8 na Apple, no conjunto degradado.
  - Agora ele só age quando a forma de onda mostra vazamento. Com fones, o maior valor medido é 0,031; sem fones, o menor é 0,071. O limiar ficou em 0,05.
  - Com a porta, os conjuntos com fones saem com o mesmo texto de sem preparo.
- **Regra pelo texto:** a da especificação nunca tinha sido implementada.
  - A regra original (descartar a fala inteira parecida com a remota) piorava a fala própria em até 33 pontos na Apple.
  - Foi trocada por uma regra **por palavra**, com folga de 1 s. A fala inteira só sai se não sobrarem 3 palavras seguidas fora do eco.
  - Sozinha, ela tira 88% do vazamento no Ultra e 85% na Apple.
- **No `make eval`, conjunto sem fones (só o microfone):**

  | Preparo | Ultra | Apple |
  |---|---:|---:|
  | Nenhum | 277,9% | 212,8% |
  | Regra por palavra | 18,6% | 20,9% |
  | Cancelamento e regra (o padrão do app) | 0,0% | 3,5% |

  O WER do corpus inteiro cai de 11,7% para 9,4% no Ultra e de 22,9% para 21,3% na Apple. Quem falou fica igual.
- **Decisão:**
  - **A regra por palavra age sempre.**
  - **O cancelamento liga por padrão** (`processing.audioPrep.echoCancel`) quando há som nas duas faixas e o modelo está no disco. Os 20 MB do LocalVQE e o 1 MB do Silero vêm do `make modelos-preparo`, que usa a rede e é do Kauan. O processamento nunca baixa nada sozinho.
  - Ao vivo, o cancelamento não roda. Se a regra pelo texto vê eco no que foi ouvido ao vivo (12 palavras ou mais na faixa), o microfone é lido de novo do arquivo, sem o eco.
