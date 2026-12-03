#!/bin/bash
# Verifica o ticket 28 (transcrição durante a gravação) no app de verdade (build Debug,
# `--fake-session`) com o motor ao vivo falso (`TIMBRO_FAKE_LIVE=canned`): sem microfone, sem som,
# sem permissão do macOS, sem rede e sem tocar nas preferências, nas pastas ou nas sessões de quem
# usa a máquina. O resto é o código real: `Session`, gravadores, parte salva, recuperação,
# exportador e painel. Os trechos são inventados ("Trecho ao vivo N.", um a cada 4 s de áudio).
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo
# de depuração): os comandos daqui não chegam ao Timbro de quem usa a máquina, nem os dele chegam à
# cópia. Ela aparece no Dock como **Timbro TESTE**, e os cliques de quem usa o Mac atravessam a
# cópia.
#
#   A  ao vivo, com pausa no meio: a parte salva aparece durante a gravação, a parada não lê faixa
#      nenhuma do disco, a parte salva some e o `.md` sai com os trechos ao vivo
#   B  `kill -9`: ao reabrir, **Recuperar** aproveita a parte salva e lê do disco só o resto
#   C  `processing.liveTranscription` desligado: nada ao vivo, as duas faixas inteiras ao parar
#   D  o motor ao vivo falha: as duas faixas inteiras ao parar
#   E  `kill -9` e a parte salva corrompida: as duas faixas inteiras
#   F  `kill -9` e o interruptor desligado antes de reabrir: as duas faixas inteiras
#   G  os logs não levam o texto da reunião
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou.
#
#   docs/evidencias/28/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT28"
prefix="timbro.t28vf." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t28-verificacao"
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
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t28vf" \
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
launch() { # launch <modo do ao vivo falso>
  TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_LIVE="$1" \
    TIMBRO_CLICK_THROUGH=1 "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  pids+=("$pid")
  sleep 2.5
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
documents="$fake/Documentos/Reuniões"
markdown() { find "$documents" -name '*.md' 2>/dev/null | head -1; }
folder() { ls -dt "$fake"/Sessoes/*/ 2>/dev/null | head -1 | sed 's:/$::'; }
requests="$fake/pedidos-ao-motor.jsonl"
asked() { # as faixas que o motor por arquivo leu, em ordem
  [[ -f "$requests" ]] || return 0
  python3 -c "import json; print(' '.join(sorted(json.loads(l)['track'] for l in open('$requests'))))"
}
partial() { # partial <expressão python sobre p, a parte salva>
  python3 -c "import json; p=json.load(open('$(folder)/transcricao-parcial.json')); print($1)" 2>/dev/null
}
manifest() { # manifest <expressão python sobre m, o manifesto>
  python3 -c "import json; m=json.load(open('$(folder)/manifesto.json')); print($1)" 2>/dev/null
}
fresh() { # zera a pasta falsa entre cenários
  rm -rf "${fake:?}"
}
occurrences() { grep -o "$1" "$(markdown)" 2>/dev/null | wc -l | tr -d ' '; }
record_partial() { # grava e espera a parte salva das duas faixas passar dos 8 s
  tool session start
  wait_state recording 20
  for _ in $(seq 1 60); do
    [[ "$(partial "min(t['covered'] for t in p['tracks'].values())>=8 and len(p['tracks'])==2")" == "True" ]] && return 0
    sleep 0.5
  done
  echo "   (a parte salva não chegou aos 8 s)"
  return 1
}
full_tracks="microfone.caf remota.caf"

main() {
  echo "Cópia isolada do Timbro com --fake-session e o motor ao vivo falso, macOS $(sw_vers -productVersion)"
  echo

  echo "== A · ao vivo, com uma pausa no meio =="
  launch canned
  check "a parte salva aparece durante a gravação, com as duas faixas" "record_partial"
  echo "     parte salva: $(partial "', '.join('%s até %.0f s, %d trecho(s)'%(k,t['covered'],len(t['segments'])) for k,t in sorted(p['tracks'].items()))")"
  tool session pause; sleep 3
  check "pausar guarda o que já está finalizado, com a pausa no manifesto" \
    "[[ \$(partial \"all(len(t['segments'])>=2 for t in p['tracks'].values())\") == True && \$(manifest \"len(m.get('pauses') or [])\") == 1 ]]"
  tool session resume; sleep 4
  tool session stop
  check "a sessão fica salva" "wait_state saved 60"
  echo "     faixas lidas do disco: [$(asked)]"
  check "ao parar, nenhuma faixa é lida do disco" "[[ -z \"\$(asked)\" ]]"
  check "a parte salva some depois do documento" \
    "[[ ! -e '$(folder)/transcricao-parcial.json' && -f '$(folder)/documento.json' ]]"
  check "o .md tem os trechos ao vivo das duas faixas" "[[ \$(occurrences 'Trecho ao vivo 1\\.') == 2 ]]"
  cp "$(markdown)" "$out/exemplo-ao-vivo.md"
  quit_app

  echo
  echo "== B · kill -9 no meio: recupera com a parte salva =="
  fresh
  launch canned
  check "a parte salva aparece durante a gravação" "record_partial"
  saved="$(partial "', '.join('%s %.0f'%(k,t['covered']) for k,t in sorted(p['tracks'].items()))")"
  cp "$(folder)/transcricao-parcial.json" "$out/exemplo-parte-salva.json"
  echo ">> kill -9 (PID $pid), com a parte salva: $saved s"
  crash
  launch canned
  check "ao reabrir, a gravação interrompida é oferecida" "wait_state interrupted 20"
  tool session recover
  check "recuperada" "wait_state saved 60"
  echo "     faixas lidas do disco: [$(asked)]"
  check "só o resto de cada faixa é lido do disco" "[[ \"\$(asked)\" == 'microfone-restante.caf remota-restante.caf' ]]"
  check "o .md tem os trechos salvos, uma vez cada, e o resto do arquivo" \
    "[[ \$(occurrences 'Trecho ao vivo 1\\.') == 2 && \$(occurrences 'Trecho ao vivo 2\\.') == 2 && \$(occurrences 'Bom dia, vamos começar') -ge 1 ]]"
  check "o recorte não fica na pasta" "! ls '$(folder)'/*-restante.caf"
  check "a parte salva some depois do documento" "[[ ! -e '$(folder)/transcricao-parcial.json' ]]"
  cp "$(markdown)" "$out/exemplo-recuperada.md"
  quit_app

  echo
  echo "== C · processing.liveTranscription desligado =="
  fresh
  defaults write "$suite" processing.liveTranscription -bool false
  launch canned
  tool session start
  wait_state recording 20
  sleep 8
  check "não há parte salva durante a gravação" "[[ ! -e '$(folder)/transcricao-parcial.json' ]]"
  tool session stop
  check "salva" "wait_state saved 60"
  echo "     faixas lidas do disco: [$(asked)]"
  check "as duas faixas inteiras, como hoje" "[[ \"\$(asked)\" == '$full_tracks' ]]"
  check "o .md não tem trecho ao vivo" "[[ \$(occurrences 'Trecho ao vivo') == 0 ]]"
  quit_app
  defaults delete "$suite" processing.liveTranscription

  echo
  echo "== D · o motor ao vivo falha =="
  fresh
  launch fail
  tool session start
  wait_state recording 20
  sleep 6
  tool session stop
  check "salva" "wait_state saved 60"
  echo "     faixas lidas do disco: [$(asked)]"
  check "as duas faixas inteiras, como hoje" "[[ \"\$(asked)\" == '$full_tracks' ]]"
  quit_app

  echo
  echo "== E · kill -9 e a parte salva corrompida =="
  fresh
  launch canned
  check "a parte salva aparece durante a gravação" "record_partial"
  crash
  printf '{"schema":1,"engine":' >"$(folder)/transcricao-parcial.json"
  launch canned
  check "ao reabrir, a gravação interrompida é oferecida" "wait_state interrupted 20"
  tool session recover
  check "recuperada" "wait_state saved 60"
  echo "     faixas lidas do disco: [$(asked)]"
  check "as duas faixas inteiras, como hoje" "[[ \"\$(asked)\" == '$full_tracks' ]]"
  check "o .md não tem trecho ao vivo" "[[ \$(occurrences 'Trecho ao vivo') == 0 ]]"
  quit_app

  echo
  echo "== F · kill -9 e o interruptor desligado antes de reabrir =="
  fresh
  launch canned
  check "a parte salva aparece durante a gravação" "record_partial"
  crash
  defaults write "$suite" processing.liveTranscription -bool false
  launch canned
  check "ao reabrir, a gravação interrompida é oferecida" "wait_state interrupted 20"
  tool session recover
  check "recuperada" "wait_state saved 60"
  echo "     faixas lidas do disco: [$(asked)]"
  check "as duas faixas inteiras, sem usar a parte salva" "[[ \"\$(asked)\" == '$full_tracks' ]]"
  quit_app
  defaults delete "$suite" processing.liveTranscription

  echo
  echo "== G · o log não leva o texto da reunião =="
  sleep 2
  # Pelo PID: o log unificado dá à cópia o nome do binário de origem.
  local ids
  ids="$(printf ' OR processID == %s' "${pids[@]}")"
  /usr/bin/log show --last 20m --info --debug --style compact \
    --predicate "subsystem == \"com.kauanbarateli.timbro\" AND (${ids# OR })" >"$work/log.txt" 2>/dev/null
  grep -Ei 'vivo|parte salva' "$work/log.txt" \
    | sed -E 's/^[0-9-]+ [0-9:.]+ +[A-Za-z]+ +[A-Za-z0-9]+\[[0-9a-f:]+\] //' | sort | uniq -c >"$out/log-ao-vivo.txt"
  cat "$out/log-ao-vivo.txt"
  check "o log registra a transcrição ao vivo" "grep -qi 'ao vivo' '$out/log-ao-vivo.txt'"
  check "nenhuma linha leva o texto das falas" "! grep -Eq 'Trecho ao vivo [0-9]|Bom dia, vamos|orçamento' '$work/log.txt'"

  echo
  echo "falhas: $failures"
  return "$failures"
}

# Sem `| tee`: o `pid` do que está aberto precisa ficar neste shell, para o `cleanup` encerrá-lo.
main >"$out/resultado.txt" 2>&1
status=$?
sed -i '' -e "s#$work#<tmp>#g" -e "s#$HOME#~#g" "$out"/*.txt "$out"/*.md "$out"/*.json 2>/dev/null || true
cat "$out/resultado.txt"
exit "$status"
