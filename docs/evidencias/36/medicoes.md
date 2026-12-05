# Ticket 36 · medições

Método, linha de base e decisões. A tabela completa, por clipe, está em
[resultados.md](resultados.md) e [resultados.json](resultados.json), escritos pelo `make eval` em
05/12. A saída do `make eval-rapido` está em [eval-rapido.txt](eval-rapido.txt).

## Máquina

Apple M5, 16 GB, 10 núcleos, macOS 27.2.1 (26B131), Xcode 27.2. Na hora das medidas, outras três
sessões rodavam medições pesadas ao mesmo tempo (carga entre 5 e 17). Por isso os tempos valem para
comparar motores dentro da mesma rodada, e não como números absolutos: os motores rodam intercalados
no mesmo processo, a ordem se inverte a cada repetição e o tempo é a mediana. A coluna **carga** da
tabela por clipe guarda a carga antes de cada repetição.

## Método

- Corpus sintético de [`Eval/`](../../../Eval/README.md), gerado por `Eval/gerar.py` em
  `~/TimbroProvas/36/`: duas faixas por clipe, PCM de 16 bits a 16 kHz, a fala a −23 dBFS. Gerar duas
  vezes dá os mesmos bytes (conferido gerando `limpo`, `sem-fones`, `degradado` e `termos-a` numa
  segunda pasta).
- Motores pelo caminho do app: `AppleSpeechTranscriber` por arquivo; ao vivo, a faixa passa pelo
  `TrackRecorder` (pedaços de 100 ms) e pelo `LiveTranscriber`; `ParakeetTranscriber` v3 e Ultra, sem
  e com os **Nomes e termos preferidos** do clipe. As vozes saem do `FluidAudioDiarizer` na faixa da
  reunião, e o documento, do `DocumentBuilder`. Pesos lidos do cache do FluidAudio por atalhos; nada
  de nuvem, nada baixado.
- WER por faixa com a normalização da avaliação (`EvalNormalizer`, com testes no `make test`):
  minúsculas, sem pontuação, números por extenso iguais aos em dígitos, "hum", "é", "né", "tipo" e
  "ah" fora.
- **Termos:** quantas vezes um termo da lista, dito na referência, sai escrito certo (com acento).
  **Sobra:** quantas vezes um termo entra sem ter sido dito.
- **Faixa** e **voz:** cada fala da verdade vale o falante que mais a cobre no tempo, no documento do
  app; faixa certa é Você para o microfone e um participante para a reunião; voz certa casa cada
  pessoa com um participante só. Quem fala junto (fala dupla) não conta para o outro.

## Linha de base (completa, 3 repetições)

17 clipes, 603 falas na verdade, 347 ocorrências de termos. A rodada levou 940 s.

| motor | WER | WER microfone | WER reunião | termos | sobra | faixa | voz | RTF |
|---|---|---|---|---|---|---|---|---|
| Apple (arquivo) | 22,9 % | 16,3 % | 24,9 % | 37/347 | 0 | 569/603 | 526/603 | 0,0104 |
| Apple (ao vivo) | 22,9 % | 16,3 % | 24,9 % | 37/347 | 0 | 569/603 | 526/603 | 0,0108 |
| Parakeet v3 | 12,5 % | 20,0 % | 10,2 % | 96/347 | 0 | 587/603 | 537/603 | 0,0070 |
| Parakeet Ultra | 11,7 % | 18,7 % | 9,6 % | 94/347 | 0 | 586/603 | 537/603 | 0,0064 |
| Parakeet Ultra com termos | 10,6 % | 18,3 % | 8,3 % | 166/347 | 0 | 586/603 | 537/603 | 0,0082 |

WER por conjunto:

| conjunto | Apple | v3 | Ultra | Ultra com termos |
|---|---|---|---|---|
| limpo | 13,7 % | 0,9 % | 0,6 % | 0,6 % |
| termos (3 clipes) | 48,9 % | 27,3 % | 23,5 % | 21,6 % |
| números e datas | 10,1 % | 0,6 % | 0,6 % | 0,6 % |
| misto pt/en | 58,7 % | 33,3 % | 17,3 % | 17,3 % |
| degradado | 22,2 % | 10,3 % | 5,5 % | 5,5 % |
| sem fones | 68,4 % | 73,6 % | 73,3 % | 73,3 % |
| silêncio longo | 13,4 % | 5,2 % | 4,8 % | 4,0 % |
| longa (30 min) | 17,9 % | 8,9 % | 8,6 % | 7,9 % |
| reaproveitado (04 e 31) | 26,9 % | 11,5 % | 12,0 % | 8,2 % |

## O que a linha de base mostra

- **Os textos não mudam entre repetições:** o WER mínimo e o máximo são iguais nas 85 combinações de
  clipe e motor. Uma diferença entre duas rodadas é do código ou do áudio, não do acaso.
- **A Apple ao vivo dá o mesmo WER que por arquivo** neste corpus.
- **Os termos são o ponto mais fraco de todos os motores:** o melhor, o Ultra com a lista, escreve
  certo 48 % das ocorrências; a Apple, 11 %. É a linha de partida dos tickets 37 e 38.
- **Sem fones é o pior caso, e a culpa é o eco:** a reunião vazada no microfone é transcrita de novo
  como fala de **Você** (WER do microfone acima de 200 %). A remoção de eco por semelhança de texto
  prevista na especificação (seção 7) não está implementada. É o controle dos tickets 39 a 41.
- **Fala degradada** (baixa, com zumbido e ruído) separa os motores: 5,5 % no Ultra, 10,3 % no v3 e
  22,2 % na Apple.
- **Silêncio longo não gera texto inventado** em nenhum motor: o WER do microfone fica em 5,6 %.
- **Reunião de 30 minutos:** o documento sai com 318 a 327 das 355 falas na voz certa, e a separação de
  vozes leva 21 s.

## Os pisos do `make eval-rapido`

`Eval/pisos.json` traz, por clipe e motor, o WER máximo, os termos mínimos, a voz mínima e a sobra
máxima, com folga sobre a linha de base. A saída em [eval-rapido.txt](eval-rapido.txt) mostra os dois
casos: todos os pisos passando (114 s) e um piso impossível derrubando o `make`. Quando a linha de base
mudar de propósito: `TIMBRO_EVAL_WRITE_FLOORS=1 make eval-rapido`.

## Limites

- As vozes são do `say`: mais fáceis que as de uma reunião de verdade. Os números comparam motores e
  mudanças entre si, e não dizem o WER de uma reunião real.
- O "sem fones" simula o vazamento com atraso, atenuação e reverberação simples; a sala de verdade
  varia mais.
- O caminho ao vivo é alimentado mais rápido que o tempo real, com a fila grande: mede o texto, não a
  CPU durante a gravação.
