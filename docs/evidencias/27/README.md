# Ticket 27 · Ícone que não parece gravando

Decisão de 03/12: a **opção 1**, a escala que se adapta ao ambiente, sem marca fixa. Nada de áudio, captura ou nível de reunião real entrou aqui: os sons são sintéticos.

## O que mudou

- `IconAmplitudeScale` (novo, em `TimbroKit/Interface`): o piso é a parte quieta (percentil 10) e o teto, a parte alta (percentil 95) do que a captura fez nos últimos 6 s, guardado a cada 0,1 s. O som é desenhado entre o piso mais 1,5 dB e o teto, que nunca fica a menos de 9 dB dali. Abaixo de −50 dBFS é sempre silêncio, e RMS zero (faixa sem dado) não ensina nada à escala.
- `IconAmplitude.level(of:)` devolve o RMS da faixa mais alta; quem o leva à escala é o medidor (`IconAmplitudeMeter.advance(to:rms:)`), no mesmo tempo que quem desenha diz. A escala fixa (−50 a −18 dBFS) saiu. `AppDelegate` não mudou.
- `reset` (fim ou pausa da gravação) esquece o ambiente. A prévia de Aparência continua com a amplitude simulada, sem passar pela escala.
- O desenho dos formatos, os relógios e Reduzir Movimento não mudaram. A captura, as faixas, os sinais e a gravação também não.

## Folha antes e depois

`SyntheticNoisyRoom`: ruído constante em −20 dBFS com fala por cima, que chega a −10 dBFS nas sílabas mais fortes. A folha sai de `Timbro --render-icons pasta 2`; a de **antes** foi gerada no primeiro commit da branch (o medidor recebendo o RMS, ainda na escala fixa), com o mesmo desenho da de **depois**.

Antes: [antes/08-ambiente-barulhento.png](antes/08-ambiente-barulhento.png) · [números](antes/08-ambiente-barulhento.txt)

![antes](antes/08-ambiente-barulhento.png)

Depois: [depois/08-ambiente-barulhento.png](depois/08-ambiente-barulhento.png) · [números](depois/08-ambiente-barulhento.txt)

![depois](depois/08-ambiente-barulhento.png)

Entre 12 s e 42 s, a 30 quadros por segundo (900 quadros):

| O que o ícone desenha | Antes | Depois |
|---|---|---|
| Nível (mínimo, mediana, máximo) | 0,94 · 1,00 · 1,00 | 0,04 · 0,59 · 0,86 |
| Quadros no máximo (0,99 ou mais) | 75% | 0% |
| Redondo, Pílula e Quadrado: a barra mais alta, a 3ª (pt) | 27,1 a 28,0 | 13,2 a 25,8 |
| Timbro, barra esquerda (desenho de 100) | 40,4 a 42,0 | 15,2 a 37,9 |
| Timbro, barra direita | 49,9 a 52,0 | 17,4 a 46,9 |
| Orbe, raio (1 é o repouso) | 1,188 a 1,200 | 1,008 a 1,172 |

As folhas 01 a 07 de `--render-icons` (poses, Reduzir Movimento e amplitude simulada) não mudaram: 01 a 05 saem iguais byte a byte entre antes e depois, e 06 e 07 diferem em no máximo 1/255, ruído do desenho (o 06 chega a 2/255 entre duas execuções do mesmo build).

## Critérios de aceite

| Critério | Como está provado |
|---|---|
| Barras variam visivelmente com ruído em −20 dBFS e fala até −10 dBFS, em todos os formatos | `IconAmplitudeTests.noisyRoomMovesEveryStyle` exige que cada formato percorra pelo menos metade da própria amplitude; `noisyRoomIsNotStuckAtTheTop` e `noisyRoomMovesFromTheStart`; folha acima. |
| Repouso parado e de graça | `IconMotion.frameRate` não mudou (`IconMotionTests.frameRates`); ao vivo, nenhum quadro em repouso nem pausado ([verificar-ao-vivo.txt](verificar-ao-vivo.txt), A e D). |
| Silêncio de verdade abaixa as barras; fala baixa em ambiente quieto as levanta | `realSilenceLowersTheBars`, `quietSpeechInAQuietRoomIsVisible`, `quietSpeechAfterALoudRoom`. |
| Reduzir Movimento sem animação | `IconMotionTests.reduceMotionStopsTheClock`; ao vivo, bloco E. |
| Marca fixa | Não se aplica: opção 1. |
| Gravação igual; `make test` e `make lint` | Nada fora de `Interface`, `FloatingIcon` e dos ganchos de depuração mudou no código. [make-test.txt](make-test.txt): 961 testes Swift, 392 do vitest (2 pulados), host e instalação. [make-lint.txt](make-lint.txt): sem erro. |

## TDD

Os testes novos rodaram primeiro contra a escala fixa: 16 falhas, entre elas os cinco formatos ([testes-antes-vermelho.txt](testes-antes-vermelho.txt)). Um deles, a fala baixa logo depois de uma sala barulhenta, eu havia calibrado alto demais: o limite dos primeiros segundos desceu de 0,15 para 0,1 e o da fala já refeita, de 0,6 a partir dos 30 s para 0,5 a partir dos 27 s; a janela da escala desceu de 8 s para 6 s, para ela se refazer mais depressa.

## Ao vivo, numa cópia isolada

[verificar-ao-vivo.sh](verificar-ao-vivo.sh) abre uma cópia do app (outro executável e outro prefixo de depuração) com `--fake-session`. Confere o repouso sem relógio, o RMS da captura chegando ao ícone (0,212), o nível subindo e descendo quando o microfone falso cai e volta (0 a 0,226), a pausa sem relógio e Reduzir Movimento sem relógio. Saída em [verificar-ao-vivo.txt](verificar-ao-vivo.txt).

Os tons do modo falso são constantes: viram o piso, e as barras ficam embaixo. Por isso a linha do nível do ícone em `docs/evidencias/17/verificar-fluxo.sh` passou a conferir o RMS.

## Limites e o que não foi verificado

- **Reunião de verdade:** não foi feita uma gravação real, e o Timbro em uso não foi tocado. Ver o ícone numa reunião barulhenta fica com o Kauan.
- **Ambiente que muda no meio:** um ruído novo e mais alto leva uns 6 s para virar piso (barras altas nesse tempo), e depois de uma sala barulhenta a fala bem mais baixa aparece pouco por uns 5 s.
- **Som sem variação** (um chiado ou um tom constante, sem ninguém falando) deixa as barras embaixo, seja qual for o volume.
- **Uma escala para as duas faixas:** o ícone ouve a mais alta. Com ruído constante e alto num lado, a fala mais baixa do outro pode não mexer as barras. Medir cada faixa na sua escala pediria passar as duas ao ícone (uma linha no `AppDelegate`).
- **CPU:** não medida de novo. O cálculo a mais é ordenar até 61 valores por quadro, só gravando.
- `docs/evidencias/17/verificar-fluxo.sh` não foi rodado de novo: ele se recusa a rodar com um Timbro aberto.
