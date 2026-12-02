#!/bin/bash
# Mede a CPU do Timbro (build Debug, `--fake-session`) com o `top`, sem o Instruments, que pede a
# permissão de depuração de processos que um agente não tem. Para cada formato do ícone mede:
#
#   repouso    o app aberto, painel recolhido, nada gravando
#   gravando   o microfone falso gravando um tom (a sessão, os medidores e o ícone a 30 quadros por
#              segundo), painel recolhido
#   sem relógio  a mesma gravação com Reduzir Movimento forçado (`TIMBRO_REDUCE_MOTION=1`): o ícone
#              vira uma imagem parada. A diferença para a linha anterior é o custo da animação.
#
# O `top` amostra um intervalo de 2 s; a primeira amostra é a média desde o início e não conta.
# O `--fake-session` só existe no build Debug, que não é otimizado: os números dele valem como teto.
# Para uma estimativa mais próxima do app final, compile o mesmo código com otimização e aponte o
# script para ele (veja `docs/evidencias/17/README.md`). Também mede os acordares por segundo do
# processo (IDLEW), mas esse número oscila de zero a centenas entre execuções iguais e não serve de
# conclusão: vale o %CPU.
#
#   docs/evidencias/17/medir-cpu.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
# `TIMBRO_APP` troca o executável (o build com otimização, por exemplo) e `TIMBRO_CPU_NAME` o nome do
# arquivo de saída em `cpu/`.
app="${TIMBRO_APP:-$root/build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro}"
out="$here/cpu"
name="${TIMBRO_CPU_NAME:-cpu}"
work="$(mktemp -d)"
suite="com.kauanbarateli.timbro.t17-cpu"
pid=""

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

busy() {
  local other
  for other in $(pgrep -f "Timbro.app/Contents/MacOS/Timbro"); do
    [[ "$(ps -o comm= -p "$other" 2>/dev/null)" == *"Timbro.app/Contents/MacOS/Timbro" ]] && return 0
  done
  return 1
}
if busy; then
  echo "Já existe um Timbro aberto. Feche-o antes, para ele não receber os comandos de teste." >&2
  exit 1
fi

[[ -x "$app" ]] || make -C "$root" build >/dev/null
mkdir -p "$out"
swiftc "$here/../01/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null
tool() { "$work/timbro-debug" "$@"; }

launch() { # launch <formato> [VAR=valor ...]
  local style="$1"
  shift
  defaults write "$suite" appearance.iconStyle -string "$style"
  env TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" "$@" "$app" --fake-session --preferences-suite "$suite" \
    >/dev/null 2>&1 &
  pid=$!
  sleep 3
}
quit_app() {
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
  sleep 1
}
sample() { # sample: imprime "cpu% acordares/s" (média das amostras depois da primeira)
  top -l 5 -s 2 -pid "$pid" -stats pid,cpu,idlew 2>/dev/null |
    awk -v pid="$pid" '$1 == pid { n++; if (n > 1) { cpu += $2; idle += $3; m++ } }
      END { if (m) printf "%.1f %.0f", cpu / m, idle / m; else print "? ?" }'
}
wait_saved() {
  for _ in $(seq 1 120); do
    tool dump-state "$work/estado.json"
    sleep 0.4
    [[ "$(python3 -c "import json; print(json.load(open('$work/estado.json'))['session']['state'])" 2>/dev/null)" == "saved" ]] && return 0
  done
  return 1
}

{
  echo "CPU do Timbro, build Debug com --fake-session, macOS $(sw_vers -productVersion), $(sysctl -n machdep.cpu.brand_string)"
  echo "(% de um núcleo; acordares por segundo entre parênteses; média de 4 amostras de 2 s)"
  echo
  printf "%-10s %-22s %-22s %-22s\n" "formato" "repouso" "gravando" "gravando sem relógio"
  for style in round pill square orb timbro; do
    launch "$style"
    idle="$(sample)"
    tool session start
    sleep 3
    recording="$(sample)"
    tool session stop
    wait_saved
    tool session dismiss
    quit_app
    launch "$style" TIMBRO_REDUCE_MOTION=1
    tool session start
    sleep 3
    still="$(sample)"
    tool session stop
    wait_saved
    quit_app
    row() { set -- $1; printf "%s%% (%s)" "$1" "$2"; }
    printf "%-10s %-22s %-22s %-22s\n" "$style" "$(row "$idle")" "$(row "$recording")" "$(row "$still")"
  done
} 2>&1 | tee "$out/$name.txt"
