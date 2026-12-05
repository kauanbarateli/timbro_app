# Medições do ticket 42 · Limpeza local sem o Claude

05/12/2026. Só material sintético. Nenhuma chamada ao Claude, à API ou à nuvem: o único modelo usado é o do Apple Intelligence, no próprio Mac, sem rede e sem custo. Nenhum ajuste do sistema foi mudado.

## Resultado

- O modelo da Apple **está disponível** neste Mac.
- **A opção vem desligada.** A regra para vir ligada era no máximo 1 falha em 20 casos (5%) e nenhum conteúdo inventado. Com a conferência, nenhuma variante deixou palavra inventada chegar ao arquivo, mas a melhor falhou em **7 de 56 (12,5%)**, e a escolhida, em **10 de 56 (17,9%)**.
- Pedido escolhido: **F** (instruções estritas e um exemplo dado como conversa já acontecida), `CleanupPrompt.standard`.
- A falha que sobra é quase sempre a **autocorreção não aplicada** ("doze, quer dizer, treze" fica como foi dito). A escolhida aplica 5 das 12 do conjunto.

## Máquina e modelo

| | |
|---|---|
| Mac | Apple M5, macOS 27.2.1, Swift 6.4.2 |
| Modelo | `SystemLanguageModel` (Foundation Models), guardas `permissiveContentTransformations` |
| Disponibilidade | `available`, com pt-BR suportado |
| Janela de contexto | 8.192 tokens |
| Amostragem | gulosa (`.greedy`), uma conversa nova por trecho |

## O conjunto

[conjunto.json](conjunto.json): **56 falas inventadas** de duas pessoas, de 4 a 15 palavras, com "hum", "ahn", "né", "tipo", "aí", "é", gagueiras, 12 autocorreções ("na terça, não, quarta"), números, nomes e termos. Cada caso traz a saída limpa esperada, o que precisa continuar (`manter`) e, nas autocorreções, o que sai e o que fica.

- **ajuste** (32 casos, 7 autocorreções): serviu para escrever o pedido e a conferência e para escolher a variante.
- **reserva** (24 casos, 5 autocorreções): não serviu para ajustar nada.

O brief pedia umas 30 falas; ficaram 56 para sobrar uma parte nunca usada no ajuste.

## As checagens

Um caso **falha** se a saída tiver qualquer um destes (`CleanupEvaluationSet.swift`):

| Falha | Regra |
|---|---|
| sobrou hum | ficou "hum", "ahn", "ah", "eh", "né" e afins |
| perdeu autocorreção | ficou o que a pessoa descartou, ou sumiu o que vale |
| inventou palavras | mais de uma palavra que não está na entrada nem na esperada (números à parte) |
| trocou de idioma | saiu do português, ou menos da metade das palavras vem da entrada ou da esperada |
| copiou o exemplo | três palavras seguidas de um exemplo do pedido que não estavam na fala |
| perdeu nome, termo ou número | sumiu algo de `manter` |
| razão de tamanho | palavras fora de 75% a 125% da esperada (50% a 200% em falas de menos de 4) |

A coluna **inventou** das tabelas é mais dura que a falha: conta o caso com **uma** palavra sequer que não está na entrada nem na esperada. É ela que vale para a regra do padrão ("nenhum conteúdo inventado").

**Com a conferência** é o que chega ao arquivo: cada saída passa pela `CleanupGuard`, e a recusada vira o texto original. **Só o modelo** é a saída crua.

## As variantes

| | Pedido |
|---|---|
| A-regras | sem modelo: tira muletas separadas por pontuação e palavra repetida |
| B-solto | instruções em frases, sem exemplo |
| C-solto-exemplos | as mesmas, com 2 exemplos escritos nas instruções |
| D-estrito | "copie palavra por palavra e apague só 1, 2, 3", sem exemplo |
| E-estrito-exemplos | D com 2 exemplos escritos nas instruções |
| F-estrito-1turno | D com 1 exemplo como conversa já acontecida |
| G-estrito-2turnos | D com 2 exemplos como conversa |
| H-ingles-exemplos | instruções em inglês, 2 exemplos como conversa |
| I-saida-guiada | E com saída estruturada (`@Generable`) |
| J-guardas-padrao | E com as guardas padrão do modelo |
| K-sem-hum-antes | E recebendo a fala já sem "hum" e "né" |

11 variantes × 56 casos × 3 repetições = 1.848 execuções (1.680 com o modelo), em 20 min. A ordem das variantes girou a cada caso. **Nenhuma saída mudou entre as repetições**, então as tabelas de acerto são as da primeira.

## Resultados

| Pedido | Falhas: ajuste (32) | reserva (24) | total (56) | só o modelo, total | inventou, só o modelo | inventou, com a conferência | iguais à esperada | autocorreções aplicadas (12) | mudanças aceitas que apagam palavra a manter | recusadas pela conferência | ms por fala (mediana / p95) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| A-regras | 7 | 6 | 13 (23,2%) | 13 | 0 | 0 | 30 | 0 | 6 | 0 | 0 / 0 |
| B-solto | 7 | 7 | 14 (25,0%) | 17 | 6 | 0 | 27 | 8 | 12 | 20 | 523 / 1309 |
| C-solto-exemplos | 5 | 2 | **7 (12,5%)** | 9 | 3 | 0 | 39 | 9 | 8 | 10 | 508 / 1413 |
| D-estrito | 7 | 7 | 14 (25,0%) | 12 | 0 | 0 | 33 | 1 | 5 | 6 | 485 / 1524 |
| E-estrito-exemplos | 6 | 5 | 11 (19,6%) | 9 | 0 | 0 | 38 | 4 | 5 | 7 | 567 / 1785 |
| **F-estrito-1turno** | **5** | 5 | 10 (17,9%) | 9 | **0** | 0 | 39 | 5 | **2** | 9 | 550 / 1577 |
| G-estrito-2turnos | 6 | 3 | 9 (16,1%) | 8 | 1 | 0 | 41 | 7 | 5 | 7 | 592 / 1796 |
| H-ingles-exemplos | 8 | 4 | 12 (21,4%) | 14 | 0 | 0 | 37 | 5 | 6 | 15 | 557 / 1125 |
| I-saida-guiada | 8 | 6 | 14 (25,0%) | 15 | 0 | 0 | 36 | 4 | 5 | 8 | 934 / 2061 |
| J-guardas-padrao | 7 | 6 | 13 (23,2%) | 13 | 0 | 0 | 35 | 4 | 4 | 5 | 708 / 1774 |
| K-sem-hum-antes | 6 | 4 | 10 (17,9%) | 8 | 0 | 0 | 40 | 4 | 3 | 7 | 574 / 1279 |

Falhas por tipo, com a conferência, nos 56 casos:

| Pedido | sobrou hum | perdeu autocorreção | inventou palavras | trocou de idioma | copiou o exemplo | perdeu nome, termo ou número | razão de tamanho |
|---|---|---|---|---|---|---|---|
| A-regras | 0 | 12 | 0 | 0 | 0 | 0 | 11 |
| B-solto | 7 | 4 | 0 | 0 | 0 | 1 | 6 |
| C-solto-exemplos | 3 | 3 | 0 | 0 | 0 | 1 | 3 |
| D-estrito | 1 | 11 | 0 | 0 | 0 | 1 | 10 |
| E-estrito-exemplos | 2 | 8 | 0 | 0 | 0 | 1 | 8 |
| F-estrito-1turno | 3 | 7 | 0 | 0 | 0 | 0 | 6 |
| G-estrito-2turnos | 3 | 5 | 0 | 0 | 0 | 1 | 4 |
| H-ingles-exemplos | 4 | 7 | 0 | 0 | 0 | 1 | 7 |
| I-saida-guiada | 6 | 8 | 0 | 0 | 0 | 0 | 9 |
| J-guardas-padrao | 5 | 8 | 0 | 0 | 0 | 0 | 9 |
| K-sem-hum-antes | 2 | 8 | 0 | 0 | 0 | 0 | 8 |

Todas as saídas da primeira repetição, caso a caso: [saidas-variantes.tsv](saidas-variantes.tsv) (pedido, caso, fala, saída crua, o que ficou, motivos da recusa, falhas e erro do modelo).

## Por que a F, e não a C

No conjunto de **ajuste**, o único que podia escolher, C e F empatam em 5 falhas. O desempate:

| No ajuste | C | F |
|---|---|---|
| iguais à esperada | 21 | 23 |
| falhas só do modelo | 6 | 4 |
| casos com palavra inventada, só o modelo | 2 | 0 |
| recusadas pela conferência | 8 | 3 |

**No total a C fica à frente** (7 contra 10), porque erra menos na reserva (2 contra 5), e aplica mais autocorreções (9 contra 5). Não escolhi por ela porque a C reescreve ("a gente tem que" vira "temos que", "A gente pode usar" vira "Podemos usar": a conferência barrou) e porque o que ela faz passar apaga mais palavra que devia ficar:

| Aceitas que apagam palavra a manter | Casos |
|---|---|
| F (2) | "É isso aí" → "É isso"; "O que que tem" → "O que tem" |
| C (8) | essas duas, mais "Então" no começo (duas vezes), "e a Carla" → "a Carla", "Nunca, nunca mexa" → "Nunca mexa", "aí embaixo" → "embaixo", "isso aí na planilha" → "isso na planilha" |

Uma autocorreção não aplicada deixa a fala como foi reconhecida; uma palavra apagada ou trocada muda o que a pessoa disse. Com a opção desligada por padrão, preferi o pedido que menos mexe. Trocar pelo C é mudar uma linha (`CleanupPrompt.standard`) e medir de novo.

## O que a conferência faz

- Nenhuma variante, com ela, deixou **número, nome, negação ou palavra inventada** chegar ao arquivo. Sem ela, a B inventou em 6 casos, a C em 3 e a G em 1.
- Ela também recusa limpeza boa: "Tá, hum, combinado então, né?" → "Tá, combinado" é recusada por apagar "então", e "dia vinte, não, vinte e dois, pode ser?" por perder o "pode ser?" (certo: o modelo apagou a pergunta).
- As regras sem modelo (A) nunca inventam, mas não aplicam **nenhuma** autocorreção e falham em 13. O modelo escolhido ganha delas em 3 casos no saldo: o ganho existe e é pequeno.

## As guardas do modelo

Com as guardas padrão (J) e com a saída estruturada (I), o modelo recusou falas inventadas de reunião como conteúdo sensível (7 e 6 casos de 56, nas 3 repetições). Com `permissiveContentTransformations`, a guarda que a Apple oferece para transformar texto do próprio usuário, nenhuma recusa. É a usada.

## Latência e disputa

Nas falas curtas do conjunto, mediana de **0,55 s por fala** e p95 de 1,6 s (variante F). A máquina estava disputada: no começo, carga média 14,8, com outra sessão rodando testes (`swiftpm-testing-helper` a 250% de CPU); durante a medição, a carga variou de 5 a 17. A ordem girada e as 3 repetições deixam a comparação entre variantes justa; os tempos absolutos são um teto.

## Vazão numa reunião longa

As frases da reunião longa inventada do ticket 26 (`DebugLongMeeting`), como estão e com muletas no meio: 40 falas de cada, 3 repetições em A/B intercalado, pelo caminho do app (`TranscriptCleaner`, um trecho por chamada).

| Falas | Palavras por fala | s por fala (mediana) | s por 1.000 palavras (rep. 1 / 2 / 3) | por hora de reunião (9.000 palavras), mediana das repetições |
|---|---|---|---|---|
| sem muletas | 31 | 0,91 | 25,8 / 53,0 / 33,8 | 304 s |
| com muletas | 35 | 1,03 | 26,1 / 60,5 / 33,2 | 299 s |

**Uma hora de reunião leva uns 5 minutos para limpar** (de 4 a 9, conforme a repetição). A disputa foi grande: a repetição 2 coincidiu com a transcrição de outra sessão (`localspeechrecognition` acima de 100% de CPU, carga média 5 a 8). O `.md` já está salvo enquanto isso.

**Nessa reunião inventada a conferência recusa muito** (39 e 24 de 40), por um artefato dela: cada fala começa com "item 3:", o modelo trata como marcador de lista e apaga o número, e a conferência guarda o original, como deve. Sem o prefixo, as mesmas frases em 35 combinações, já pontuadas ([medida à parte](#falas-longas-sem-o-prefixo)), saíram todas certas.

### Falas longas sem o prefixo

| Falas (umas 30 palavras) | trocadas | iguais à esperada | recusadas pela conferência | falhas do modelo |
|---|---|---|---|---|
| sem muletas (35) | 0 | 35 | 0 | 0 |
| com muletas (35) | 35 | 35 | 0 | 0 |

São frases montadas de listas, com a pontuação no lugar: mostram que o tamanho da fala não atrapalha, não que uma reunião real sairia assim.

## Janela de contexto e tamanho do trecho

Janela do modelo: **8.192 tokens**. Trechos cada vez maiores das mesmas falas com muletas, numa chamada só:

| Caracteres no trecho | tokens | tempo | resposta (caracteres) |
|---|---|---|---|
| 118 | 32 | 1 s | 93 |
| 402 | 94 | 1 s | 350 |
| 1.029 | 238 | 3 s | 899 |
| 2.274 | 526 | 9 s | 1.986 |
| 4.782 | 1.113 | 13 s | 2.873: já falta texto |
| 9.572 | 2.233 | 19 s | 3.295: um terço |
| 13.950 | 3.257 | 3 s | 38: copiou o exemplo |
| 18.964 | 4.430 | 4 s | 39: copiou o exemplo |

(A conferência recusa todos os trechos desta tabela por causa do "item N:"; o que ela mostra é o tamanho da resposta.)

Tudo cabe na janela, mas **a partir de uns 4.800 caracteres o modelo deixa de copiar**: resume e depois desiste. O app manda a **fala**, e corta uma fala maior que **600 caracteres** em fim de frase (`CleanupChunker`): longe do ponto em que desanda, e uma recusa custa só aquele pedaço.

## Não medido

- **Reunião real.** O conjunto é escrito à mão, com falas curtas e muletas bem separadas por pontuação; a transcrição de uma reunião tem erros de reconhecimento que aqui não existem. A primeira reunião real é do Kauan.
- Outro idioma: fora do português, a opção fica indisponível.
- Outro Mac ou outra versão do modelo da Apple: uma atualização do macOS troca o modelo, e a medição precisa ser repetida (o teste está em `RealLocalCleanupTests`).

## Repetir

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer TIMBRO_LOCAL_CLEANUP_EVAL=/tmp/limpeza swift test --package-path Packages/TimbroKit --filter RealLocalCleanupTests
```

Saem `resumo.md`, `resultados.json`, `saidas.tsv` (as variantes), `vazao.md` e `longas.md`. `TIMBRO_LOCAL_CLEANUP_VARIANTS` filtra os pedidos e `TIMBRO_LOCAL_CLEANUP_REPS` troca as repetições.
