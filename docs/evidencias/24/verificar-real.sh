#!/bin/bash
# O Timbro com o **Claude Code de verdade** (build Debug, `--fake-session`,
# `TIMBRO_FAKE_CLAUDE=real`), aberto pelo LaunchServices e com o PATH mínimo do sistema, como quando
# o app é aberto pelo Finder.
#
#   --so-conferir      não gasta: só abre Configurações › Organização e confere que o app achou o
#                      Claude Code e que há login (`claude auth status`)
#   --gastar-o-plano   **faz uma chamada de verdade**: grava a reunião inventada do modo falso, com
#                      uma queda do microfone no meio, e organiza o arquivo
#
# Roda numa cópia isolada do Timbro (outro nome de executável, identificador e prefixo de
# depuração), com preferências, pasta de trabalho e socket próprios, sem microfone, sem som e sem
# permissão do macOS. Nenhuma reunião real é lida ou enviada. Antes de gravar, confere o login com
# `claude auth status`, que não gasta: sem login, para.
#
# Para medir o ticket 30, três variáveis opcionais. A reunião de sempre é curta, uma chamada só:
# `TIMBRO_FAKE_SPEECHES=415` a troca por uma longa inventada (visão geral e quatro partes, que
# **gastam cinco chamadas**); `ORGANIZE_CONCURRENCY=1` ou `3` fixa quantas andam juntas; e
# `ORGANIZE_PART_MODEL=claude-sonnet-5-5` troca o modelo das partes. A saída apaga a anterior em
# `real-no-app/`: guarde-a antes de rodar de novo.
#
#   docs/evidencias/24/verificar-real.sh --so-conferir | --gastar-o-plano
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

mode="${1:-}"
if [[ "$mode" != "--so-conferir" && "$mode" != "--gastar-o-plano" ]]; then
  echo "Escolha --so-conferir (não gasta) ou --gastar-o-plano (uma chamada de verdade)." >&2
  exit 2
fi

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/real-no-app"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT24R"
prefix="timbro.t24rl." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t24-real"
fake="$work/falso"
pid=""

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi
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

copy="$work/$name.app"
[[ -x "$built/Contents/MacOS/Timbro" ]] || make -C "$root" build >/dev/null
ditto "$built" "$copy" || exit 1
mv "$copy/Contents/MacOS/Timbro" "$copy/Contents/MacOS/$name"
plutil -replace CFBundleExecutable -string "$name" "$copy/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t24rl" "$copy/Contents/Info.plist"
swap_prefix "$copy/Contents/MacOS/$name" "$copy/Contents/MacOS/$name" || exit 1
codesign --force --sign - "$copy" >/dev/null 2>&1 || exit 1
swap_prefix "$here/../01/timbro-debug.swift" "$work/gancho.swift" || exit 1
swiftc "$work/gancho.swift" -o "$work/gancho" 2>/dev/null || exit 1
if [[ "$mode" == "--gastar-o-plano" ]]; then rm -rf "$out"; report="resultado.txt"; else report="so-conferir.txt"; fi
mkdir -p "$out"
defaults delete "$suite" 2>/dev/null || true
# Desde a D20 (ticket 25), a organização vem desligada: este roteiro a liga no conjunto de teste.
defaults write "$suite" files.organizeWithClaude -bool true
if [[ -n "${ORGANIZE_CONCURRENCY:-}" ]]; then
  defaults write "$suite" organize.concurrency -int "$ORGANIZE_CONCURRENCY"
fi
if [[ -n "${ORGANIZE_PART_MODEL:-}" ]]; then
  defaults write "$suite" organize.partModel "$ORGANIZE_PART_MODEL"
fi

tool() { "$work/gancho" "$@"; }
dump() { tool dump-state "$work/estado.json"; sleep 0.4; }
field() { python3 -c "import json; d=json.load(open('$work/estado.json')); print($1)"; }
wait_until() { # wait_until <expressão python sobre d> [segundos]
  for _ in $(seq 1 $((${2:-40}))); do
    dump
    [[ "$(field "bool($1)" 2>/dev/null)" == "True" ]] && return 0
    sleep 0.2
  done
  echo "   (não chegou: $1)"
  return 1
}
markdown() { find "$fake/Documentos/Reuniões" -name '*.md' 2>/dev/null | head -1; }

main() {
  echo "Timbro aberto pelo LaunchServices, com o Claude Code de verdade, macOS $(sw_vers -productVersion)"
  # O `open` passa adiante o ambiente do terminal: o PATH mínimo vai explícito.
  open -n -g -a "$copy" --env PATH=/usr/bin:/bin:/usr/sbin:/sbin \
    --env TIMBRO_FAKE_FOLDER="$fake" --env TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" \
    --env TIMBRO_FAKE_CLAUDE=real --env TIMBRO_FAKE_SPEECHES="${TIMBRO_FAKE_SPEECHES:-}" \
    --args --fake-session --preferences-suite "$suite"
  sleep 4
  pid="$(pgrep -f "$name.app/Contents/MacOS/$name --fake-session" | head -1)"
  [[ -n "$pid" ]] || { echo "O app não abriu."; return 1; }
  echo "No ambiente do app: $(ps eww -o command= -p "$pid" | tr ' ' '\n' | grep -m1 '^PATH=' | sed "s|$HOME|~|g")"

  tool settings open organizacao; sleep 1
  if ! wait_until "d['settings']['model']['claudeCode']=='Claude Code encontrado e com login'" 30; then
    echo "Estado: $(field "d['settings']['model']['claudeCode']")"
    echo "Sem Claude Code pronto: nada foi gravado nem enviado."
    return 1
  fi
  echo "Configurações › Organização: $(field "d['settings']['model']['claudeCode']")"
  tool settings close; sleep 0.5
  [[ "$mode" == "--so-conferir" ]] && { echo "Só conferência: nada foi gravado nem enviado."; return 0; }

  tool session install-model; sleep 1.5
  tool session start
  wait_until "d['session']['state']=='recording'"
  tool session meet-signals
  wait_until "d['bridge']['fakeSignals']['sent']==d['bridge']['fakeSignals']['scheduled']>0" 60
  tool session mic-drop; sleep 3
  tool session mic-sound; sleep 2
  tool session stop
  wait_until "d['session']['state']=='saved'" 60 || return 1
  cp "$(markdown)" "$out/antes.md"
  local started=$SECONDS
  wait_until "d['organization']['status'] in ('organized','failed')" 600
  echo "Organização: $(field "d['organization']['status']") $(field "d['organization']['failure']") em cerca de $((SECONDS - started)) s"
  echo "Painel: $(field "d['voices']['savedNote'].splitlines()[0]")"
  echo "Chamadas ao Claude: $(field "d['organization']['claude']['calls']")"
  cp "$(markdown)" "$out/depois.md"
  [[ "$(field "d['organization']['status']")" == organized ]] || return 1
  tool session dismiss; sleep 1.5
  # Pelo PID: o log unificado dá à cópia o nome do binário de origem.
  /usr/bin/log show --last 10m --style compact \
    --predicate "subsystem == \"com.kauanbarateli.timbro\" AND processID == $pid" 2>/dev/null \
    | grep -E 'Claude |Organiza' | sed -E 's/^.*\] \[[^]]*\] //' | tee "$out/log.txt"
}

main > "$work/relatorio.txt" 2>&1
status=$?
cp "$work/relatorio.txt" "$out/$report"
cat "$out/$report"
exit "$status"
