#!/usr/bin/env bash
# Roda a avaliação de transcrição (ticket 36): gera o corpus sintético que faltar e mede os motores.
#
#   Eval/rodar.sh completo    # make eval: todos os clipes, 3 repetições, docs/evidencias/36/
#   Eval/rodar.sh rapido      # make eval-rapido: um clipe de cada conjunto, contra Eval/pisos.json
#
# Tudo se ajusta por variáveis de ambiente (a lista está em RealEvaluationTests.swift e no
# Eval/README.md). Nunca baixa modelo nem chama a nuvem, e nunca toca som.
set -euo pipefail

MODE="${1:-completo}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

AUDIO="${TIMBRO_EVAL_AUDIO:-$HOME/TimbroProvas/36}"
MODELS="${TIMBRO_EVAL_MODELS:-$HOME/Library/Application Support/FluidAudio/Models}"
case "$MODE" in
  completo) OUT="${TIMBRO_EVAL_OUT:-$ROOT/docs/evidencias/36}" ;;
  rapido) OUT="${TIMBRO_EVAL_OUT:-$ROOT/build/eval}" ;;
  *)
    echo "uso: Eval/rodar.sh completo|rapido" >&2
    exit 2
    ;;
esac

for part in parakeet-tdt-0.6b-v3 parakeet-ultra parakeet-ctc-110m-coreml speaker-diarization; do
  if [ ! -d "$MODELS/$part" ]; then
    echo "Falta o modelo $part em $MODELS. A avaliação não baixa modelos: aponte TIMBRO_EVAL_MODELS" >&2
    echo "para uma pasta que os tenha." >&2
    exit 1
  fi
done

/usr/bin/python3 -I "$ROOT/Eval/gerar.py" "$AUDIO"

export TIMBRO_EVAL_AUDIO="$AUDIO"
export TIMBRO_EVAL_MODELS="$MODELS"
export TIMBRO_EVAL_OUT="$OUT"
export TIMBRO_EVAL_MODE="$MODE"
export TIMBRO_EVAL_TEXTS="${TIMBRO_EVAL_TEXTS:-$AUDIO/saidas}"
export TIMBRO_EVAL_FLOORS="${TIMBRO_EVAL_FLOORS:-$ROOT/Eval/pisos.json}"

echo "Avaliação $MODE: corpus em $AUDIO, tabela em $OUT"
exec swift test --package-path "$ROOT/Packages/TimbroKit" -c release -Xswiftc -enable-testing \
  --filter RealEvaluationTests
