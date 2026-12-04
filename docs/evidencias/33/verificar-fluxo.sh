#!/bin/bash
# Verifica o ticket 33 (vozes separadas durante a gravação) no app de verdade (build Debug,
# `--fake-session`, `TIMBRO_FAKE_LIVE=canned`) com o separador falso: sem microfone, sem som, sem
# permissão do macOS, sem rede, sem modelo e sem tocar nas preferências, nas pastas ou nas sessões
# de quem usa a máquina. O resto é o código real: `Session`, gravadores, janelas, ligação das vozes,
# `vozes-parciais.json`, recuperação, exportador e painel. O falso ouve em janelas de 12 s que
# repetem 2 e anota cada pedido (`pedidos-de-vozes.jsonl`).
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo
# de depuração): os comandos daqui não chegam ao Timbro de quem usa a máquina, nem os dele chegam à
# cópia. Ela aparece no Dock como **Timbro TESTE**, e os cliques de quem usa o Mac atravessam a
# cópia.
#
#   A  ao vivo: as janelas aparecem salvas durante a gravação, parar só pede a janela do fim, a faixa
#      inteira não é separada e o `vozes-parciais.json` some
#   B  `kill -9` com janelas salvas: ao reabrir, só o resto da faixa é separado
#   C  `kill -9` antes da primeira janela: a faixa inteira
#   D  uma janela falha durante a gravação: a faixa inteira ao parar
#   E  `processing.liveTranscription` desligado: nada em janelas, a faixa inteira ao parar
#   F  `kill -9` e o `vozes-parciais.json` corrompido: a faixa inteira
#   G  os logs não levam o texto da reunião
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou.
#
#   docs/evidencias/33/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT33"
prefix="timbro.t33vf." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t33-verificacao"
pid=""
pids=()
failures=0
fake="$work/falso"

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

isolate() { # a cópia do app e o gancho com o prefixo dela
  local copy="$work/$name.app"
  ditto "$built" "$copy" || return 1
  mv "$copy/Contents/MacOS/Timbro" "$copy/Contents/MacOS/$name" || return 1
  plutil -replace CFBundleExecutable -string "$name" "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t33vf" \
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

[[ -x "$built/Contents/MacOS/Timbro" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out" "$work/estados"
isolate || { echo "Não consegui montar a cópia isolada do Timbro." >&2; exit 1; }
app="$work/$name.app/Contents/MacOS/$name"
defaults delete "$suite" 2>/dev/null || true

tool() { "$work/gancho" "$@"; }
launch() {
  TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_LIVE=canned \
    TIMBRO_CLICK_THROUGH=1 "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  pids+=("$pid")
  sleep 2.5
  tool session diarization-model-present
}
quit_app() {
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
  sleep 1
}
crash() { # kill -9 pelo PID: o app não tem como se despedir
  kill -9 "$pid"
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
wait_state() { # wait_state <estado> [segundos]
  for _ in $(seq 1 $((${2:-40} * 3))); do
    dump poll
    [[ "$(field poll "d['session']['state']" 2>/dev/null)" == "$1" ]] && return 0
  done
  echo "   (não chegou ao estado $1)"
  return 1
}
check() { # check <descrição> <comando de teste>
  if eval "$2" >/dev/null 2>&1; then echo "  ok      $1"; else echo "  FALHOU  $1"; failures=$((failures + 1)); fi
}
folder() { ls -dt "$fake"/Sessoes/*/ 2>/dev/null | head -1 | sed 's:/$::'; }
requests="$fake/pedidos-de-vozes.jsonl"
asked() { # os pedidos ao separador, em ordem: janela:<segundos> ou faixa
  [[ -f "$requests" ]] || return 0
  python3 -c "
import json
print(' '.join('janela:%.0f' % r['segundos'] if r['pedido'] == 'janela' else 'faixa'
               for r in map(json.loads, open('$requests'))))"
}
saved_windows() { # quantas janelas o vozes-parciais.json tem
  python3 -c "import json; print(len(json.load(open('$(folder)/vozes-parciais.json'))['windows']))" 2>/dev/null ||
    echo 0
}
turns() { # turns <expressão python sobre t, os turnos>
  python3 -c "import json; t=json.load(open('$(folder)/turnos-de-voz.json')); print($1)" 2>/dev/null
}
fresh() { rm -rf "${fake:?}"; } # zera a pasta falsa entre cenários
record_windows() { # record_windows <n>: grava até haver n janelas salvas
  tool session start
  wait_state recording 20
  for _ in $(seq 1 120); do
    [[ "$(saved_windows)" -ge "$1" ]] && return 0
    sleep 0.5
  done
  echo "   (as janelas salvas não chegaram a $1)"
  return 1
}

main() {
  echo "Cópia isolada do Timbro com --fake-session e o separador de vozes falso, macOS $(sw_vers -productVersion)"
  echo "Carga da máquina:$(uptime | sed 's/.*load averages*:/ /')"
  echo

  echo "== A · as vozes são separadas durante a gravação =="
  launch
  check "duas janelas aparecem salvas durante a gravação" "record_windows 2"
  echo "     pedidos até parar: [$(asked)]"
  cp "$(folder)/vozes-parciais.json" "$out/exemplo-vozes-parciais.json"
  sleep 2
  tool session stop
  check "a sessão fica salva" "wait_state saved 60"
  echo "     pedidos ao separador: [$(asked)]"
  check "ao parar, só a janela do fim: a faixa inteira não é separada" \
    "[[ \$(asked) != *faixa* && \$(asked | wc -w | tr -d ' ') == 3 ]]"
  check "os turnos ligam as janelas em duas vozes" "[[ \$(turns \"len({x['group'] for x in t})\") == 2 ]]"
  check "o vozes-parciais.json some depois do documento" \
    "[[ ! -e '$(folder)/vozes-parciais.json' && -f '$(folder)/documento.json' ]]"
  dump a
  check "o dump-state mostra os pedidos" \
    "[[ \$(field a \"len(d['voices']['fake']['windowRequests'])\") == 3 && \$(field a \"d['voices']['fake']['wholeTrackRequests']\") == 0 ]]"
  quit_app

  echo
  echo "== B · kill -9 com janelas salvas =="
  fresh
  launch
  check "duas janelas aparecem salvas durante a gravação" "record_windows 2"
  sleep 1
  echo ">> kill -9 (PID $pid), com $(saved_windows) janelas salvas"
  before="$(asked | wc -w | tr -d ' ')"
  crash
  launch
  check "ao reabrir, a gravação interrompida é oferecida" "wait_state interrupted 20"
  tool session recover
  check "recuperada" "wait_state saved 60"
  after="$(asked | cut -d' ' -f$((before + 1))-)"
  echo "     pedidos depois de reabrir: [$after]"
  check "só o resto da faixa é separado: uma janela, e nunca a faixa inteira" \
    "[[ '$after' == janela:* && '$after' != *' '* ]]"
  check "os turnos ligam as janelas em duas vozes" "[[ \$(turns \"len({x['group'] for x in t})\") == 2 ]]"
  check "o vozes-parciais.json some depois do documento" "[[ ! -e '$(folder)/vozes-parciais.json' ]]"
  quit_app

  echo
  echo "== C · kill -9 antes da primeira janela =="
  fresh
  launch
  tool session start
  wait_state recording 20
  sleep 6
  crash
  check "não havia janela salva" "[[ ! -e '$(folder)/vozes-parciais.json' ]]"
  launch
  check "ao reabrir, a gravação interrompida é oferecida" "wait_state interrupted 20"
  tool session recover
  check "recuperada" "wait_state saved 60"
  echo "     pedidos: [$(asked)]"
  check "a faixa inteira é separada" "[[ \"\$(asked)\" == faixa ]]"
  quit_app

  echo
  echo "== D · uma janela falha durante a gravação =="
  fresh
  launch
  tool session voices-window-fail
  tool session start
  wait_state recording 20
  sleep 15
  tool session stop
  check "salva" "wait_state saved 60"
  echo "     pedidos: [$(asked)]"
  check "ao parar, a faixa inteira é separada" "[[ \"\$(asked)\" == 'janela:12 faixa' ]]"
  check "não sobra vozes-parciais.json" "[[ ! -e '$(folder)/vozes-parciais.json' ]]"
  quit_app

  echo
  echo "== E · processing.liveTranscription desligado =="
  fresh
  defaults write "$suite" processing.liveTranscription -bool false
  launch
  tool session start
  wait_state recording 20
  sleep 14
  check "não há janela salva durante a gravação" "[[ ! -e '$(folder)/vozes-parciais.json' ]]"
  tool session stop
  check "salva" "wait_state saved 60"
  echo "     pedidos: [$(asked)]"
  check "só a faixa inteira, como antes" "[[ \"\$(asked)\" == faixa ]]"
  quit_app
  defaults delete "$suite" processing.liveTranscription

  echo
  echo "== F · kill -9 e o vozes-parciais.json corrompido =="
  fresh
  launch
  check "uma janela aparece salva" "record_windows 1"
  crash
  printf '{"schema":1,"windows":' >"$(folder)/vozes-parciais.json"
  before="$(asked | wc -w | tr -d ' ')"
  launch
  check "ao reabrir, a gravação interrompida é oferecida" "wait_state interrupted 20"
  tool session recover
  check "recuperada" "wait_state saved 60"
  after="$(asked | cut -d' ' -f$((before + 1))-)"
  echo "     pedidos depois de reabrir: [$after]"
  check "a faixa inteira é separada" "[[ '$after' == faixa ]]"
  check "o arquivo corrompido some depois do documento" "[[ ! -e '$(folder)/vozes-parciais.json' ]]"
  quit_app

  echo
  echo "== G · o log não leva o texto da reunião =="
  sleep 2
  # Pelo PID: o log unificado dá à cópia o nome do binário de origem.
  local ids
  ids="$(printf ' OR processID == %s' "${pids[@]}")"
  /usr/bin/log show --last 20m --info --debug --style compact \
    --predicate "subsystem == \"com.kauanbarateli.timbro\" AND (${ids# OR })" >"$work/log.txt" 2>/dev/null
  grep -Ei 'vozes' "$work/log.txt" \
    | sed -E 's/^[0-9-]+ [0-9:.]+ +[A-Za-z]+ +[A-Za-z0-9]+\[[0-9a-f:]+\] //' | sort | uniq -c >"$out/log-vozes.txt"
  cat "$out/log-vozes.txt"
  check "o log registra as vozes ao vivo" "grep -qi 'vozes' '$out/log-vozes.txt'"
  check "nenhuma linha leva o texto das falas" "! grep -Eq 'Trecho ao vivo [0-9]|Bom dia, vamos|orçamento' '$work/log.txt'"
  check "nenhuma linha leva impressões de voz" "! grep -Eqi 'embedding|\\[0\\.[0-9]+, ' '$work/log.txt'"

  echo
  echo "falhas: $failures"
  return "$failures"
}

# Sem `| tee`: o `pid` do que está aberto precisa ficar neste shell, para o `cleanup` encerrá-lo.
main >"$out/resultado.txt" 2>&1
status=$?
sed -i '' -e "s#$work#<tmp>#g" -e "s#$HOME#~#g" "$out"/*.txt "$out"/*.json 2>/dev/null || true
cat "$out/resultado.txt"
exit "$status"
