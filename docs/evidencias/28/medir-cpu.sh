#!/bin/bash
# Mede a CPU da transcrição durante a gravação (ticket 28) no build Debug com `--fake-session` e o
# motor da Apple **de verdade** (`TIMBRO_FAKE_LIVE=apple`), alimentado em tempo real por faixas
# sintéticas (`TIMBRO_FAKE_AUDIO`), sem microfone, sem tocar som, sem rede e sem permissão do macOS.
# As duas faixas têm fala o tempo todo (a longa no microfone e a de três vozes, repetida, na
# reunião): é o pior caso, porque numa reunião de verdade uma das faixas costuma estar calada.
#
# Mede por tempo de CPU consumido (`ps -o time`) numa janela de 60 s, depois de 30 s de
# aquecimento, o que não depende de em que instante os resultados chegam (a cada ~15 s). O
# reconhecimento roda num serviço do sistema (`localspeechrecognition`), um por cliente: entra na
# conta o que nasce durante a medida. Repete com `processing.liveTranscription` desligado, que é o
# app de antes, para separar o custo do ticket do custo de gravar.
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo
# de depuração). O build Debug não é otimizado: o número do app vale como teto.
#
#   docs/evidencias/28/medir-cpu.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
synthetic="${TIMBRO_SINTETICO:-$HOME/TimbroProvas/A2/sintetico}"
warmup=30
window="${TIMBRO_CPU_JANELA:-60}"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT28c"
prefix="timbro.t28cp." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t28-cpu"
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
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t28cp" \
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

[[ -f "$synthetic/longa.caf" && -f "$synthetic/3vozes.caf" ]] || {
  echo "Faltam as faixas sintéticas em $synthetic (longa.caf e 3vozes.caf)." >&2
  exit 1
}
[[ -x "$built/Contents/MacOS/Timbro" ]] || make -C "$root" build >/dev/null
mkdir -p "$work/audio"
cp "$synthetic/longa.caf" "$work/audio/microphone.caf"
cp "$synthetic/3vozes.caf" "$work/audio/meeting.caf"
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
state_of() {
  tool dump-state "$work/estado.json"
  sleep 0.4
  python3 -c "import json; print(json.load(open('$work/estado.json'))['session']['state'])" 2>/dev/null
}

measure() { # measure <rótulo>
  local before new_services app_start app_end p start end total=0 service_mb=0 line=""
  before=" $(speech_pids)"
  TIMBRO_FAKE_FOLDER="$work/falso" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_LIVE=apple \
    TIMBRO_FAKE_AUDIO="$work/audio" TIMBRO_CLICK_THROUGH=1 \
    "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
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
  sleep "$window"
  app_end="$(seconds_of "$pid")"
  local i=0
  for p in ${new_services[@]+"${new_services[@]}"}; do
    end="$(seconds_of "$p")"
    total="$(awk -v t="$total" -v a="$end" -v b="${starts[$i]}" 'BEGIN { printf "%.2f", t + a - b }')"
    service_mb=$((service_mb + $(memory_of "$p")))
    i=$((i + 1))
  done
  printf "%-26s app %5.1f%% (%s MB) | serviço de fala %5.1f%% (%s processo(s), %s MB) | juntos %5.1f%%\n" \
    "$1" "$(awk -v a="$app_end" -v b="$app_start" -v w="$window" 'BEGIN { printf "%.1f", (a-b)*100/w }')" \
    "$(memory_of "$pid")" "$(awk -v t="$total" -v w="$window" 'BEGIN { printf "%.1f", t*100/w }')" \
    "${#new_services[@]}" "$service_mb" \
    "$(awk -v a="$app_end" -v b="$app_start" -v t="$total" -v w="$window" 'BEGIN { printf "%.1f", (a-b+t)*100/w }')"
  tool session stop
  for _ in $(seq 1 120); do
    [[ "$(state_of)" == "saved" ]] && break
    sleep 0.5
  done
  tool session dismiss
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
  rm -rf "$work/falso"
  sleep 3
}

# Sem `| tee`: o `pid` do que está aberto precisa ficar neste shell, para o `cleanup` encerrá-lo.
report="$here/cpu.txt"
{
  echo "CPU do Timbro gravando duas faixas, build Debug, macOS $(sw_vers -productVersion), $(sysctl -n machdep.cpu.brand_string), $(sysctl -n hw.ncpu) núcleos"
  echo "(% de um núcleo; tempo de CPU numa janela de ${window} s depois de ${warmup} s; fala contínua nas duas faixas)"
  echo
} >"$report"
for round in 1 2; do
  defaults write "$suite" processing.liveTranscription -bool false
  measure "desligado (antes), $round" >>"$report" 2>&1
  defaults delete "$suite" processing.liveTranscription
  measure "ao vivo (padrão), $round" >>"$report" 2>&1
done
{
  echo
  echo "outros clientes do serviço de fala abertos durante a medida: $(speech_pids | wc -w | tr -d ' ')"
} >>"$report"
cat "$report"
