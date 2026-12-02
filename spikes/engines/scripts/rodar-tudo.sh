#!/bin/bash
# Prova A2 · roda cada motor nas faixas sintéticas, uma execução por vez (o fator de tempo real não vale com outra carga pesada).
# Pula o que já tem resultado. Não roda o SpeechTranscriber da Apple: ele pode abrir o pedido de Reconhecimento de Fala
# (veja ROTEIRO.md). Saída em ~/TimbroProvas/A2/resultados, fora do git.
set -u
cd "$(dirname "$0")/.."
BIN=.build/release/timbro-engines
IN=~/TimbroProvas/A2/sintetico
OUT=~/TimbroProvas/A2/resultados
mkdir -p "$OUT"

rodar() {  # motor modelo faixa [passadas]
  local engine=$1 model=$2 track=$3 passes=${4:-2}
  local slug=${model//\//_}
  if [ -f "$OUT/$track.$engine-$slug.json" ]; then echo "já existe: $track $engine $model"; return; fi
  echo "── $engine $model · $track"
  $BIN transcribe --engine "$engine" --model "$model" --audio "$IN/$track.caf" --out "$OUT" --passes "$passes" 2>&1 | tee -a "$OUT/log.txt"
}

diarizar() {  # faixa
  local track=$1
  if [ -f "$OUT/$track.diar-offline.json" ]; then echo "já existe: diarização $track"; return; fi
  echo "── diarização offline · $track"
  $BIN diarize --engine offline --audio "$IN/$track.caf" --out "$OUT" 2>&1 | tee -a "$OUT/log.txt"
}

MODELOS_WHISPERKIT=(large-v3-v20240930_turbo large-v3-v20240930_turbo_632MB small)
for track in 1voz 3vozes 1voz-ruido 3vozes-ruido; do
  for m in "${MODELOS_WHISPERKIT[@]}"; do rodar whisperkit "$m" "$track"; done
  rodar parakeet v3 "$track"
done
# A faixa longa mede fator de tempo real e memória em 10 min de áudio: uma passada, com o modelo já compilado.
for m in "${MODELOS_WHISPERKIT[@]}"; do rodar whisperkit "$m" longa 1; done
rodar parakeet v3 longa 1

for track in 1voz 3vozes 3vozes-ruido; do diarizar "$track"; done
