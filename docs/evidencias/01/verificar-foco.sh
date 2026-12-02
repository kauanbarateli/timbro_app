#!/bin/bash
# Verifica, sem permissões especiais do macOS, que o ícone do Timbro aparece sobre apps em tela
# cheia e que abrir o painel Gravar reunião não tira o foco do app da frente.
#
#   A. Um app de teste em tela cheia nativa (Space próprio), como o Firefox faz.
#   B. O Firefox em tela cheia (modo quiosque), com um perfil temporário. Não toca no seu perfil.
#
# O clique no ícone é simulado dentro do próprio Timbro (build Debug), pelo mesmo caminho do mouse.
# Ocupa a tela por cerca de 40 s.
#
#   docs/evidencias/01/verificar-foco.sh
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
work="$(mktemp -d)"
profile="$work/perfil-firefox"
mkdir -p "$profile"
child_pids=()

cleanup() {
  for pid in "${child_pids[@]:-}"; do [[ -n "$pid" ]] && kill "$pid" 2>/dev/null || true; done
  # Só o Firefox deste perfil temporário. Nunca pelo nome: pode haver outros Firefox abertos.
  pkill -f -- "$profile" 2>/dev/null || true
  sleep 1
  rm -rf "$work"
}
trap cleanup EXIT

echo "Versões: macOS $(sw_vers -productVersion), $(/Applications/Firefox.app/Contents/MacOS/firefox --version)"
make -C "$root" run >/dev/null
sleep 2
swiftc "$here/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null
swiftc "$here/tela-cheia-de-teste.swift" -o "$work/tela-cheia-de-teste" 2>/dev/null

click_and_report() {
  local owner="$1"
  echo "-- Antes do clique no ícone"
  swift "$here/estado-das-janelas.swift" Timbro "$owner"
  "$work/timbro-debug" click-icon
  sleep 1.5
  echo "-- Depois do clique no ícone (painel Gravar reunião aberto)"
  swift "$here/estado-das-janelas.swift" Timbro "$owner"
}

echo
echo "== A. App de teste em tela cheia nativa"
"$work/tela-cheia-de-teste" 30 >/dev/null 2>&1 &
child_pids+=($!)
sleep 7
click_and_report "tela-cheia-de-teste"
"$work/timbro-debug" click-icon  # fecha o painel
sleep 1
kill "${child_pids[0]}" 2>/dev/null || true
sleep 3

echo
echo "== B. Firefox em tela cheia (modo quiosque, perfil temporário)"
/Applications/Firefox.app/Contents/MacOS/firefox --kiosk -no-remote -profile "$profile" about:blank \
  >/dev/null 2>&1 &
child_pids+=($!)
sleep 10
click_and_report "Firefox"
