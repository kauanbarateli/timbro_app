# Ticket 36 · medições

Método e decisões. A linha de base completa está em [resultados.md](resultados.md) e
[resultados.json](resultados.json), escritos pelo `make eval`.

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
- WER por faixa com a normalização da avaliação (`EvalNormalizer`, com testes no `make test`).
