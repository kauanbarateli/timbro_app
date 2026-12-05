# Medidas do ticket 43 · Transcrever de novo

Feitas em 05/12/2026 num Apple M5 (10 núcleos), macOS 27.2.1, só com material sintético
(`~/TimbroProvas/A2/sintetico` e `~/TimbroProvas/33`, fora do git) e com os pesos do cache do spike,
lidos por atalhos. Nenhum modelo foi baixado, nada saiu do Mac e nenhum serviço foi chamado.

Três outras sessões mediam no mesmo Mac ao mesmo tempo (avaliação de transcrição, preparo do áudio
e limpeza local). A carga média ficou entre 8 e 16 num Mac de 10 núcleos: os tempos abaixo são um
teto, não o melhor caso.

## 1. Onde o áudio existe

Sondado com a `Session` de verdade e motores falsos, olhando a pasta da sessão em cada estado
([audio-por-estado.txt](audio-por-estado.txt)). "Faixas" são o `microfone.caf` e o `remota.caf`.

| Situação | Há tela | Faixas no disco | Até quando |
|---|---|---|---|
| Arquivo salvo na tela | sim | sim | até o painel ser fechado |
| Revisão aberta | sim | sim | enquanto aberta |
| Revisão salva (volta ao painel salvo) | sim | sim | até o painel ser fechado |
| Painel fechado, sem **Manter áudio** | não | não | a pasta é apagada ao fechar |
| Painel fechado, com **Manter áudio** | não | sim | sem prazo (estavam lá 30 dias depois) |
| App fechado com o arquivo na tela | não | sim | 7 dias (aos 8, a pasta sumiu) |
| Pasta de destino indisponível | sim | sim | 7 dias |
| Transcrição falhou | sim (ao reabrir, **Gravação interrompida**) | sim | 7 dias |
| Organização falhou, arquivo na tela | sim | sim | até o painel ser fechado |
| Organização falhou, painel fechado | não | sim | 7 dias |
| Gravando, ou `kill -9` gravando | sim | sim | 7 dias |

**Decisão.** A ação fica nas duas telas em que há um arquivo salvo e uma pessoa olhando para ele: o
**painel salvo** e a **revisão**. Não aparece em **Pasta indisponível** (primeiro o arquivo precisa
existir) nem nas falhas e na gravação interrompida (lá há **Tentar de novo** e **Processar o que foi
gravado**). Uma sessão fechada não tem tela, mesmo com **Manter áudio**: oferecer a ação ali pediria
uma lista de reuniões, que o Timbro não tem. Fica registrado como limite, não como pendência deste
ticket.

## 2. Tempo por motor

Faixa sintética de 1 h (`hora.caf`, 3 753 s), 3 voltas intercaladas, pelo caminho por arquivo do app
(`RealRetranscriptionTests`, build `-c release`).

| Motor | Volta 1 (carga) | Volta 2 (carga) | Volta 3 (carga) | Mediana | Por hora de áudio |
|---|---|---|---|---:|---:|
| Apple, por arquivo | 34,7 s (8,4) | 34,3 s (13,7) | 32,1 s (10,1) | 34,3 s | **32,9 s** |
| Parakeet v3 | 9,3 s (8,6) | 9,6 s (12,4) | 15,4 s (16,0) | 9,6 s | **9,3 s** |
| Parakeet Ultra | 9,5 s (8,3) | 9,6 s (11,0) | 12,9 s (14,8) | 9,6 s | **9,2 s** |
| Parakeet Ultra com 8 termos | 14,4 s (13,6) | 14,1 s (11,9) | 13,0 s (12,9) | 14,1 s | **13,5 s** |

Separação de vozes na mesma faixa: 24,8 s (**23,8 s por hora**), só é paga quando a sessão não
tem turnos salvos.

Uma reunião tem duas faixas. Para uma hora de reunião, o texto leva cerca de **1 min 6 s com a
Apple**, **20 s com o Parakeet** e **27 s com o Ultra e termos**; com as vozes por separar, somam-se
cerca de 25 s.

**O que a tela mostra.** A estimativa usa essas medianas arredondadas para cima (Apple 0,01 s de
trabalho por segundo de áudio; Parakeet 0,003; Ultra com termos 0,004; separação 0,007) e fala em
minutos: "menos de 1 min" abaixo de 45 s, "cerca de N min" acima. Num Mac mais lento que o M5 a
espera real será maior; a barra de progresso é a do motor.

**Nuvem.** Sem chamada de verdade (gasta dinheiro do Kauan) e sem estimativa na tela: o tempo depende
da rede e da fila do serviço. Do ticket 34, sem rede: 30 min de reunião sobem 11,3 MB (as duas
faixas em AAC, de 115,5 MB), com cerca de 0,9 s de compactação por faixa; 1 h sobe cerca de 23 MB
([tamanho do envio](../34/README.md)).

## 3. O que se perde e o que se mantém

**A separação de vozes não depende do texto.** Ela ouve a faixa remota e devolve turnos (quem falou
de quando a quando), guardados em `turnos-de-voz.json`. O texto de qualquer motor é religado a esses
turnos pelo tempo, palavra por palavra. Nas quatro faixas, os três motores devolveram tempo por
palavra em **todos** os trechos (6/6, 106/106, 314/314 e assim por diante), e é isso que permite
cortar uma fala na palavra onde a voz muda.

**Quem falou certo**, medido pela verdade das faixas sintéticas (cada palavra do motor contra quem a
disse), com os turnos separados uma só vez por faixa:

| Faixa (vozes reais / grupos) | Apple | Parakeet v3 | Parakeet Ultra |
|---|---:|---:|---:|
| `3vozes`, 77 s (3 / 3) | 100,0 % | 98,8 % | 98,8 % |
| `nova30`, 30 min (3 / 3) | 99,5 % | 99,3 % | 99,3 % |
| `montada30`, 30 min (3 / 3) | 99,2 % | 98,3 % | 98,5 % |
| `nova6vozes`, 30 min (6 / 5) | 81,9 % | 81,6 % | 81,6 % |

Os 82 % de `nova6vozes` vêm da separação, que juntou duas das seis vozes (5 grupos): trocar de motor
de texto não conserta nem piora isso.

**Os nomes dados na revisão passam para o texto novo.** O cenário: a pessoa nomeia cada falante no
texto da Apple e pede outro motor.

| Faixa | Texto novo | Nomes pela religação do app | Melhor possível | Falantes sem nome |
|---|---|---:|---:|---:|
| `3vozes` | v3 / Ultra | 98,8 % / 98,8 % | 98,8 % / 98,8 % | 0 |
| `nova30` | v3 / Ultra | 99,3 % / 99,3 % | 99,3 % / 99,3 % | 0 |
| `montada30` | v3 / Ultra | 98,3 % / 98,5 % | 98,3 % / 98,5 % | 0 |
| `nova6vozes` | v3 / Ultra | 81,6 % / 81,6 % | 81,6 % / 81,6 % | 0 |

"Melhor possível" é o que se teria nomeando o texto novo à mão, do zero. A religação do app empata
com ele nas oito linhas: **refazer o texto sobre as vozes salvas não perde nomes**.

Nestas faixas, herdar pelo número ("Participante 2" fica com o nome do "Participante 2") também
empata, porque os três motores ouvem a primeira fala de cada voz na mesma ordem. Isso não é garantido:
basta o motor novo perder a primeira fala de alguém, ou ouvir uma a mais, para os números andarem.
Por isso o app religa **pelo tempo** (cada grupo novo herda o falante antigo com que mais coincide),
e o caso em que os números trocam está travado por teste (`RelinkingTests`).

**O que se mantém, então:** vozes, nomes confirmados, falas movidas à mão, título, data, duração,
lacunas, formato, idioma, nome e termos da gravação. **O que muda:** o texto (e com ele os limites
das falas), as sugestões do Meet, recalculadas, e a organização do Claude, refeita se estiver
ligada. **O que se perde:** uma correção de texto feita direto no `.md` fora do Timbro não entra no
texto novo; o arquivo editado é preservado e a versão nova é salva ao lado, como na revisão.

## Como repetir

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer TIMBRO_RETRANSCRIBE_MODELS="$HOME/Library/Application Support/FluidAudio/Models" TIMBRO_RETRANSCRIBE_AUDIO="$HOME/TimbroProvas/A2/sintetico" TIMBRO_RETRANSCRIBE_LONG="$HOME/TimbroProvas/33" TIMBRO_RETRANSCRIBE_OUT="$HOME/TimbroProvas/43" swift test --package-path Packages/TimbroKit -c release -Xswiftc -enable-testing --filter RealRetranscription
```
