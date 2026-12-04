#!/bin/bash
# Pico de memória (`phys_footprint`) do separador de vozes, em Release, numa faixa remota sintética
# de 30 min (ticket 33): a faixa inteira, como ao parar antes, contra as janelas de 180 s, como
# durante a gravação. Roda os testes opcionais já compilados e olha o processo deles a cada meio
# segundo com o `footprint`. Para as janelas, o resultado da faixa inteira vem de um cache já pronto,
# para o pico ser só o delas. Sem rede, sem microfone e sem tocar som.
#
# Compile antes (`swift build -c release --build-tests -Xswiftc -enable-testing`). Precisa de
# `~/TimbroProvas/33/montada30.caf` (gerar-faixas.py) e do cache `montada30-inteira.json`, que o
# `RealLiveDiarization` escreve com `TIMBRO_LIVEDIAR_CACHE`.
#
#   TIMBRO_LIVEDIAR_CACHE=<pasta com montada30-inteira.json> docs/evidencias/33/medir-memoria.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
long="${TIMBRO_FAIXAS_33:-$HOME/TimbroProvas/33}"
models="${TIMBRO_VOICE_MODELS:-$HOME/Library/Application Support/FluidAudio/Models}"
cache="${TIMBRO_LIVEDIAR_CACHE:?defina TIMBRO_LIVEDIAR_CACHE com montada30-inteira.json}"
audio="$long/montada30.caf"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

[[ -f "$audio" && -f "$cache/montada30-inteira.json" ]] || { echo "Faltam a faixa ou o cache." >&2; exit 1; }

peak_of() { # peak_of <pid>: phys_footprint_peak em MB
  /usr/bin/footprint "$1" 2>/dev/null | awk '/phys_footprint_peak:/ {
    v = $2; u = $3; if (u == "KB") v /= 1024; if (u == "GB") v *= 1024; printf "%.0f", v; exit }'
}

measure() { # measure <rótulo> <filtro> VAR=valor...
  local label="$1" filter="$2" peak=0 now child
  shift 2
  env "$@" swift test --skip-build -c release -Xswiftc -enable-testing \
    --package-path "$root/Packages/TimbroKit" --filter "$filter" >"$work/saida.txt" 2>&1 &
  local runner=$!
  while kill -0 "$runner" 2>/dev/null; do
    # O processo dos testes é filho do `swift test` desta pasta: nunca o de outra sessão.
    child="$(pgrep -P "$runner" -f swiftpm-testing-helper | head -1)"
    if [[ -n "$child" ]]; then
      now="$(peak_of "$child")"
      [[ -n "$now" ]] && ((now > peak)) && peak=$now
    fi
    sleep 0.5
  done
  wait "$runner"
  printf '%-34s pico de footprint %5s MB | %s\n' "$label" "$peak" \
    "$(grep -E '^(ETAPAS|JANELAS montada30 \| 180)|  soma' "$work/saida.txt" | tr '\n' ' ' | sed 's/  */ /g')"
}

report="$here/memoria.txt"
{
  echo "Pico de memória do separador de vozes, Release, faixa remota sintética de 30 min (montada30), $(sysctl -n machdep.cpu.brand_string)"
  echo "Carga:$(uptime | sed 's/.*load averages*:/ /')"
  for round in 1 2; do
    measure "faixa inteira (antes), rodada $round" RealDiarizationStages \
      TIMBRO_STAGES_MODELS="$models" TIMBRO_STAGES_AUDIO="$audio"
    rm -f "$cache/montada30-180-30-90.json"
    measure "janelas de 180 s, rodada $round" RealLiveDiarization \
      TIMBRO_LIVEDIAR_MODELS="$models" TIMBRO_LIVEDIAR_AUDIO="$audio" TIMBRO_LIVEDIAR_CACHE="$cache"
  done
  echo "Carga ao fim:$(uptime | sed 's/.*load averages*:/ /')"
} >"$report" 2>&1
sed -i '' -e "s#$HOME#~#g" "$report"
cat "$report"
