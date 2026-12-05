# Avaliação de transcrição

A régua que diz se uma mudança no caminho da transcrição melhora ou piora (ticket 36). Corpus
sintético em pt-BR, com as duas faixas que o app grava, e os motores medidos pelo mesmo caminho do
app. Nada aqui usa reunião real, nada chama a nuvem e nada toca som.

```bash
make eval-rapido
```

```bash
make eval
```

- `make eval-rapido`: os clipes marcados `"rapido": true`, um de cada conjunto, uma repetição cada,
  conferidos contra os pisos de [`pisos.json`](pisos.json). A tabela sai em `build/eval/`. Falha se
  algum motor furar um piso.
- `make eval`: todos os clipes, três repetições por motor, intercaladas. Escreve
  `docs/evidencias/36/resultados.md` e `resultados.json`. Leva dezenas de minutos.

Os dois ficam fora do `make test`: precisam dos pesos do Parakeet e das vozes no cache do FluidAudio
(`~/Library/Application Support/FluidAudio/Models`, o mesmo que o teste do ticket 31 usa, lido por
atalhos numa pasta temporária) e dos modelos de fala da Apple em pt-BR. Eles compilam o pacote em
Release com `-enable-testing`. A normalização e a pontuação têm testes próprios, que rodam no
`make test`.

## O corpus

[`gerar.py`](gerar.py) monta o áudio em `~/TimbroProvas/36/`, fora do git, a partir dos roteiros de
[`roteiros/`](roteiros/): quem fala, o quê, com que voz do `say` (sempre com `-o`, para arquivo), os
termos e os nomes inventados. A geração é determinística: o mesmo roteiro no mesmo macOS dá os mesmos
bytes, e só se refaz o clipe cujo roteiro, gerador ou macOS mudou. `rodar.sh` a chama sozinho.

| Conjunto | O que mede |
|---|---|
| `limpo` | Reunião de 2,4 minutos, quatro vozes, duas falas sobrepostas. |
| `termos` | Três clipes com os mesmos nomes inventados em frases e vozes diferentes, e nomes da lista que ninguém diz. |
| `numeros` | Datas, horas, valores, porcentagens. |
| `misto` | Português com um participante em inglês. |
| `degradado` | O `limpo` com a fala a −35 dBFS, zumbido de 60 Hz e ruído rosa a −45 dBFS. |
| `sem-fones` | O `limpo` com a faixa da reunião vazando no microfone (45 ms de atraso, −15 dB, reflexões). |
| `silencio` | Microfone mudo por minutos, com três falas no fim. `silencio-curto` é a versão rápida. |
| `longa` | Meia hora de reunião sorteada de [`frases.json`](roteiros/frases.json). `longa-curta` é a rápida. |
| `reaproveitado` | As faixas sintéticas dos tickets 04 e 31, quando existem no Mac. |

## As medidas

- **WER** por faixa, depois de normalizar os dois textos
  ([`EvalNormalizer`](../Packages/TimbroKit/Tests/TimbroKitTests/Eval/EvalNormalizer.swift)):
  minúsculas, sem pontuação, números por extenso iguais aos em dígitos (`R$ 250.000` é o mesmo que
  "duzentos e cinquenta mil reais") e sem "hum", "é", "né", "tipo" e "ah". Os acentos contam.
- **Termos:** quantas vezes cada palavra dos termos ditos saiu escrita certa, com acento. **Sobra**:
  palavras da lista que entraram no texto sem ter sido ditas.
- **Faixa** e **voz:** com os tempos de quem fala, o documento é montado pelo `DocumentBuilder` do app,
  com as vozes separadas pelo FluidAudio na faixa da reunião, e cada fala da verdade vale se saiu na
  faixa certa (Você ou participante) e na pessoa certa (participantes casados um a um).
- **Tempo** e **RTF:** a mediana das repetições, o preparo e as duas faixas no motor.

## Os motores

`apple` (arquivo), `apple-vivo` (a faixa passa pelo `TrackRecorder` e pelo `LiveTranscriber`, como
numa gravação), `v3`, `ultra` e `ultra-termos` (o Ultra com a lista de **Nomes e termos preferidos**
do clipe). A nuvem não entra.

## Medir um preparo de áudio

O que muda o áudio antes do motor entra como um **preparo**
([`EvalPreparations.swift`](../Packages/TimbroKit/Tests/TimbroKitTests/Eval/EvalPreparations.swift)):

```swift
struct EvalHighPass: EvalPreparation {
  let name = "passa-alta"
  func prepare(_ tracks: EvalTracks, into folder: URL) async throws -> EvalPrepared {
    // grava as faixas preparadas em `folder` e devolve os caminhos
  }
}
```

- `EvalPreparedTrack.url == nil` tira a faixa do motor.
- `restore` devolve os trechos ao tempo da faixa original: é o mapa de tempo de quem corta silêncio.
- `finish` mexe nos trechos das duas faixas juntas, antes da pontuação: é a regra do eco pelo texto.
- `diarizesPrepared` faz a separação de vozes ouvir a faixa preparada.

Já estão em `EvalPreparations.all`, além do `cru`, os preparos do app (tickets 39 a 41), que usam o
mesmo `AudioPreparation`: `filtro` (ticket 40), `corte` (39), `eco` (a porta pelo som e, com vazamento, o LocalVQE no microfone),
`regra` (a regra do eco pelo texto, por palavra), `regra-especificacao` (a da fala inteira parecida,
para comparar) e `eco+regra` (o padrão do app). `corte`, `eco` e `eco+regra` precisam do detector de
voz e do cancelador em `TIMBRO_EVAL_MODELS` (`silero-vad/`, `localvqe/`). Compare-os nos motores por
arquivo: é por onde o preparo passa no app (ao vivo ele não entra, então `apple-vivo` com um preparo
não corresponde a nada). A coluna **voz** monta o documento pelo `DocumentBuilder`, que já aplica a
regra do eco pelo texto em todos os preparos; o WER e os termos saem dos trechos como o preparo os deixa.

Para um preparo novo, ponha o tipo em `EvalPreparations.all` e rode:

```bash
TIMBRO_EVAL_VARIANTS=cru,passa-alta make eval
```

As tabelas ganham a coluna **preparo**, lado a lado com o `cru`. Para uma volta curta, escolha motores
e conjuntos: `TIMBRO_EVAL_ENGINES=ultra,apple`, `TIMBRO_EVAL_SETS=limpo,degradado`,
`TIMBRO_EVAL_REPEATS=1`, e outra pasta de saída em `TIMBRO_EVAL_OUT`, para não pisar na linha de base.

## Os pisos

[`pisos.json`](pisos.json) guarda o pior que cada motor pode sair em cada clipe rápido: 2 pontos de
WER (ou duas palavras) acima da linha de base, um termo (ou 10 %) a menos, um falso positivo a mais e
10 % das vozes a menos. Quando a linha de base mudar de propósito (motor novo, macOS novo):

```bash
TIMBRO_EVAL_WRITE_FLOORS=1 make eval-rapido
```

Os textos que cada motor ouviu ficam em `~/TimbroProvas/36/saidas/`, para estudar os erros.
