#!/bin/bash
# Verifica o ticket 39 (corte de silêncio antes do motor) no app de verdade (build Debug,
# `--fake-session`), com os motores, o separador de vozes e o detector de voz falsos: sem microfone,
# sem som, sem permissão do macOS, sem rede e sem tocar nas preferências, nas pastas ou nas sessões
# de quem usa a máquina. O resto é o código real: `Session`, gravadores, preparo, exportador.
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo de
# depuração): os comandos daqui não chegam ao Timbro de quem usa a máquina, nem os dele chegam à
# cópia. Ela aparece no Dock como **Timbro TESTE**, e os cliques de quem usa o Mac a atravessam.
#
#   A  desligado (o padrão): o motor lê as faixas gravadas
#   B  ligado, com as faixas cheias de som: nada a cortar, e o motor lê as faixas gravadas
#   C  ligado, com a reunião muda: a faixa dela não vai ao motor
#   D  ligado, com o microfone caído no meio: o motor lê a cópia sem a pausa, e a fala depois dela
#      volta ao instante da gravação
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou.
#
#   docs/evidencias/39/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT39"
prefix="timbro.t39vf." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t39-verificacao"
pid=""
failures=0
fake="$work/falso"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  # A cópia sai do LaunchServices antes de sumir: o Mac mostra um Timbro só.
  "$lsregister" -u "$work/$name.app" >/dev/null 2>&1 || true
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

isolate() { # a cópia do app e o gancho com o prefixo dela
  local copy="$work/$name.app"
  ditto "$built" "$copy" || return 1
  mv "$copy/Contents/MacOS/Timbro" "$copy/Contents/MacOS/$name" || return 1
  plutil -replace CFBundleExecutable -string "$name" "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t39vf" \
    "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleName -string "Timbro TESTE" "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleDisplayName -string "Timbro TESTE" "$copy/Contents/Info.plist" || return 1
  # O código do build Debug pode estar numa biblioteca ao lado do executável.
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

tool() { "$work/gancho" "$@"; }
launch() {
  env TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" \
    TIMBRO_FAKE_KEEP_AUDIO=1 TIMBRO_CLICK_THROUGH=1 \
    "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  sleep 2.5
  tool session diarization-model-present
  tool session parakeet-model-present
}
quit_app() {
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
  sleep 1
}
alive() {
  [[ -z "$pid" ]] || kill -0 "$pid" 2>/dev/null && return 0
  echo "  ABORTADO: a cópia de teste foi encerrada por fora (pelo Dock, por exemplo). Rode de novo."
  exit 4
}
dump() { alive; tool dump-state "$work/estados/$1.json"; sleep 0.4; }
field() { python3 -c "import json; d=json.load(open('$work/estados/$1.json')); print($2)"; }
now() { # now <expressão sobre d, o estado de agora>
  dump now >/dev/null
  field now "$1" 2>/dev/null
}
wait_for() { # wait_for <expressão> <valor> [segundos]
  for _ in $(seq 1 $((${3:-40} * 2))); do
    [[ "$(now "$1")" == "$2" ]] && return 0
    sleep 0.1
  done
  echo "   (não chegou: $1 == $2; está em $(now "$1"))"
  return 1
}
wait_state() { wait_for "d['session']['state']" "$1" "${2:-40}"; }
wait_version() { wait_for "str(d['session']['state']) + ' ' + str(d['session']['savedVersion'])" "saved $1" 60; }
check() { # check <descrição> <comando de teste>
  if eval "$2" >/dev/null 2>&1; then echo "  ok      $1"; else echo "  FALHOU  $1"; failures=$((failures + 1)); fi
}
fresh() { # zera a pasta falsa e as preferências entre cenários
  rm -rf "${fake:?}"
  defaults delete "$suite" 2>/dev/null || true
}
folder() { ls -dt "$fake"/Sessoes/*/ 2>/dev/null | head -1 | sed 's:/$::'; }
md() { ls -t "$fake"/Documentos/Reuniões/*.md 2>/dev/null | head -1; }
engines="$fake/pedidos-ao-motor.jsonl"
asked() { # asked <expressão python sobre r, os pedidos ao motor>
  python3 -c "
import json, os
r = [json.loads(l) for l in open('$engines')] if os.path.exists('$engines') else []
print($1)"
}
tracks() { asked "';'.join(x['engine'] + ' ' + x['track'] + ' ' + ','.join(x.get('preparos') or ['-']) for x in r[${1:-0}:])"; }
lines() { [[ -f "$engines" ]] && wc -l <"$engines" | tr -d ' ' || echo 0; }
sums() { (cd "$(folder)" && shasum microfone.caf remota.caf); }
leftovers() { find "$(folder)" -name '*preparada*' -o -name '*filtrada*' | wc -l | tr -d ' '; }
prepared() { # prepared <expressão sobre t, o que o preparo disse de cada faixa>
  now "(lambda t: $1)(d['preparation']['tracks'])"
}
record() { # record <segundos>: grava, para e espera salvar
  tool session start
  wait_state recording 20
  sleep "$1"
  tool session stop
  wait_state saved 60
}

main() {
  echo "Cópia isolada do Timbro com --fake-session e os motores falsos, macOS $(sw_vers -productVersion)"
  echo

  echo "== A · desligado, o padrão =="
  fresh
  launch
  check "salva" "record 8"
  check "o motor lê as faixas gravadas, sem preparo" \
    "[[ \"\$(tracks)\" == 'apple microfone.caf -;apple remota.caf -' ]]"
  check "o dump-state diz que o corte está desligado" \
    "[[ \$(now \"(d['preparation']['silenceCut'], len(d['preparation']['tracks']))\") == '(False, 0)' ]]"
  quit_app

  echo
  echo "== B · ligado, sem pausas =="
  fresh
  defaults write "$suite" processing.audioPrep.silenceCut -bool true
  launch
  check "salva" "record 8"
  check "sem pausa a cortar, o motor lê as faixas gravadas" \
    "[[ \"\$(tracks)\" == 'apple microfone.caf -;apple remota.caf -' ]]"
  check "o dump-state diz que está ligado, e nada saiu" \
    "[[ \$(prepared '[(x[\"track\"], x[\"poupado\"], x[\"semFala\"]) for x in t]') == \"[('microfone.caf', 0, False), ('remota.caf', 0, False)]\" ]]"
  quit_app

  echo
  echo "== C · ligado, com a reunião muda =="
  fresh
  defaults write "$suite" processing.audioPrep.silenceCut -bool true
  launch
  tool session remote-silent
  check "salva" "record 8"
  check "a faixa sem fala não vai ao motor" "[[ \"\$(tracks)\" == 'apple microfone.caf -' ]]"
  check "o preparo diz que ela não tinha fala" \
    "[[ \$(prepared '[(x[\"track\"], x[\"semFala\"], x[\"preparos\"]) for x in t]') == \"[('microfone.caf', False, []), ('remota.caf', True, ['corte'])]\" ]]"
  cp "$(md)" "$out/C-reuniao.md"
  dump c
  python3 -c "import json; d=json.load(open('$work/estados/c.json')); print(json.dumps(d['preparation'], indent=2, ensure_ascii=False, sort_keys=True))" >"$out/C-dump-state.json"
  quit_app

  echo
  echo "== D · ligado, com o microfone caído no meio =="
  fresh
  defaults write "$suite" processing.audioPrep.silenceCut -bool true
  launch
  tool session start
  wait_state recording 20
  sleep 4
  tool session mic-drop
  sleep 12
  tool session mic-sound
  sleep 10
  tool session stop
  check "salva" "wait_state saved 60"
  check "o motor lê a cópia do microfone sem a pausa" \
    "[[ \"\$(tracks)\" == 'apple microfone-preparada.caf corte;apple remota.caf -' ]]"
  check "o preparo poupou a maior parte da pausa" \
    "[[ \$(prepared 'round(t[0][\"poupado\"]) >= 9') == True ]]"
  check "a fala depois da pausa volta ao instante da gravação" \
    "grep -Eq '^\\*\\*00:00:(1[4-9]|2[0-2]) · Você' \"\$(md)\""
  check "a cópia some da pasta da sessão" "[[ \$(leftovers) == 0 ]]"
  cp "$(md)" "$out/D-reuniao.md"
  cp "$engines" "$out/D-pedidos-ao-motor.jsonl"
  dump d
  python3 -c "import json; d=json.load(open('$work/estados/d.json')); print(json.dumps(d['preparation'], indent=2, ensure_ascii=False, sort_keys=True))" >"$out/D-dump-state.json"
  quit_app

  echo
  echo "falhas: $failures"
  return "$failures"
}

[[ -d "$built" ]] || make -C "$root" build >/dev/null || { echo "O build falhou." >&2; exit 1; }
rm -rf "$out"
mkdir -p "$out" "$work/estados"
isolate || { echo "Não consegui montar a cópia isolada do Timbro." >&2; exit 1; }
app="$work/$name.app/Contents/MacOS/$name"
defaults delete "$suite" 2>/dev/null || true

# Sem `| tee`: o `pid` do que está aberto precisa ficar neste shell, para o `cleanup` encerrá-lo.
main >"$out/resultado.txt" 2>&1
status=$?
sed -i '' -e "s#$work#<tmp>#g" -e "s#$HOME#~#g" "$out"/*.txt "$out"/*.json "$out"/*.md "$out"/*.jsonl 2>/dev/null || true
cat "$out/resultado.txt"
exit "$status"
