#!/bin/bash
# Verifica o ticket 17 no app de verdade (build Debug, `--fake-session`), sem permissão do macOS e
# sem tocar nas preferências do Kauan: as preferências vão para um `UserDefaults(suiteName:)` só
# desta verificação (`--preferences-suite`). O resto é o código real: janela de Configurações,
# `SettingsModel`, `Preferences`, `FloatingIconController`, `Session` (o microfone falso toca um tom,
# então `Session.levels` anda de verdade) e os ganchos de depuração.
#
#   A  formatos: marcar não aplica; "Usar este formato" troca o ícone no lugar, guarda a escolha e
#      ela sobrevive a fechar e abrir o app; a área que responde ao mouse acompanha a forma
#   B  poses ao vivo no Orbe e no Redondo: repouso, gravando (amplitude real, 30 quadros por
#      segundo), pausado (relógio parado), processando e salvo (volta ao repouso), e a falha
#   C  a prévia de Aparência para quando sai de vista: janela fechada, minimizada, outra aba
#   D  com Reduzir Movimento (`TIMBRO_REDUCE_MOTION=1`): poses fixas, sem relógio, qualquer nível
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas e as preferências que
# usou. As capturas do ícone vão para `telas/`.
#
#   docs/evidencias/17/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
app="$root/build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro"
out="$here/fluxo-com-falsos"
shots="$here/telas"
work="$(mktemp -d)"
suite="com.kauanbarateli.timbro.t17-verificacao"
pid=""
failures=0

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

# Um Timbro de verdade aberto também receberia os comandos (as notificações são para todos). O
# `ps -o comm=` evita confundir este script, que traz o caminho do app no texto, com um Timbro.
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
rm -rf "$out"
mkdir -p "$out" "$shots"
swiftc "$here/../01/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null
defaults delete "$suite" 2>/dev/null || true

tool() { "$work/timbro-debug" "$@"; }
launch() { # launch [VAR=valor ...]: abre o app falso com as preferências desta verificação
  env TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" "$@" "$app" --fake-session --preferences-suite "$suite" \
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
# O JSON guarda caminhos da pasta pessoal (a pasta de destino e a da ponte): `~` no lugar, para não
# irem ao git com o nome de usuário.
dump() {
  tool dump-state "$out/$1.json"
  sleep 0.5
  sed -i '' -e 's#\\/Users\\/[A-Za-z0-9._-]*#~#g' -e 's#/Users/[A-Za-z0-9._-]*#~#g' "$out/$1.json" 2>/dev/null || true
}
field() { python3 -c "import json; d=json.load(open('$out/$1.json')); print($2)"; }
check() { # check <descrição> <arquivo de estado> <expressão python sobre d que deve ser verdadeira>
  if [[ "$(field "$2" "bool($3)" 2>&1)" == "True" ]]; then
    echo "  ok      $1"
  else
    echo "  FALHOU  $1"
    failures=$((failures + 1))
  fi
}
check_expr() { # check_expr <descrição> <expressão de shell que deve sair com 0>
  if eval "$2" >/dev/null 2>&1; then echo "  ok      $1"; else echo "  FALHOU  $1"; failures=$((failures + 1)); fi
}
wait_for() { # wait_for <estado> [segundos]
  local target="$1" limit="${2:-40}" kind
  for _ in $(seq 1 $((limit * 4))); do
    dump poll
    kind="$(field poll "d['session']['state']")"
    [[ "$kind" == "$target" ]] && { rm -f "$out/poll.json"; return 0; }
  done
  echo "   (o estado $target não chegou em $limit s; parou em $kind)"
  rm -f "$out/poll.json"
  return 1
}
snap() { tool session "icon-snapshot:$shots/$1.png"; sleep 0.6; } # snap <nome>
use_style() { # use_style <formato>: marca e aplica pela janela, como o botão
  tool settings preview-style "$1"; tool settings apply-style; sleep 0.5
}

main() {
  echo "Timbro com --fake-session e --preferences-suite, macOS $(sw_vers -productVersion)"
  echo

  echo "== A · formatos: marcar não aplica, aplicar troca no lugar e guarda =="
  launch
  dump A0-inicial
  check "formato padrão Redondo, em repouso, janela de 74 × 74 pt" A0-inicial \
    "d['icon']['style']=='round' and d['icon']['pose']=='idle' and d['icon']['windowSize']=='{74, 74}'"
  check "o Redondo parado não tem relógio" A0-inicial "d['icon']['clockRate']==0"
  check "o mouse responde no centro e na borda, não no canto nem fora" A0-inicial \
    "d['icon']['hits']=={'center':True,'edge':True,'corner':False,'outside':False}"
  sleep 1.5; dump A0b-parado
  check "parado, o Redondo não desenha quadros" A0b-parado \
    "d['icon']['frames']==$(field A0-inicial "d['icon']['frames']")"
  tool settings open aparencia; sleep 0.8
  dump A1-aberta
  check "Aparência abre com o formato em uso marcado e nada a aplicar" A1-aberta \
    "d['settings']['tab']=='appearance' and d['settings']['appearance']['previewStyle']=='round' and d['settings']['appearance']['canApply']==False"
  tool settings preview-style orb; sleep 0.4
  dump A2-marcado
  check "marcar o Orbe só muda a prévia: o ícone e a preferência continuam Redondo" A2-marcado \
    "d['settings']['appearance']['previewStyle']=='orb' and d['settings']['appearance']['canApply'] and d['icon']['style']=='round' and d['settings']['stored']['iconStyle']=='round'"
  before="$(field A2-marcado "d['icon']['iconFrame']")"
  tool settings apply-style; sleep 0.6
  dump A3-aplicado
  check "Usar este formato troca o ícone e guarda a escolha" A3-aplicado \
    "d['icon']['style']=='orb' and d['settings']['stored']['iconStyle']=='orb' and d['settings']['appearance']['iconStyle']=='orb' and d['settings']['appearance']['canApply']==False"
  python3 - "$before" "$(field A3-aplicado "d['icon']['iconFrame']")" <<'PY' && echo "  ok      o ícone fica no mesmo lugar (o centro não anda)" || { echo "  FALHOU  o ícone ficou no mesmo lugar"; failures=$((failures + 1)); }
import re, sys
def center(text):
    x, y, w, h = map(float, re.findall(r"-?\d+(?:\.\d+)?", text))
    return x + w / 2, y + h / 2
a, b = center(sys.argv[1]), center(sys.argv[2])
sys.exit(0 if abs(a[0] - b[0]) <= 1 and abs(a[1] - b[1]) <= 1 else 1)
PY
  check "o Orbe parado não tem relógio" A3-aplicado "d['icon']['clockRate']==0"
  sleep 1.5; dump A3b-orbe-parado
  check "parado, o Orbe não desenha quadros" A3b-orbe-parado \
    "d['icon']['frames']==$(field A3-aplicado "d['icon']['frames']")"
  snap icone-orbe-repouso

  use_style pill
  dump A4-pilula
  check "a Pílula muda a janela para 106 × 70 pt e responde na borda comprida" A4-pilula \
    "d['icon']['style']=='pill' and d['icon']['windowSize']=='{106, 70}' and d['icon']['hits']['edge'] and d['icon']['hits']['center'] and not d['icon']['hits']['corner']"
  snap icone-pilula-repouso
  use_style square
  dump A5-quadrado
  check "o Quadrado responde até perto do canto, que é arredondado" A5-quadrado \
    "d['icon']['style']=='square' and d['icon']['hits']['edge'] and not d['icon']['hits']['outside']"
  snap icone-quadrado-repouso
  use_style round
  snap icone-redondo-repouso
  use_style timbro
  dump A6-timbro
  check "o Timbro é o balão de 46 × 46 pt, sem relógio parado" A6-timbro \
    "d['icon']['style']=='timbro' and d['icon']['windowSize']=='{74, 74}' and d['icon']['clockRate']==0"
  snap icone-timbro-repouso
  check "a escolha final ficou nas preferências" A6-timbro "d['settings']['stored']['iconStyle']=='timbro'"
  quit_app

  launch
  dump A7-reaberto
  check "reabrir o app encontra o Timbro" A7-reaberto \
    "d['icon']['style']=='timbro' and d['settings']['appearance']['iconStyle']=='timbro'"
  quit_app

  for style in orb round; do
    echo
    echo "== B · poses ao vivo no formato $style =="
    defaults write "$suite" appearance.iconStyle -string "$style"
    launch
    dump "B0-$style-repouso"
    check "em repouso" "B0-$style-repouso" "d['icon']['style']=='$style' and d['icon']['pose']=='idle'"
    tool session start; sleep 4
    dump "B1-$style-gravando"
    sleep 1
    dump "B1b-$style-gravando"
    check "gravando: pose recording e relógio a 30 quadros por segundo" "B1-$style-gravando" \
      "d['session']['state']=='recording' and d['icon']['pose']=='recording' and d['icon']['clockRate']==30"
    # Desde o ticket 27 a escala segue o ambiente: o tom constante do microfone falso vira o piso e
    # as barras ficam embaixo. Que o nível se mexe com o som, confere `docs/evidencias/27/`.
    check "o nível da captura chega ao ícone (RMS acima de zero)" "B1-$style-gravando" \
      "d['icon']['amplitude']['rms']>0.1 and d['session']['levels']['microphone']>0"
    check "o ícone desenha quadros gravando (pelo menos 20 em 1 s)" "B1b-$style-gravando" \
      "d['icon']['frames']-$(field "B1-$style-gravando" "d['icon']['frames']")>=20"
    snap "icone-$style-gravando"
    tool session pause; sleep 1
    dump "B2-$style-pausado"
    sleep 1.5
    dump "B2b-$style-pausado"
    check "pausado: pose paused e sem relógio" "B2-$style-pausado" \
      "d['session']['state']=='paused' and d['icon']['pose']=='paused' and d['icon']['clockRate']==0"
    check "pausado, o ícone não desenha quadros" "B2b-$style-pausado" \
      "d['icon']['frames']==$(field "B2-$style-pausado" "d['icon']['frames']")"
    snap "icone-$style-pausado"
    tool session resume; sleep 1.5
    dump "B3-$style-retomado"
    check "retomado: volta a gravar" "B3-$style-retomado" "d['icon']['pose']=='recording'"
    tool session stop
    seen=""
    for _ in $(seq 1 160); do
      dump poll
      pose="$(field poll "d['icon']['pose']")"
      case " $seen " in *" $pose "*) ;; *) seen="$seen $pose";; esac
      [[ "$pose" == "done" ]] && break
      sleep 0.1
    done
    rm -f "$out/poll.json"
    echo "   poses vistas depois de Parar:$seen"
    check_expr "depois de Parar, o ícone chega a done" "[[ \"$seen\" == *done* ]]"
    snap "icone-$style-salvo"
    sleep 3.2
    dump "B4-$style-depois-do-salvo"
    check "salvo dura um instante: o ícone volta ao repouso com a sessão ainda salva" "B4-$style-depois-do-salvo" \
      "d['session']['state']=='saved' and d['icon']['pose']=='idle'"
    tool session dismiss; sleep 0.8
    tool session deny-system-audio
    tool session start; sleep 1.8
    dump "B5-$style-falha"
    check "falta de permissão: pose failed" "B5-$style-falha" \
      "d['session']['state']=='needsPermission' and d['icon']['pose']=='failed' and d['icon']['clockRate']==0"
    snap "icone-$style-falha"
    tool session grant-system-audio
    tool session dismiss; sleep 1
    dump "B6-$style-recuperado"
    check "depois de resolver, o ícone volta ao repouso" "B6-$style-recuperado" "d['icon']['pose']=='idle'"
    quit_app
  done

  echo
  echo "== C · a prévia de Aparência para quando sai de vista =="
  defaults write "$suite" appearance.iconStyle -string round
  launch
  tool settings open aparencia; sleep 0.8
  tool settings preview-style orb; sleep 0.3
  tool settings simulate on; sleep 1.5
  dump C1-simulando
  sleep 1
  dump C1b-simulando
  check "simulando, a prévia está à vista e desenha quadros (pelo menos 20 em 1 s)" C1b-simulando \
    "d['settings']['appearance']['simulating'] and d['settings']['appearance']['previewVisible'] and d['settings']['appearance']['previewFrames']-$(field C1-simulando "d['settings']['appearance']['previewFrames']")>=20"
  check "o ícone flutuante não é a prévia: continua Redondo, parado" C1b-simulando \
    "d['icon']['style']=='round' and d['icon']['frames']==$(field C1-simulando "d['icon']['frames']")"
  tool settings close; sleep 1
  dump C2-fechada
  sleep 1.5
  dump C2b-fechada
  check "janela fechada: a prévia sai de vista e para" C2b-fechada \
    "d['settings']['appearance']['previewVisible']==False and d['settings']['appearance']['previewFrames']==$(field C2-fechada "d['settings']['appearance']['previewFrames']")"
  tool settings open aparencia; sleep 1.2
  dump C3-reaberta
  sleep 1
  dump C3b-reaberta
  check "janela reaberta: a prévia volta a desenhar" C3b-reaberta \
    "d['settings']['appearance']['previewVisible'] and d['settings']['appearance']['previewFrames']-$(field C3-reaberta "d['settings']['appearance']['previewFrames']")>=20"
  tool settings miniaturize; sleep 2
  dump C4-minimizada
  sleep 1.5
  dump C4b-minimizada
  check "janela minimizada: a prévia para" C4b-minimizada \
    "d['settings']['appearance']['previewVisible']==False and d['settings']['appearance']['previewFrames']==$(field C4-minimizada "d['settings']['appearance']['previewFrames']")"
  tool settings deminiaturize; sleep 2
  dump C5-de-volta
  check "janela de volta do Dock: a prévia retoma" C5-de-volta "d['settings']['appearance']['previewVisible']"
  tool settings open arquivos; sleep 1
  dump C6-outra-aba
  sleep 1.5
  dump C6b-outra-aba
  check "em outra aba, a prévia não desenha" C6b-outra-aba \
    "d['settings']['tab']=='files' and d['settings']['appearance']['previewFrames']==$(field C6-outra-aba "d['settings']['appearance']['previewFrames']")"
  tool settings open aparencia; tool settings simulate off; sleep 1
  tool settings preview-style orb; sleep 0.4
  dump C7-repouso-orbe
  sleep 1.5
  dump C7b-repouso-orbe
  check "Orbe em repouso na prévia: nenhum quadro" C7b-repouso-orbe \
    "d['settings']['appearance']['previewFrames']==$(field C7-repouso-orbe "d['settings']['appearance']['previewFrames']")"
  tool settings close
  quit_app

  echo
  echo "== D · com Reduzir Movimento =="
  for style in orb timbro round; do
    defaults write "$suite" appearance.iconStyle -string "$style"
    launch TIMBRO_REDUCE_MOTION=1
    dump "D0-$style-repouso"
    check "$style: Reduzir Movimento está valendo e o repouso não tem relógio" "D0-$style-repouso" \
      "d['icon']['reduceMotion'] and d['icon']['clockRate']==0"
    sleep 1
    dump "D0b-$style-repouso"
    check "$style: em repouso, nenhum quadro" "D0b-$style-repouso" \
      "d['icon']['frames']==$(field "D0-$style-repouso" "d['icon']['frames']")"
    tool session start; sleep 4
    dump "D1-$style-gravando"
    sleep 1.5
    dump "D1b-$style-gravando"
    check "$style: gravando, a pose é fixa e sem relógio" "D1-$style-gravando" \
      "d['session']['state']=='recording' and d['icon']['pose']=='recording' and d['icon']['clockRate']==0 and d['session']['levels']['microphone']>0"
    check "$style: gravando, o ícone não redesenha com o nível" "D1b-$style-gravando" \
      "d['icon']['frames']==$(field "D1-$style-gravando" "d['icon']['frames']")"
    snap "reduzir-movimento-$style-gravando"
    tool session stop
    wait_for saved 40
    tool session dismiss; sleep 0.8
    quit_app
  done

  echo
  if [[ "$failures" -eq 0 ]]; then echo "Tudo conferido."; else echo "HOUVE FALHAS: $failures"; fi
  return "$failures"
}

main 2>&1 | tee "$out/saida.txt"
exit "${PIPESTATUS[0]}"
