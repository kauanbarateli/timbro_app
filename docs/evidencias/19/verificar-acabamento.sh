#!/bin/bash
# Verifica o acabamento P1 a P9 do ticket 19, aprovado em 02/12/2026, no build Debug, com
# `--fake-session` e `--preferences-suite` (nada toca nas preferências nem na posição do ícone de
# verdade). Duas partes:
#
#   1  capturas fora da tela: `--render-states` e `--render-review`, sem e com Aumentar Contraste
#      (`TIMBRO_INCREASE_CONTRAST=1`). Não manda comando a nenhum Timbro.
#   2  ao vivo, pelos ganchos de depuração: medidas das janelas (P1, P3), cursor e seleção dos campos
#      de nome (P4), Esc sem animação (P5), o spinner girando e parado com Reduzir Movimento (P6), o
#      filtro da revisão (P7), os contornos junto do anel de foco (P8) e os menus pelo teclado (P9).
#
# Tudo roda numa cópia isolada do app (`isolar.sh`), que não ouve os comandos de outro Timbro aberto
# nem manda os seus para ele. As janelas aparecem na tela, e o painel de teste toma o teclado: a parte
# ao vivo espera o Mac ficar 60 s sem teclado nem clique e para no primeiro que houver.
#
# Com `TIMBRO_ANTES_APP=<executável do Timbro compilado antes do acabamento (commit cd72bb7)>`,
# grava também o "antes" das capturas e mede o comportamento antigo.
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga a pasta temporária. Nunca escolhe
# um item do menu Microfone (a escolha iria para as preferências de verdade) e não escreve nomes de
# microfones na saída.
#
#   docs/evidencias/19/verificar-acabamento.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
new_app="$root/build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro"
old_app="${TIMBRO_ANTES_APP:-}"
app="$new_app"
caps="$here/acabamento"
work="$(mktemp -d)"
suite="com.kauanbarateli.timbro.t19-acabamento"
py="$here/arvore.py"
pid=""
failed=0

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

tool() { guard_input; "$work/timbro-debug" "$@"; }
burst() { guard_input; "$work/rajada" "$@"; }
px() { "$work/pixels" "$@"; }
launch() { # launch [VAR=valor ...]: abre o Timbro falso de $app, na pasta de trabalho fixa
  env TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_FOLDER="$work/fake" "$@" \
    "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  sleep 3
}
quit() {
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
}
crash() {
  kill -9 "$pid"
  wait "$pid" 2>/dev/null || true
  pid=""
}
fresh() { rm -rf "$work/fake"; defaults delete "$suite" 2>/dev/null || true; }
await_file() {
  for _ in $(seq 1 40); do
    [[ -s "$1" ]] && python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$1" 2>/dev/null && return 0
    sleep 0.1
  done
  return 1
}
snap() { # snap <nome>: estado e árvore de acessibilidade, na pasta temporária
  rm -f "$work/$1.json" "$work/a11y-$1.json"
  tool dump-state "$work/$1.json"
  tool dump-accessibility "$work/a11y-$1.json"
  await_file "$work/$1.json"
  await_file "$work/a11y-$1.json"
}
field() { python3 -c "import json,sys; d=json.load(open('$work/$1.json')); print($2)"; }
focus() { python3 "$py" focused "$work/a11y-$1.json" "${2:-controls}"; }
check() { local what="$1"; shift; if "$@"; then echo "   ✔ $what"; else echo "   ✘ $what"; failed=1; fi; }
equals() { [[ "$1" == "$2" ]] || { echo "      (veio '$1', esperava '$2')"; return 1; }; }
more_than() { [[ "$1" -gt "$2" ]] || { echo "      (veio '$1', esperava mais que $2)"; return 1; }; }
key() { tool a11y key "$1"; sleep 0.35; }
post() { tool a11y post "$1"; sleep 0.45; }
shot() { # shot <janela> <arquivo.png>
  rm -f "$2"
  tool a11y snapshot "$1:$2"
  for _ in $(seq 1 30); do [[ -s "$2" ]] && break; sleep 0.1; done
}
wait_state() {
  local target="$1" limit="${2:-30}" kind=""
  for _ in $(seq 1 $((limit * 2))); do
    snap poll
    kind="$(field poll "d['session']['state']" 2>/dev/null || true)"
    [[ "$kind" == "$target" ]] && return 0
    sleep 0.5
  done
  echo "   (o estado $target não chegou; parou em '$kind')"
  return 1
}
size() { field "$1" "d['controls']['contentSize']"; }
ensure_open() { # reabre o painel se ele não estiver aberto
  snap tmp
  [[ "$(field tmp "d['controls']['isOpen']")" == "True" ]] || { tool click-icon; sleep 1.1; }
}
caret_shot() { # caret_shot <medida: blue|bright> <arquivo.png>: o cursor pisca; fica o melhor de 6 quadros
  local best=-1 count
  for i in 1 2 3 4 5 6; do
    shot controls "$work/cursor-$i.png"
    count="$(px "$1" "$work/cursor-$i.png")"
    if (( count > best )); then best="$count"; cp "$work/cursor-$i.png" "$2"; fi
  done
}
menu() { # menu <estado> <expressão sobre m>: o último menu de chip, sem nomes de microfones
  python3 - "$work/$1.json" "$2" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))["controls"]["chipMenu"]
if m.get("chip") == "Microfone":
    keep = ("# Microfone", "Padrão do sistema", "✓ Padrão do sistema")
    m["items"] = [i if i in keep else "<microfone>" for i in m.get("items", [])]
print(eval(sys.argv[2], {"m": m}))
PY
}

# Os arquivos de antes e depois de cada proposta, tirados das capturas fora da tela.
render() { # render <executável> <rótulo>
  local binary="$1" label="$2" dir="$work/$2"
  local args=(--fake-session --preferences-suite "$suite")
  mkdir -p "$dir"/{states,review,states-contraste,review-contraste}
  env TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" "$binary" "${args[@]}" --render-states "$dir/states" 2 >/dev/null 2>&1
  env TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" "$binary" "${args[@]}" --render-review "$dir/review" >/dev/null 2>&1
  env TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_INCREASE_CONTRAST=1 "$binary" "${args[@]}" --render-states "$dir/states-contraste" 2 >/dev/null 2>&1
  env TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_INCREASE_CONTRAST=1 "$binary" "${args[@]}" --render-review "$dir/review-contraste" >/dev/null 2>&1
  local pair
  for pair in \
    p1:states/04-gravando-duas-fontes p1:states/05f-pausado-duas-fontes \
    p2:states/05g-pausado-repouso \
    p3:states/20-interrompida \
    p6:states/06-preparando \
    p7:review/02-falas-para-conferir p7:review/01-grupo-com-sugestao \
    p8:states-contraste/14-controles-nome-e-modelo p8:states-contraste/21-pasta-indisponivel \
    p8:review-contraste/02-falas-para-conferir \
    p9:states/02-controles-com-origem; do
    local p="${pair%%:*}" file="${pair#*:}" suffix=""
    [[ "$file" == review-contraste/* ]] && suffix="-revisao"
    cp "$dir/$file.png" "$caps/$p-$label-$(basename "$file")$suffix.png" || failed=1
  done
}

# Cada seção roda num subshell próprio, depois de o Mac ficar parado; uma tecla ou um clique a
# interrompe, e ela começa de novo na próxima pausa.
sec_antes() {
  echo
  echo "== antes, ao vivo (executável anterior) =="
  app="$old_app"
  fresh; launch
  tool click-icon; sleep 1.1
  order=""
  for _ in 1 2 3; do key tab; snap tmp; order="$order$(focus tmp) → "; done
  echo "   P9, Tab ×3 a partir do principal: ${order% → }"
  key backtab; sleep 0.2   # volta ao campo de nome
  snap tmp
  if [[ "$(focus tmp)" != "Nome da outra pessoa" ]]; then key backtab; key tab; fi
  caret_shot blue "$caps/p4-antes-cursor.png"
  echo "   P4, pixels azuis com o campo de nome em edição: $(px blue "$caps/p4-antes-cursor.png")"
  key escape; sleep 0.4
  tool click-icon; sleep 1.1
  burst 'a11y|key|escape' "dump-state|$work/antes-esc.json" 'sleep|400' "dump-state|$work/antes-depois.json"
  await_file "$work/antes-depois.json"
  echo "   P5, janela visível logo depois do Esc: $(field antes-esc "d['controls']['isVisible']"); 0,4 s depois: $(field antes-depois "d['controls']['isVisible']")"
  quit
  app="$new_app"
}
sec_medidas() {
  echo
  echo "== 2 · P1, P2 e P3 · medidas das janelas =="
  fresh; launch
  tool click-icon; sleep 1.1
  tool session start; sleep 2; snap S1
  check "P1: Gravando mede 346×207" equals "$(size S1)" "{346, 207}"
  tool session pause; sleep 0.8; snap S2
  check "P1: Pausado mede 346×207" equals "$(size S2)" "{346, 207}"
  tool session resume; sleep 0.6
  tool session sleep; sleep 1; snap S3
  ensure_open
  shot controls "$caps/p2-depois-ao-vivo-repouso.png"
  check "P2: a pausa por repouso aparece na janela de verdade" equals "$(field S3 "d['session']['state']")" "paused"
  crash
  launch
  wait_state interrupted 30
  sleep 0.8; snap S4
  echo "   P3: gravação interrompida mede $(size S4) (antes {317, 198}); janela $(field S4 "d['controls']['frame']")"
  check "P3: a altura acompanha a mensagem de duas linhas" \
    equals "$(field S4 "140 < int(d['controls']['contentSize'].strip('{}').split(',')[1]) < 175")" "True"
  tool click-icon; sleep 0.7; snap tmp
  [[ "$(field tmp "d['controls']['isOpen']")" == "True" ]] || { tool click-icon; sleep 1; }
  shot controls "$caps/p3-depois-ao-vivo-interrompida.png"
  tool session discard; sleep 1
  quit
}
sec_p4p5() {
  echo
  echo "== P4 · o cursor do campo de nome =="
  fresh; launch
  tool click-icon; sleep 1.1
  key tab; key tab; key tab; key tab; sleep 0.1
  snap C1
  caret_shot bright "$caps/p4-depois-cursor.png"
  check "o Tab chega ao campo de nome" equals "$(focus C1)" "Nome da outra pessoa"
  check "o cursor é branco" equals "$(field C1 "d['controls']['fieldCaret']")" "#FFFFFF"
  echo "   pixels azuis na captura: $(px blue "$caps/p4-depois-cursor.png")"

  echo
  echo "== P5 · saída do painel =="
  burst 'a11y|key|escape' "dump-state|$work/E1.json" 'sleep|400' "dump-state|$work/E2.json"
  await_file "$work/E2.json"
  check "Esc: o painel fecha e a janela já saiu no comando seguinte (sem animação)" \
    equals "$(field E1 "d['controls']['isOpen']"):$(field E1 "d['controls']['isVisible']")" "False:False"
  tool click-icon; sleep 1.1; snap E3
  shot controls "$work/reaberto.png"
  check "reabrir depois do Esc mostra o painel, com o foco no principal" \
    equals "$(field E3 "d['controls']['isVisible']"):$(focus E3)" "True:Iniciar gravação"
  more="$(px diff "$work/reaberto.png" "$caps/p4-depois-cursor.png" 36,36,317,60)"
  check "o painel reaberto está desenhado por inteiro (o título é o mesmo de antes do Esc)" \
    equals "$more" "0"
  burst 'click-icon' "dump-state|$work/E4.json" 'sleep|400' "dump-state|$work/E5.json"
  await_file "$work/E5.json"
  check "pelo ponteiro: a janela ainda está visível logo depois (saída animada) e some em seguida" \
    equals "$(field E4 "d['controls']['isOpen']"):$(field E4 "d['controls']['isVisible']"):$(field E5 "d['controls']['isVisible']")" "False:True:False"

  echo
  echo "== P4 · o texto selecionado no campo de nome =="
  tool click-icon; sleep 1.1
  key tab; key tab; key tab; key tab; sleep 0.1
  tool a11y key type:Marina; sleep 0.3
  key tab; key backtab; sleep 0.3 # voltar ao campo pelo Tab seleciona o texto inteiro
  snap C2
  shot controls "$caps/p4-depois-ao-vivo-selecao.png"
  check "o Tab volta ao campo de nome" equals "$(focus C2)" "Nome da outra pessoa"
  check "o cursor segue branco e o texto selecionado ganha o fundo cinza" \
    equals "$(field C2 "d['controls']['fieldCaret']"):$(field C2 "d['controls']['fieldSelection']")" "#FFFFFF:#5E5E5E"
  check "o cinza da seleção está desenhado na janela" \
    more_than "$(px color "$caps/p4-depois-ao-vivo-selecao.png" 5E5E5E)" 200
  quit
}
sec_p4_revisao() {
  echo
  echo "== P4 · o campo de nome da revisão =="
  fresh; launch
  tool session install-model; sleep 1.5
  tool session start; sleep 2.5
  tool session stop
  wait_state saved 60
  tool session review; sleep 1.8
  tool session "review-name:Marina Alves"; sleep 0.3
  tool a11y field review; sleep 0.6
  snap V1
  echo "   a janela de revisão tem o teclado: $(field V1 "d['review']['isKey']")"
  check "o cursor é branco e o texto selecionado ganha o fundo cinza" \
    equals "$(field V1 "d['review']['fieldCaret']"):$(field V1 "d['review']['fieldSelection']")" "#FFFFFF:#5E5E5E"
  shot review "$caps/p4-depois-ao-vivo-revisao.png"
  echo "   pixels do cinza da seleção na janela: $(px color "$caps/p4-depois-ao-vivo-revisao.png" 5E5E5E)"
  echo "   pixels do azul de destaque na janela: $(px blue "$caps/p4-depois-ao-vivo-revisao.png")"
  tool session review-leave; sleep 0.5
  quit
}
turn() { # turn <despejo> <despejo>: quantos graus o spinner andou entre um e outro
  python3 -c "import json
a, b = (json.load(open(f))['controls']['spinner']['angle'] for f in ('$work/$1.json', '$work/$2.json'))
print(int(abs((b - a + 180) % 360 - 180)))"
}
sec_p6() {
  echo
  echo "== P6 · o spinner de Preparando =="
  fresh; launch
  tool session install-model; sleep 1.5
  tool click-icon; sleep 1.1
  tool session start; sleep 2.5
  # O giro é do Core Animation, e a captura da janela desenha o arco parado: o ângulo na tela sai do
  # `dump-state`.
  burst 'session|stop' 'sleep|500' "dump-state|$work/G1.json" 'sleep|230' "dump-state|$work/G2.json" \
    'click-icon' 'sleep|300' 'click-icon' 'sleep|500' "dump-state|$work/G3.json" 'sleep|230' \
    "dump-state|$work/G4.json"
  await_file "$work/G4.json"
  check "a tela ainda era a de Preparando" equals "$(field G4 "d['controls']['screen']")" "preparing"
  echo "   o arco andou $(turn G1 G2)° em cerca de 0,25 s, e $(turn G3 G4)° depois de fechar e reabrir"
  check "o spinner gira" more_than "$(turn G1 G2)" 20
  check "fechar e reabrir o painel não o para" more_than "$(turn G3 G4)" 20
  quit
  fresh; launch TIMBRO_REDUCE_MOTION=1
  tool session install-model; sleep 1.5
  tool click-icon; sleep 1.1
  tool session start; sleep 2.5
  burst 'session|stop' 'sleep|500' "dump-state|$work/G5.json" 'sleep|230' "dump-state|$work/G6.json"
  await_file "$work/G6.json"
  check "com Reduzir Movimento o arco fica parado" \
    equals "$(field G5 "(d['controls']['screen'], d['controls']['spinner']['isSpinning'])"):$(turn G5 G6)" "('preparing', False):0"
  quit
}
sec_p7() {
  echo
  echo "== P7 · Todas / Para conferir na revisão =="
  # O cenário falso não tem fala para conferir. Com a pasta de destino fora, o documento fica
  # guardado; o app é derrubado, uma fala é marcada nele e, ao reabrir, a exportação sai.
  fresh; launch
  tool session destination-gone
  tool session install-model; sleep 1.5
  tool session start; sleep 2.5
  tool session stop
  wait_state exportPending 60
  crash
  flag_utterance
  launch
  wait_state saved 60
  tool session review; sleep 1.8
  for _ in 1 2 3; do
    snap R0
    [[ "$(field R0 "any(g['displayName'] == d['review']['selectedGroup'] and 0 < g['flagged'] < g['utterances'] for g in d['review']['groups'])")" == "True" ]] && break
    tool session review-next; sleep 0.5
  done
  radios() { # radios <nome>: "rótulo=valor" das duas opções do filtro, na ordem
    python3 - "$work/a11y-$1.json" <<'PY'
import json, sys
def walk(n):
    yield n
    for c in n.get("children", []):
        yield from walk(c)
found = [n for n in walk(json.load(open(sys.argv[1]))["review"]["content"])
         if n.get("role") == "AXRadioButton"]
print(" | ".join(f"{n.get('label') or n.get('title')}={n.get('value', n.get('selected'))}" for n in found))
PY
  }
  snap R1
  before="$(radios R1)"
  echo "   o VoiceOver vê: $before"
  shot review "$caps/p7-depois-ao-vivo-para-conferir.png"
  all="$(python3 -c "import sys; print(sys.argv[1].split(' | ')[0].rsplit('=', 1)[0])" "$before")"
  tool a11y press "review:$all"; sleep 0.8
  snap R2
  after="$(radios R2)"
  shot review "$caps/p7-depois-ao-vivo-todas.png"
  echo "   depois de acionar \"$all\": $after"
  check "o filtro continua sendo um controle de duas opções para o VoiceOver, e acioná-lo troca" \
    equals "$(python3 -c "import sys; a, b = sys.argv[1], sys.argv[2]; print(a.count(' | ') == 1 and a != b and b.split(' | ')[0].endswith('=True'))" "$before" "$after")" "True"
  check "acionar o filtro mudou o que a janela mostra" \
    equals "$(cmp -s "$caps/p7-depois-ao-vivo-para-conferir.png" "$caps/p7-depois-ao-vivo-todas.png" && echo igual || echo diferente)" "diferente"
  tool session review-leave; sleep 0.8
  quit
}
sec_p8() {
  echo
  echo "== P8 · Aumentar Contraste ao vivo (simulado) =="
  fresh; launch TIMBRO_INCREASE_CONTRAST=1
  tool click-icon; sleep 1.1
  shot controls "$caps/p8-depois-ao-vivo-foco-no-principal.png"
  key tab; key tab; snap K1
  shot controls "$caps/p8-depois-ao-vivo-foco-no-chip.png"
  check "o anel de foco e o contorno convivem no chip Microfone" equals "$(focus K1)" "Microfone"
  key escape
  quit
}
sec_p9() {
  echo
  echo "== P9 · os menus Microfone e Áudio da reunião pelo teclado =="
  fresh; launch
  tool click-icon; sleep 1.1
  order=""
  for _ in 1 2 3 4 5 6 7; do key tab; snap tmp; order="$order$(focus tmp) → "; done
  echo "   Tab ×7 a partir do principal: ${order% → }"
  check "o Tab passa pelos dois menus, na ordem visual" equals "${order% → }" \
    "Ajustes → Microfone → Áudio da reunião → Nome da outra pessoa → Baixar (21 MB) → Iniciar gravação → Ajustes"
  key tab; snap M0
  shot controls "$caps/p9-depois-ao-vivo-foco-microfone.png"
  tool a11y key space; sleep 0.8; snap M1
  echo "   Espaço no chip Microfone: aberto=$(menu M1 "m['isOpen']") linhas=$(menu M1 "m['items']")"
  check "Espaço abre o menu Microfone, com o padrão do sistema marcado" \
    equals "$(menu M1 "(m['isOpen'], m['chip'], m['items'][:2])")" "(True, 'Microfone', ['# Microfone', '✓ Padrão do sistema'])"
  post escape; snap M2
  check "Esc fecha só o menu: o painel continua aberto e o foco no chip" \
    equals "$(menu M2 "m['isOpen']"):$(field M2 "d['controls']['isOpen']"):$(focus M2)" "False:True:Microfone"
  key tab; tool a11y key return; sleep 0.8; snap M3
  echo "   Return no chip Áudio da reunião: $(menu M3 "m['items']")"
  check "Return abre o menu Áudio da reunião, com o Firefox marcado" \
    equals "$(menu M3 "(m['isOpen'], '✓ Firefox' in m['items'], m['items'][:2])")" "(True, True, ['# Áudio da reunião', 'Só o microfone'])"
  post down; post return; snap M4
  check "seta e Return escolhem Só o microfone, e o painel perde o campo de nome" \
    equals "$(menu M4 "(m['isOpen'], m['chosen'])"):$(size M4)" "(False, 'Só o microfone'):{317, 182}"
  check "o foco continua no chip depois da escolha, e a tela segue a de controles" \
    equals "$(focus M4):$(field M4 "d['controls']['screen']")" "Áudio da reunião:controls"
  # Sem app com áudio (o cenário falso), o menu só lista o escolhido: o Firefox sai dele junto.
  tool a11y key space; sleep 0.8; snap M5
  check "Espaço reabre o menu no mesmo chip, agora com Só o microfone marcado" \
    equals "$(menu M5 "(m['isOpen'], m['chip'], m['items'][:2])")" "(True, 'Áudio da reunião', ['# Áudio da reunião', '✓ Só o microfone'])"
  post escape
  tool a11y press controls:Microfone; sleep 0.8; snap M6
  check "o VoiceOver (acionar o elemento) também abre o menu" \
    equals "$(menu M6 "(m['isOpen'], m['chip'])")" "(True, 'Microfone')"
  post escape
  key escape; sleep 0.4
  quit
}
flag_utterance() { # junta as falas remotas num grupo só e marca a primeira como voz incerta
  python3 - "$work/fake" <<'PY'
import json, pathlib, sys
path = next(pathlib.Path(sys.argv[1]).rglob("documento.json"))
document = json.loads(path.read_text())
remote = [u for u in document["utterances"] if u["speakerID"] != "voce"]
for utterance in remote:
    utterance["speakerID"] = remote[0]["speakerID"]
remote[0]["flags"] = ["uncertainVoice"]
path.write_text(json.dumps(document))
PY
}
run_section() { # run_section <função>
  local code
  while true; do
    echo
    wait_idle
    (
      failed=0
      pid=""
      trap '[[ -z "$pid" ]] || kill "$pid" 2>/dev/null' EXIT
      "$1"
      exit "$failed"
    )
    code=$?
    [[ "$code" == 4 ]] || break
    [[ "$(date +%s)" -lt "$deadline" ]] || break
  done
  [[ "$code" == 0 ]] || failed=1
}

[[ -x "$new_app" ]] || make -C "$root" build >/dev/null
source "$here/isolar.sh"
new_app="$(isolate_app "$new_app" "$work/copia-depois" T19)" || exit 1
if [[ -n "$old_app" ]]; then old_app="$(isolate_app "$old_app" "$work/copia-antes" T19antes)" || exit 1; fi
app="$new_app"
mkdir -p "$caps"
build_tool "$here/../01/timbro-debug.swift" "$work/timbro-debug" || exit 1
build_tool "$here/rajada.swift" "$work/rajada" || exit 1
swiftc "$here/pixels.swift" -o "$work/pixels" 2>/dev/null || exit 1

{
  trap '[[ -z "$pid" ]] || kill "$pid" 2>/dev/null' EXIT # o bloco roda num subshell, com o seu `pid`
  echo "Timbro (macOS $(sw_vers -productVersion)), acabamento P1 a P9 do ticket 19"
  echo
  echo "== 1 · capturas fora da tela =="
  if [[ -n "$old_app" ]]; then
    render "$old_app" antes
    echo "   antes: capturas do executável anterior ao acabamento"
  fi
  render "$new_app" depois
  echo "   $(ls "$caps" | grep -c -- '-depois-') capturas de depois e $(ls "$caps" | grep -c -- '-antes-') de antes em acabamento/"

  run_section sec_p9
  run_section sec_p4p5
  run_section sec_p4_revisao
  run_section sec_p6
  run_section sec_p7
  run_section sec_medidas
  run_section sec_p8
  [[ -z "$old_app" ]] || run_section sec_antes

  echo
  if [[ "$failed" == 0 ]]; then echo "Tudo conferido."; else echo "HOUVE FALHAS (linhas com ✘)."; fi
  [[ "$failed" == 0 ]]
} 2>&1 | tee "$here/verificar-acabamento.txt"
exit "${PIPESTATUS[0]}"
