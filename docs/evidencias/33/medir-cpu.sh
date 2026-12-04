#!/bin/bash
# Mede CPU e memória da separação de vozes durante a gravação (ticket 33) no build Debug com
# `--fake-session`, o motor da Apple **de verdade** (`TIMBRO_FAKE_LIVE=apple`) e o separador de
# verdade (`TIMBRO_FAKE_VOICE_MODELS`), alimentado em tempo real por faixas sintéticas
# (`TIMBRO_FAKE_AUDIO`): sem microfone, sem tocar som, sem rede e sem permissão do macOS. Compara
# com a mesma gravação separando as vozes só ao parar (`TIMBRO_FAKE_LIVE_VOICES=0`), que é o app de
# antes. Fala contínua nas duas faixas: é o pior caso.
#
# A janela de medida (padrão 360 s, depois de 30 s) pega duas janelas inteiras de 180 s. CPU pelo
# tempo consumido (`ps -o time`) do app e dos serviços de fala que nascem durante a medida; memória
# pelo maior `ps -o rss` visto a cada segundo e pelo pico de `footprint` (o `phys_footprint`, que
# conta também o que o CoreML aloca fora do RSS). Depois de parar, mede até o documento salvo.
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo
# de depuração). O build Debug não é otimizado: o número do app vale como teto.
#
#   docs/evidencias/33/medir-cpu.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
synthetic="${TIMBRO_SINTETICO:-$HOME/TimbroProvas/A2/sintetico}"
long="${TIMBRO_FAIXAS_33:-$HOME/TimbroProvas/33}"
models="${TIMBRO_VOICE_MODELS:-$HOME/Library/Application Support/FluidAudio/Models}"
warmup=30
window="${TIMBRO_CPU_JANELA:-360}"
rounds="${TIMBRO_CPU_RODADAS:-1}"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT33c"
prefix="timbro.t33cp." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t33-cpu"
pid=""

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

swap_prefix() { # swap_prefix <origem> <destino>
  python3 - "$1" "$2" "$prefix" <<'PY'
import sys
data = open(sys.argv[1], "rb").read()
old, new = b"timbro.debug.", sys.argv[3].encode()
if old not in data or len(old) != len(new):
    sys.exit(f"não consegui trocar o prefixo de depuração em {sys.argv[1]}")
open(sys.argv[2], "wb").write(data.replace(old, new))
PY
}

isolate() {
  local copy="$work/$name.app"
  ditto "$built" "$copy" || return 1
  mv "$copy/Contents/MacOS/Timbro" "$copy/Contents/MacOS/$name" || return 1
  plutil -replace CFBundleExecutable -string "$name" "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t33cp" \
    "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleName -string "Timbro TESTE" "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleDisplayName -string "Timbro TESTE" "$copy/Contents/Info.plist" || return 1
  local binary swapped=0
  for binary in "$copy/Contents/MacOS/$name" "$copy"/Contents/MacOS/*.dylib; do
    [[ -f "$binary" ]] && grep -q "timbro.debug." "$binary" || continue
    swap_prefix "$binary" "$binary" || return 1
    codesign --force --sign - "$binary" >/dev/null 2>&1 || return 1
    swapped=1
  done
  [[ $swapped == 1 ]] || return 1
  codesign --force --sign - "$copy" >/dev/null 2>&1 || return 1
  swap_prefix "$here/../01/timbro-debug.swift" "$work/gancho.swift" || return 1
  swiftc "$work/gancho.swift" -o "$work/gancho" 2>/dev/null
}

[[ -f "$synthetic/longa.caf" && -f "$long/montada30.caf" ]] || {
  echo "Faltam $synthetic/longa.caf e $long/montada30.caf (docs/evidencias/33/gerar-faixas.py)." >&2
  exit 1
}
[[ -x "$built/Contents/MacOS/Timbro" ]] || make -C "$root" build >/dev/null
mkdir -p "$work/audio"
cp "$synthetic/longa.caf" "$work/audio/microphone.caf"
cp "$long/montada30.caf" "$work/audio/meeting.caf"
isolate || { echo "Não consegui montar a cópia isolada do Timbro." >&2; exit 1; }
app="$work/$name.app/Contents/MacOS/$name"
defaults delete "$suite" 2>/dev/null || true

tool() { "$work/gancho" "$@"; }
speech_pids() { pgrep -x localspeechrecognition | sort -n | tr '\n' ' '; }
seconds_of() { # seconds_of <pid>: tempo de CPU consumido, em segundos
  ps -o time= -p "$1" 2>/dev/null |
    awk '{ n = split($1, p, ":"); s = 0; for (i = 1; i <= n; i++) s = s * 60 + p[i]; printf "%.2f", s }'
}
memory_of() { ps -o rss= -p "$1" 2>/dev/null | awk '{ printf "%.0f", $1 / 1024 }'; } # MB
footprint_of() { # o pico de phys_footprint do processo, em MB
  /usr/bin/footprint "$1" 2>/dev/null | awk '/phys_footprint_peak:/ {
    v = $2; u = $3; if (u == "KB") v /= 1024; if (u == "GB") v *= 1024; printf "%.0f", v; exit }'
}
state_of() {
  tool dump-state "$work/estado.json"
  sleep 0.4
  python3 -c "import json; print(json.load(open('$work/estado.json'))['session']['state'])" 2>/dev/null
}

measure() { # measure <rótulo> <TIMBRO_FAKE_LIVE_VOICES>
  local before new_services app_start app_end p end total=0 service_mb=0
  before=" $(speech_pids)"
  TIMBRO_FAKE_FOLDER="$work/falso" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_LIVE=apple \
    TIMBRO_FAKE_AUDIO="$work/audio" TIMBRO_FAKE_VOICE_MODELS="$models" TIMBRO_FAKE_LIVE_VOICES="$2" \
    TIMBRO_CLICK_THROUGH=1 "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  sleep 2.5
  tool session start
  sleep "$warmup"
  [[ "$(state_of)" == "recording" ]] || { echo "  ($1: não está gravando)"; return 1; }
  new_services=()
  for p in $(speech_pids); do
    [[ "$before" == *" $p "* ]] || new_services+=("$p")
  done
  app_start="$(seconds_of "$pid")"
  declare -a starts=()
  for p in ${new_services[@]+"${new_services[@]}"}; do starts+=("$(seconds_of "$p")"); done
  local peak=0 now deadline=$((SECONDS + window))
  while ((SECONDS < deadline)); do
    now="$(memory_of "$pid")"
    ((now > peak)) && peak=$now
    sleep 1
  done
  app_end="$(seconds_of "$pid")"
  local i=0
  for p in ${new_services[@]+"${new_services[@]}"}; do
    end="$(seconds_of "$p")"
    # Um serviço que saiu no meio (de outra sessão, por exemplo) não entra na conta.
    if [[ -n "$end" && -n "${starts[$i]}" ]]; then
      total="$(awk -v t="$total" -v a="$end" -v b="${starts[$i]}" 'BEGIN { printf "%.2f", t + a - b }')"
      local mb
      mb="$(memory_of "$p")"
      service_mb=$((service_mb + ${mb:-0}))
    else
      echo "  ($1: um serviço de fala saiu durante a medida e ficou de fora)"
    fi
    i=$((i + 1))
  done
  local footprint
  footprint="$(footprint_of "$pid")"
  local idle
  idle="$(memory_of "$pid")"
  printf "%-26s app %5.1f%% (RSS: agora %s MB, maior %s MB; footprint no pico %s MB) | serviço de fala %5.1f%% (%s MB) | juntos %5.1f%%\n" \
    "$1" "$(awk -v a="$app_end" -v b="$app_start" -v w="$window" 'BEGIN { printf "%.1f", (a-b)*100/w }')" \
    "$idle" "$peak" "${footprint:-?}" \
    "$(awk -v t="$total" -v w="$window" 'BEGIN { printf "%.1f", t*100/w }')" "$service_mb" \
    "$(awk -v a="$app_end" -v b="$app_start" -v t="$total" -v w="$window" 'BEGIN { printf "%.1f", (a-b+t)*100/w }')"
  local stopped=$(python3 -c 'import time; print(time.time())')
  tool session stop
  for _ in $(seq 1 600); do
    [[ "$(state_of)" == "saved" ]] && break
    sleep 0.2
  done
  printf "%-26s do parar ao arquivo salvo: %.1f s (%s de gravação; inclui o Debug e o intervalo de 0,6 s da consulta)\n" \
    "" "$(python3 -c "import time; print(time.time() - $stopped)")" "$((warmup + window)) s"
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
  rm -rf "$work/falso"
  sleep 3
}

report="$here/cpu.txt"
{
  echo "CPU e memória do Timbro gravando duas faixas, build Debug, macOS $(sw_vers -productVersion), $(sysctl -n machdep.cpu.brand_string), $(sysctl -n hw.ncpu) núcleos"
  echo "(% de um núcleo; tempo de CPU numa janela de ${window} s depois de ${warmup} s; fala contínua nas duas faixas; transcrição ao vivo com a Apple nas duas rodadas)"
  echo
} >"$report"
for round in $(seq 1 "$rounds"); do
  echo "rodada $round, carga:$(uptime | sed 's/.*load averages*:/ /')" >>"$report"
  measure "vozes só ao parar, $round" 0 >>"$report" 2>&1
  measure "vozes na gravação, $round" 1 >>"$report" 2>&1
  echo "carga ao fim:$(uptime | sed 's/.*load averages*:/ /')" >>"$report"
done
cat "$report"
