#!/bin/bash
# Mede a CPU da transcrição durante a gravação em Debug e em Release (ticket 32), com o roteiro do
# ticket 28 (`docs/evidencias/28/medir-cpu.sh`) em pares: o mesmo modo no Debug e logo depois no
# Release, com a carga anotada.
#
# O app Release não tem o `--fake-session`, que só existe com DEBUG. Para medir sem microfone, este
# roteiro compila uma cópia **só para a medida** com a otimização do Release e os ganchos
# (`SWIFT_ACTIVE_COMPILATION_CONDITIONS` com `DEBUG` somado ao que os pacotes já definem), numa
# pasta `.noindex` à parte. Ela nunca é instalada: o `update-app.sh` recusa um build com ganchos.
#
# Como no 28: `--fake-session` com o motor da Apple **de verdade** (`TIMBRO_FAKE_LIVE=apple`),
# alimentado em tempo real por faixas sintéticas, sem microfone, sem som, sem rede e sem permissão
# do macOS. Cada app é uma cópia isolada (outro executável, outro identificador e outro prefixo de
# depuração). Mede o tempo de CPU consumido numa janela de 60 s depois de 30 s de aquecimento, do
# app e do serviço de fala do sistema que nasceu durante a medida.
#
#   docs/evidencias/32/medir-cpu.sh [rodadas, padrão 2]
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
rounds="${1:-2}"
synthetic="${TIMBRO_SINTETICO:-$HOME/TimbroProvas/A2/sintetico}"
warmup=30
window="${TIMBRO_CPU_JANELA:-60}"
work="$(cd "$(mktemp -d)" && pwd -P)"
suite="com.kauanbarateli.timbro.t32-cpu"
out="$here/medidas"
debug_app="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
release_derived="$root/build/medida.noindex/DerivedData"
release_app="$release_derived/Build/Products/Release/Timbro.app"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
pid=""

cleanup() {
  local domain
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  for domain in "$suite" com.kauanbarateli.timbro.TimbroT32D com.kauanbarateli.timbro.TimbroT32R; do
    defaults delete "$domain" >/dev/null 2>&1 || true
    rm -f "$HOME/Library/Preferences/$domain.plist"
  done
  rm -rf "$work"
}
trap cleanup EXIT

[[ -f "$synthetic/longa.caf" && -f "$synthetic/3vozes.caf" ]] || {
  echo "Faltam as faixas sintéticas em $synthetic (longa.caf e 3vozes.caf)." >&2
  exit 1
}
echo "Compilando o Debug…"
make -C "$root" build >"$work/build-debug.log" 2>&1 || { tail -20 "$work/build-debug.log"; exit 1; }
echo "Compilando o Release com os ganchos, só para medir…"
mkdir -p "$release_derived"
xcodebuild -project "$root/App/Timbro.xcodeproj" -scheme Timbro -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath "$release_derived" \
  -clonedSourcePackagesDirPath "$root/build/DerivedData/SourcePackages" \
  build 'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) DEBUG' >"$work/build-release.log" 2>&1 ||
  { grep -E 'error:' "$work/build-release.log" | sort -u | head -20; exit 1; }
"$lsregister" -u "$release_app" 2>/dev/null || true
grep -q -- "-O " "$work/build-release.log" || echo "AVISO: não achei -O no log do Release"

mkdir -p "$work/audio" "$out"
cp "$synthetic/longa.caf" "$work/audio/microphone.caf"
cp "$synthetic/3vozes.caf" "$work/audio/meeting.caf"

swap_prefix() { # swap_prefix <origem> <destino> <prefixo>
  python3 - "$1" "$2" "$3" <<'PY'
import sys
data = open(sys.argv[1], "rb").read()
old, new = b"timbro.debug.", sys.argv[3].encode()
if old not in data or len(old) != len(new):
    sys.exit(f"não consegui trocar o prefixo de depuração em {sys.argv[1]}")
open(sys.argv[2], "wb").write(data.replace(old, new))
PY
}

isolate() { # isolate <app compilado> <nome> <prefixo>
  local copy="$work/$2.app"
  ditto "$1" "$copy" || return 1
  mv "$copy/Contents/MacOS/Timbro" "$copy/Contents/MacOS/$2" || return 1
  plutil -replace CFBundleExecutable -string "$2" "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.$2" \
    "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleName -string "Timbro TESTE" "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleDisplayName -string "Timbro TESTE" "$copy/Contents/Info.plist" || return 1
  swap_prefix "$copy/Contents/MacOS/$2" "$copy/Contents/MacOS/$2" "$3" || return 1
  codesign --force --sign - "$copy" >/dev/null 2>&1 || return 1
  swap_prefix "$here/../01/timbro-debug.swift" "$work/$2.swift" "$3" || return 1
  swiftc "$work/$2.swift" -o "$work/gancho-$2" 2>/dev/null
}
isolate "$debug_app" TimbroT32D "timbro.t32dp." || { echo "Não montei a cópia Debug." >&2; exit 1; }
isolate "$release_app" TimbroT32R "timbro.t32rp." || { echo "Não montei a cópia Release." >&2; exit 1; }
defaults delete "$suite" 2>/dev/null || true

speech_pids() { pgrep -x localspeechrecognition | sort -n | tr '\n' ' '; }
seconds_of() { # seconds_of <pid>: tempo de CPU consumido, em segundos
  ps -o time= -p "$1" 2>/dev/null |
    awk '{ n = split($1, p, ":"); s = 0; for (i = 1; i <= n; i++) s = s * 60 + p[i]; printf "%.2f", s }'
}
memory_of() { ps -o rss= -p "$1" 2>/dev/null | awk '{ mb = $1 / 1024 } END { printf "%.0f", mb }'; } # MB
# Testes e compilações de outras sessões no ar: o serviço de fala não diz de quem é.
neighbours() { ps -A -o command= | grep -cE "swiftpm-testing-helper|swift-build|xcodebuild" | tr -d ' '; }
load() { uptime | sed 's/.*load averages*: //'; }
state_of() { # state_of <nome>
  rm -f "$work/estado.json"
  "$work/gancho-$1" dump-state "$work/estado.json"
  sleep 0.4
  python3 -c "import json; print(json.load(open('$work/estado.json'))['session']['state'])" 2>/dev/null
}

# measure_once <rótulo> <nome da cópia> <desligado|ao vivo>: escreve a linha, ou devolve 2 quando a
# janela não vale (o serviço de fala que nasceu não pode ser atribuído a este app).
measure_once() {
  local label="$1" name="$2" mode="$3" before born after app_start app_end p total=0 service_mb=0 began
  local count=0 clean=1
  before=" $(speech_pids)"
  began="$(load), $(neighbours) teste(s) ou compilação(ões) de outras sessões"
  TIMBRO_FAKE_FOLDER="$work/falso" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_LIVE=apple \
    TIMBRO_FAKE_AUDIO="$work/audio" TIMBRO_CLICK_THROUGH=1 \
    "$work/$name.app/Contents/MacOS/$name" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  sleep 3
  "$work/gancho-$name" session start
  sleep "$warmup"
  if [[ "$(state_of "$name")" != "recording" ]]; then
    echo "  ($label: não está gravando)"
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    pid=""
    return 1
  fi
  born=()
  for p in $(speech_pids); do
    [[ "$before" == *" $p "* ]] || born+=("$p")
  done
  count=${#born[@]}
  app_start="$(seconds_of "$pid")"
  local starts=()
  for p in ${born[@]+"${born[@]}"}; do starts+=("$(seconds_of "$p")"); done
  sleep "$window"
  app_end="$(seconds_of "$pid")"
  # Desligado, o app não abre o serviço (ticket 28): o que nascer é de outro e fica fora. Ao vivo,
  # vale a janela com um serviço novo, o mesmo no começo e no fim.
  if [[ "$mode" == "ao vivo" ]]; then
    after=()
    for p in $(speech_pids); do
      [[ "$before" == *" $p "* ]] || after+=("$p")
    done
    [[ $count -eq 1 && "${after[*]-}" == "${born[*]-}" ]] || clean=0
    if [[ $clean -eq 1 ]]; then
      total="$(awk -v a="$(seconds_of "${born[0]}")" -v b="${starts[0]}" 'BEGIN { printf "%.2f", a - b }')"
      service_mb="$(memory_of "${born[0]}")"
    fi
  else
    count=0
  fi
  if [[ $clean -eq 1 ]]; then
    printf "%-30s app %5.1f%% (%s MB) | serviço de fala %5.1f%% (%s processo(s), %s MB) | juntos %5.1f%% | carga %s\n" \
      "$label" "$(awk -v a="$app_end" -v b="$app_start" -v w="$window" 'BEGIN { printf "%.1f", (a-b)*100/w }')" \
      "$(memory_of "$pid")" "$(awk -v t="$total" -v w="$window" 'BEGIN { printf "%.1f", t*100/w }')" \
      "$count" "$service_mb" \
      "$(awk -v a="$app_end" -v b="$app_start" -v t="$total" -v w="$window" 'BEGIN { printf "%.1f", (a-b+t)*100/w }')" \
      "$began"
  fi
  "$work/gancho-$name" session stop
  for _ in $(seq 1 240); do
    [[ "$(state_of "$name")" == "saved" ]] && break
    sleep 0.5
  done
  "$work/gancho-$name" session dismiss
  sleep 0.5
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
  rm -rf "$work/falso"
  sleep 3
  [[ $clean -eq 1 ]] || return 2
}

measure() { # measure <rótulo> <nome da cópia> <modo>: repete a janela que não vale
  local attempt status
  for attempt in 1 2 3 4; do
    measure_once "$@"
    status=$?
    [[ $status -eq 2 ]] || return $status
    echo "  ($1: apareceu ou sumiu serviço de fala de outro processo na janela; repetindo, tentativa $attempt)"
  done
  echo "  ($1: sem janela que valha em 4 tentativas)"
}

report="$out/cpu.txt"
{
  echo "CPU do Timbro gravando duas faixas, Debug contra Release, macOS $(sw_vers -productVersion), $(sysctl -n machdep.cpu.brand_string), $(sysctl -n hw.ncpu) núcleos"
  echo "(% de um núcleo; tempo de CPU numa janela de ${window} s depois de ${warmup} s; fala contínua nas duas faixas)"
  echo
} >"$report"
for round in $(seq 1 "$rounds"); do
  for mode in desligado "ao vivo"; do
    if [[ "$mode" == desligado ]]; then
      defaults write "$suite" processing.liveTranscription -bool false
    else
      defaults delete "$suite" processing.liveTranscription 2>/dev/null || true
    fi
    measure "Debug · $mode, $round" TimbroT32D "$mode" >>"$report" 2>&1
    if [[ "$mode" == desligado ]]; then
      defaults write "$suite" processing.liveTranscription -bool false
    else
      defaults delete "$suite" processing.liveTranscription 2>/dev/null || true
    fi
    measure "Release · $mode, $round" TimbroT32R "$mode" >>"$report" 2>&1
  done
done
{
  echo
  echo "clientes do serviço de fala abertos no fim: $(speech_pids | wc -w | tr -d ' ')"
} >>"$report"
cat "$report"
