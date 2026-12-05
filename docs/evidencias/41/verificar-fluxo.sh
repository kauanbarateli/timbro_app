#!/bin/bash
# Verifica o ticket 41 (o cancelamento de eco) no app de verdade (build Debug, `--fake-session`),
# com os motores, o separador de vozes e o cancelador de eco falsos: sem microfone, sem som, sem
# permissão do macOS, sem rede e sem tocar nas preferências, nas pastas ou nas sessões de quem usa a
# máquina. O resto é o código real: `Session`, gravadores, preparo, montagem, exportador.
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo de
# depuração): os comandos daqui não chegam ao Timbro de quem usa a máquina, nem os dele chegam à
# cópia. Ela aparece no Dock como **Timbro TESTE**, e os cliques de quem usa o Mac a atravessam.
#
#   A  sem o modelo (o padrão da primeira vez): o motor lê as faixas gravadas
#   B  com o modelo: o motor lê a cópia do microfone sem eco, que some; a reunião, a faixa gravada
#   C  com o modelo, Transcrever de novo: passa pelo mesmo caminho
#   D  com o modelo, desligado por preferência: o motor lê as faixas gravadas
#   E  com o modelo, só o microfone: sem referência, o motor lê a faixa gravada
#   F  com o modelo, sem vazamento no som (fones): o motor lê as faixas gravadas
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou.
#
#   docs/evidencias/41/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT41"
prefix="timbro.t41vf." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t41-verificacao"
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
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t41vf" \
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

  echo "== A · sem o modelo do cancelador =="
  fresh
  launch
  check "salva" "record 8"
  check "o motor lê as faixas gravadas" \
    "[[ \"\$(tracks)\" == 'apple microfone.caf -;apple remota.caf -' ]]"
  check "o dump-state diz que está ligado e sem o modelo" \
    "[[ \$(now \"(d['preparation']['echoCancel'], d['preparation']['echoModel'])\") == '(True, False)' ]]"
  quit_app

  echo
  echo "== B · com o modelo =="
  fresh
  launch
  tool session echo-model-present
  local sum
  check "salva" "record 8"
  check "o microfone vai ao motor pela cópia sem eco, a reunião pela faixa gravada" \
    "[[ \"\$(tracks)\" == 'apple microfone-preparada.caf eco;apple remota.caf -' ]]"
  check "a cópia some da pasta da sessão" "[[ \$(leftovers) == 0 ]]"
  check "o texto tem as duas pessoas" "grep -q '· Você' \"\$(md)\" && grep -q 'Participante 1' \"\$(md)\""
  sum="$(sums)"
  dump b
  python3 -c "import json; d=json.load(open('$work/estados/b.json')); print(json.dumps(d['preparation'], indent=2, ensure_ascii=False, sort_keys=True))" >"$out/B-dump-state.json"
  cp "$engines" "$out/B-pedidos-ao-motor.jsonl"
  cp "$(md)" "$out/B-reuniao.md"

  echo
  echo "== C · Transcrever de novo, com o modelo =="
  local before
  before="$(lines)"
  tool session retranscribe:parakeet
  check "o Parakeet termina na versão 2" "wait_version 2"
  check "lendo a cópia do microfone sem eco" \
    "[[ \"\$(tracks $before)\" == 'parakeet microfone-preparada.caf eco;parakeet remota.caf -' ]]"
  check "as faixas gravadas não mudam, e não sobra cópia" "[[ \"\$(sums)\" == '$sum' && \$(leftovers) == 0 ]]"
  cp "$engines" "$out/C-pedidos-ao-motor.jsonl"
  quit_app

  echo
  echo "== D · com o modelo, desligado por preferência =="
  fresh
  defaults write "$suite" processing.audioPrep.echoCancel -bool false
  launch
  tool session echo-model-present
  check "salva" "record 8"
  check "o motor lê as faixas gravadas" \
    "[[ \"\$(tracks)\" == 'apple microfone.caf -;apple remota.caf -' ]]"
  quit_app

  echo
  echo "== E · com o modelo, só o microfone =="
  fresh
  launch
  tool session echo-model-present
  tool session start-mic-only
  wait_state recording 20
  sleep 8
  tool session stop
  check "salva" "wait_state saved 60"
  check "sem a reunião, o motor lê a faixa gravada" "[[ \"\$(tracks)\" == 'apple microfone.caf -' ]]"
  quit_app

  echo
  echo "== F · com o modelo, sem vazamento no som (fones) =="
  fresh
  launch
  tool session echo-model-present
  tool session echo-leak-absent
  check "salva" "record 8"
  check "sem vazamento, o motor lê as faixas gravadas" \
    "[[ \"\$(tracks)\" == 'apple microfone.caf -;apple remota.caf -' ]]"
  check "o preparo diz que o som foi conferido e não há vazamento" \
    "[[ \$(prepared \"[x['vazamento'] for x in t if x['track'] == 'microfone.caf']\") == '[False]' ]]"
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
