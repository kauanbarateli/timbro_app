#!/bin/bash
# Verifica o ticket 27 no app de verdade (build Debug, `--fake-session`), sem microfone, sem som, sem
# permissão do macOS e sem tocar nas preferências nem nas pastas de quem usa a máquina: o fio da
# captura até o ícone (`Session.levels` → `FloatingIconController` → medidor com a escala adaptável) e
# o relógio fora da gravação. O microfone e a reunião falsos tocam tons constantes, um mais alto que o
# outro; derrubar e trazer o microfone muda o som que o ícone ouve.
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo de
# depuração, do mesmo tamanho): as notificações de depuração chegam a todo build Debug aberto, e assim
# os comandos daqui não chegam ao Timbro de quem usa a máquina. Os cliques de quem usa o Mac
# atravessam o ícone da cópia (`TIMBRO_CLICK_THROUGH=1`), e o painel não é aberto. Só encerra os
# processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a cópia que usou.
#
#   A  em repouso, o ícone não tem relógio
#   B  gravando, o RMS da captura chega ao ícone, com o relógio a 30 quadros por segundo
#   C  quando o som muda, o nível do ícone sobe e desce
#   D  pausado, sem relógio
#   E  com Reduzir Movimento (`TIMBRO_REDUCE_MOTION=1`), gravando sem relógio
#
#   make build && docs/evidencias/27/verificar-ao-vivo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
work="$(cd "$(mktemp -d)" && pwd -P)"
suite="com.kauanbarateli.timbro.t27-verificacao"
pid=""
failures=0

source "$here/../19/isolar.sh"
isolated_prefix="timbro.t27iv." # mesmo comprimento de "timbro.debug."

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

[[ -x "$built/Contents/MacOS/Timbro" ]] || { echo "Rode make build antes." >&2; exit 1; }
app="$(isolate_app "$built/Contents/MacOS/Timbro" "$work" TimbroT27)" || {
  echo "Não consegui montar a cópia isolada do Timbro." >&2
  exit 1
}
plutil -replace CFBundleName -string "Timbro TESTE" "$work/TimbroT27.app/Contents/Info.plist"
codesign --force --sign - "$work/TimbroT27.app" >/dev/null 2>&1
build_tool "$here/../01/timbro-debug.swift" "$work/gancho" || {
  echo "Não consegui compilar o gancho." >&2
  exit 1
}
mkdir -p "$work/estados"
defaults delete "$suite" 2>/dev/null || true
defaults write "$suite" appearance.iconStyle -string timbro

tool() { "$work/gancho" "$@"; }
launches=0
launch() { # launch [VAR=valor]: cada abertura numa pasta falsa nova, sem sessão a recuperar
  launches=$((launches + 1))
  env TIMBRO_FAKE_FOLDER="$work/falso$launches" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" \
    TIMBRO_CLICK_THROUGH=1 "$@" "$app" --fake-session --preferences-suite "$suite" \
    >/dev/null 2>&1 &
  pid=$!
  sleep 2.5
}
quit_app() {
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
  sleep 1
}
dump() {
  kill -0 "$pid" 2>/dev/null || { echo "ABORTADO: a cópia de teste foi encerrada por fora."; exit 4; }
  rm -f "$work/estados/$1.json"
  tool dump-state "$work/estados/$1.json"
  for _ in $(seq 1 40); do
    python3 -c "import json; json.load(open('$work/estados/$1.json'))" 2>/dev/null && return 0
    sleep 0.1
  done
  echo "ABORTADO: a cópia de teste não respondeu."
  exit 4
}
field() { python3 -c "import json; d=json.load(open('$work/estados/$1.json')); print($2)"; }
check() { # check <descrição> <estado> <expressão python sobre d que deve ser verdadeira>
  if [[ "$(field "$2" "bool($3)" 2>&1)" == "True" ]]; then
    echo "  ok      $1"
  else
    echo "  FALHOU  $1"
    failures=$((failures + 1))
  fi
}

echo "== A · em repouso =="
launch
dump A1
sleep 1.5
dump A2
check "formato Timbro, em repouso, sem relógio" A1 \
  "d['icon']['style']=='timbro' and d['icon']['pose']=='idle' and d['icon']['clockRate']==0"
check "em repouso o ícone não desenha quadros" A2 "d['icon']['frames']==$(field A1 "d['icon']['frames']")"

echo
echo "== B · gravando =="
tool session start
sleep 4
dump B1
sleep 1
dump B2
check "gravando: pose recording e relógio a 30 quadros por segundo" B1 \
  "d['session']['state']=='recording' and d['icon']['pose']=='recording' and d['icon']['clockRate']==30"
check "o RMS da faixa mais alta chega ao ícone" B1 \
  "abs(d['icon']['amplitude']['rms'] - max(d['session']['levels']['microphone'], d['session']['levels']['remote'])) < 0.03 and d['icon']['amplitude']['rms']>0.1"
check "o ícone desenha quadros gravando (pelo menos 20 em 1 s)" B2 \
  "d['icon']['frames']-$(field B1 "d['icon']['frames']")>=20"
check "o tom constante vira o piso: as barras ficam embaixo, e não no máximo" B2 \
  "d['icon']['amplitude']['level']<0.05"
echo "  RMS $(field B2 "round(d['icon']['amplitude']['rms'], 3)"), nível $(field B2 "round(d['icon']['amplitude']['level'], 3)")"

echo
echo "== C · o som muda: o microfone cai e volta =="
: >"$work/niveis.txt"
sample() { # sample <segundos>
  local end=$(($(date +%s) + $1))
  while [[ "$(date +%s)" -lt "$end" ]]; do
    dump C
    field C "'%.3f %.3f %.3f' % (d['icon']['amplitude']['rms'], d['icon']['amplitude']['target'], d['icon']['amplitude']['level'])" >>"$work/niveis.txt"
    sleep 0.2
  done
}
for _ in 1 2; do
  tool session mic-drop
  sample 5
  tool session mic-sound
  sample 3
done
summary="$(python3 - "$work/niveis.txt" <<'PY'
import sys
rows = [tuple(map(float, line.split())) for line in open(sys.argv[1])]
rms = [r[0] for r in rows]
level = [r[2] for r in rows]
print(f"{len(rows)} amostras: RMS de {min(rms):.3f} a {max(rms):.3f}, nível do ícone de {min(level):.3f} a {max(level):.3f}")
sys.exit(0 if max(level) - min(level) >= 0.15 and max(rms) - min(rms) >= 0.05 else 1)
PY
)"
code=$?
echo "  $summary"
if [[ $code -eq 0 ]]; then
  echo "  ok      o nível do ícone sobe e desce com o som"
else
  echo "  FALHOU  o nível do ícone não se mexeu com o som"
  failures=$((failures + 1))
fi

echo
echo "== D · pausado =="
tool session pause
sleep 1
dump D1
sleep 1.5
dump D2
check "pausado: pose paused e sem relógio" D1 "d['icon']['pose']=='paused' and d['icon']['clockRate']==0"
check "pausado, o ícone não desenha quadros" D2 "d['icon']['frames']==$(field D1 "d['icon']['frames']")"
quit_app

echo
echo "== E · Reduzir Movimento =="
launch TIMBRO_REDUCE_MOTION=1
tool session start
sleep 4
dump E1
sleep 1.5
dump E2
check "gravando com Reduzir Movimento: sem relógio" E1 \
  "d['icon']['reduceMotion'] and d['icon']['pose']=='recording' and d['icon']['clockRate']==0"
check "com Reduzir Movimento o ícone não desenha quadros" E2 "d['icon']['frames']==$(field E1 "d['icon']['frames']")"
quit_app

echo
if [[ $failures -eq 0 ]]; then echo "Tudo conferido."; else echo "$failures falha(s)."; exit 1; fi
