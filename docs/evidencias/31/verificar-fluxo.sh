#!/bin/bash
# Verifica o ticket 31 (Parakeet Ultra no lugar do v3) no app de verdade (build Debug,
# `--fake-session`), sem rede, sem microfone, sem som, sem permissão do macOS e sem tocar nas
# preferências, nas pastas, nas sessões ou nos modelos de quem usa a máquina. Os pesos do Parakeet
# são pastas de mentira em `<pasta de trabalho>/Modelos`, mas passam pela migração de verdade
# (`ParakeetModels`); o download são passos de 250 ms e o transcritor falso anota, em
# `pedidos-ao-motor.jsonl`, o modelo (v3 ou ultra) e os termos que recebeu. O resto é o código
# real: `SettingsModel`, `Session`, manifesto, Markdown e exportador.
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo
# de depuração): os comandos daqui não chegam ao Timbro de quem usa a máquina, nem os dele chegam à
# cópia. Ela aparece no Dock como **Timbro TESTE**; as Configurações são desenhadas sem mostrar a
# janela, e os cliques de quem usa o Mac atravessam a cópia.
#
#   A  só o v3 no disco: o Parakeet segue em uso e escolhível, a tela oferece o Ultra e diz que o
#      v3 não usa os termos
#   B  o download do Ultra falha: o v3 continua em uso e a pasta dele fica
#   C  gravação que começa com o v3 e recebe o Ultra no meio: termina com o v3, sem termos, e a
#      pasta do v3 só sai depois de salva
#   D  gravação nova depois do Ultra: congela o Ultra e os termos chegam a ele
#   E  `kill -9` com o v3 congelado e o Ultra já baixado: ao reabrir, a pasta do v3 fica; a
#      recuperação usa o v3; na abertura seguinte, a pasta sai
#   F  nenhum modelo: o Parakeet é recusado e a sessão sai pela Apple, como no ticket 23
#   G  as capturas da seção Transcrição (o motor, `02` a `02i`), em claro e escuro
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou.
#
#   docs/evidencias/31/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
screens="$here/telas"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT31"
prefix="timbro.t31vf." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t31-verificacao"
pid=""
failures=0
fake="$work/falso"
v3="$fake/Modelos/parakeet-tdt-0.6b-v3"
ultra="$fake/Modelos/parakeet-ultra"

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  defaults delete "com.kauanbarateli.timbro.t31vf" 2>/dev/null || true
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
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t31vf" \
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
rm -rf "$out" "$screens"
mkdir -p "$out/janela-real" "$screens" "$work/estados"
isolate || { echo "Não consegui montar a cópia isolada do Timbro." >&2; exit 1; }
app="$work/$name.app/Contents/MacOS/$name"
defaults delete "$suite" 2>/dev/null || true

tool() { "$work/gancho" "$@"; }
launch() { # launch [keep]: com keep, os modelos falsos ficam como a abertura anterior deixou
  TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" \
    TIMBRO_FAKE_PARAKEET_KEEP="${1:+1}" TIMBRO_CLICK_THROUGH=1 \
    "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  sleep 2.5
  tool settings tab transcricao
  sleep 0.5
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
alive() { # a cópia ainda está rodando, ou o roteiro para aqui
  [[ -z "$pid" ]] || kill -0 "$pid" 2>/dev/null && return 0
  echo "  ABORTADO: a cópia de teste foi encerrada por fora (pelo Dock, por exemplo). Rode de novo."
  exit 4
}
dump() {
  alive
  rm -f "$work/estados/$1.json"
  tool dump-state "$work/estados/$1.json"
  sleep 0.5
}
field() { python3 -c "import json; d=json.load(open('$work/estados/$1.json')); m=d['settings']['model']; print($2)"; }
check() { # check <descrição> <estado> <expressão python sobre d (e m, o modelo) verdadeira>
  if [[ "$(field "$2" "bool($3)" 2>&1)" == "True" ]]; then
    echo "  ok      $1"
  else
    echo "  FALHOU  $1"
    failures=$((failures + 1))
  fi
}
check_file() { # check_file <descrição> <comando de teste>
  if eval "$2" >/dev/null 2>&1; then echo "  ok      $1"; else echo "  FALHOU  $1"; failures=$((failures + 1)); fi
}
wait_until() { # wait_until <expressão python sobre d e m> [segundos]
  local expression="$1" limit="${2:-40}"
  for _ in $(seq 1 $((limit * 3))); do
    dump poll
    [[ "$(field poll "bool($expression)" 2>/dev/null)" == "True" ]] && return 0
  done
  echo "   (não chegou em $limit s: $expression)"
  return 1
}
snapshot() { # a janela inteira, na largura das capturas dos outros tickets
  tool settings snapshot-tall "$out/janela-real/$1.png"
  sleep 0.8
  sips --resampleWidth 640 "$out/janela-real/$1.png" >/dev/null 2>&1
}
manifest_since() { find "$fake/Sessoes" -name manifesto.json -newer "$1" | head -1; }
requests_since() { # requests_since <linhas de antes> <expressão python sobre r, as linhas novas>
  python3 -c "
import json
rows=[json.loads(l) for l in open('$fake/pedidos-ao-motor.jsonl')]
r=rows[$1:]
assert $2, r"
}
request_count() {
  if [[ -f "$fake/pedidos-ao-motor.jsonl" ]]; then wc -l <"$fake/pedidos-ao-motor.jsonl" | tr -d ' '
  else echo 0; fi
}
frozen_model() { # frozen_model <manifesto>
  python3 -c "import json; print(json.load(open('$1'))['instructions'].get('parakeetModel'))"
}
record() { # record <segundos>: grava, para e espera salvar
  tool session start
  sleep "$1"
  tool session stop
  wait_until "d['session']['state']=='saved'" 60
}
dismiss() { tool session dismiss; sleep 1.5; }

main() {
  echo "Cópia isolada do Timbro com --fake-session e --preferences-suite, macOS $(sw_vers -productVersion)"
  echo

  echo "== A · só o v3 no disco =="
  launch
  tool session parakeet-v3-present
  tool settings engine parakeet
  tool settings terms $'Araponga\nSupabase'
  sleep 0.8
  dump A0
  check "o Parakeet segue escolhido e utilizável, com o v3" A0 \
    "m['engine']=='parakeet' and m['canChooseParakeet'] and not m['engineFallsBackToApple'] and m['parakeetUsesV3']"
  check "o Ultra é oferecido (o modelo novo falta) e a tela diz que o v3 não usa os termos" A0 \
    "m['parakeetModel']=='missing' and not m['termsReachEngine']"
  snapshot A0-so-o-v3

  echo
  echo "== B · o download do Ultra falha =="
  tool session parakeet-download-fail
  tool settings parakeet-install
  wait_until "m['parakeetModel'].startswith('failed:')" 20
  dump B0
  check "a falha vira mensagem, e o v3 continua em uso" B0 \
    "m['parakeetModel'].startswith('failed:O download falhou') and m['parakeetUsesV3'] and m['canChooseParakeet']"
  check_file "a pasta do v3 continua no disco" "[[ -f '$v3/pronto' && ! -e '$ultra/pronto' ]]"
  snapshot B0-download-falhou
  tool session parakeet-download-ok

  echo
  echo "== C · começa com o v3, o Ultra chega no meio =="
  touch "$work/marcador-c"
  sleep 1
  local before
  before="$(request_count)"
  tool session start
  sleep 2.5
  tool settings parakeet-install
  wait_until "m['parakeetModel'].startswith('installing:')" 10
  snapshot C0-baixando
  wait_until "m['parakeetModel']=='installed'" 20
  dump C1
  check "o Ultra chegou durante a gravação: passa a valer para as próximas" C1 \
    "d['session']['state']=='recording' and not m['parakeetUsesV3'] and m['termsReachEngine']"
  check_file "a pasta do v3 fica enquanto a gravação dele não virou texto" "[[ -f '$v3/pronto' ]]"
  tool session stop
  wait_until "d['session']['state']=='saved'" 60
  local manifest
  manifest="$(manifest_since "$work/marcador-c")"
  cp "$manifest" "$out/C-manifesto.json"
  check_file "o manifesto congelou o v3" "[[ \"\$(frozen_model '$manifest')\" == v3 ]]"
  check_file "as duas faixas foram transcritas pelo v3, sem os termos" \
    "requests_since $before \"len(r)==2 and all(x['model']=='v3' and x['vocabulary']==[] for x in r)\""
  dismiss
  tool settings parakeet-refresh
  sleep 1
  check_file "salva a gravação, a pasta do v3 sai (o Ultra fica)" "[[ ! -e '$v3' && -f '$ultra/pronto' ]]"
  dump C2
  check "o Parakeet agora é o Ultra" C2 "m['parakeetModel']=='installed' and not m['parakeetUsesV3']"
  snapshot C2-com-o-ultra

  echo
  echo "== D · gravação nova, com o Ultra =="
  touch "$work/marcador-d"
  sleep 1
  before="$(request_count)"
  record 3
  manifest="$(manifest_since "$work/marcador-d")"
  cp "$manifest" "$out/D-manifesto.json"
  check_file "o manifesto congelou o Ultra" "[[ \"\$(frozen_model '$manifest')\" == ultra ]]"
  check_file "as faixas foram pelo Ultra, com os termos preferidos" \
    "requests_since $before \"len(r)==2 and all(x['model']=='ultra' and x['vocabulary']==['Araponga','Supabase'] for x in r)\""
  dismiss

  echo
  echo "== E · kill -9 com o v3 congelado e o Ultra já baixado =="
  tool session parakeet-v3-present
  sleep 0.5
  touch "$work/marcador-e"
  sleep 1
  before="$(request_count)"
  tool session start
  sleep 2.5
  tool settings parakeet-install
  wait_until "m['parakeetModel']=='installed'" 20
  sleep 1
  manifest="$(manifest_since "$work/marcador-e")"
  echo ">> kill -9 (PID $pid)"
  crash
  launch keep
  wait_until "d['session']['state']=='interrupted'" 20
  sleep 1
  check_file "ao reabrir, a pasta do v3 fica: há uma gravação dele por transcrever" "[[ -f '$v3/pronto' ]]"
  tool session recover
  wait_until "d['session']['state']=='saved'" 60
  cp "$manifest" "$out/E-manifesto.json"
  check_file "o manifesto continua com o v3" "[[ \"\$(frozen_model '$manifest')\" == v3 ]]"
  check_file "a recuperação transcreveu pelo v3, com o Ultra já no disco" \
    "requests_since $before \"len(r)>=2 and all(x['engine']=='parakeet' and x['model']=='v3' and x['vocabulary']==[] for x in r)\""
  dismiss
  quit_app
  launch keep
  sleep 1
  check_file "na abertura seguinte, a pasta do v3 sai" "[[ ! -e '$v3' && -f '$ultra/pronto' ]]"

  echo
  echo "== F · nenhum modelo no disco =="
  tool session parakeet-model-missing
  sleep 0.8
  dump F0
  check "a janela avisa que o Parakeet falta e a Apple vai transcrever" F0 \
    "m['engine']=='parakeet' and m['engineFallsBackToApple'] and not m['canChooseParakeet'] and not m['parakeetUsesV3'] and m['parakeetModel']=='missing'"
  snapshot F0-sem-modelo
  touch "$work/marcador-f"
  sleep 1
  before="$(request_count)"
  record 3
  dump F1
  check "a sessão saiu, com o aviso de que o texto é da Apple" F1 \
    "'Parakeet' in d['voices']['engineNote'] and 'Apple' in d['voices']['engineNote']"
  check_file "só a Apple transcreveu" "requests_since $before \"len(r)==2 and all(x['engine']=='apple' for x in r)\""
  dismiss
  tool settings engine apple
  tool settings engine parakeet
  sleep 0.5
  dump F2
  check "escolher o Parakeet sem nenhum modelo é recusado" F2 "m['engine']=='apple'"
  quit_app
  cp "$fake/pedidos-ao-motor.jsonl" "$out/pedidos-ao-motor.jsonl"

  echo
  echo "== G · capturas do bloco do motor =="
  "$app" --render-settings "$work/telas" 1 --fake-session >/dev/null 2>&1
  local theme
  for theme in claro escuro; do
    mkdir -p "$screens/$theme"
    cp "$work/telas/$theme"/02*.png "$screens/$theme/" 2>/dev/null
  done
  check_file "as capturas do motor, com o v3 em uso e baixando o Ultra, em claro e escuro" \
    "[[ -f '$screens/claro/02h-motor-v3-em-uso.png' && -f '$screens/escuro/02i-motor-v3-baixando-ultra.png' ]]"

  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main >"$out/resultado.txt" 2>&1
status=$?
cat "$out/resultado.txt"
exit "$status"
