#!/bin/bash
# Verifica o ticket 30 (organização com chamadas ao mesmo tempo) no app de verdade (build Debug,
# `--fake-session`) com o Claude falso: nenhuma chamada ao Claude, sem microfone, sem som, sem
# permissão do macOS, sem rede e sem tocar nas preferências, nas pastas ou nas sessões de quem usa
# a máquina. A reunião é inventada (`DebugLongMeeting`); o resto é o código real: `Session`, fila,
# `MeetingOrganizer`, conferência, `organizacao.json`, exportador e painel.
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo
# de depuração): os comandos daqui não chegam ao Timbro de quem usa a máquina, nem os dele chegam à
# cópia. Ela aparece no Dock como **Timbro TESTE**. Os botões são acionados como o VoiceOver
# aciona (`a11y press`), sem tomar o teclado, e os cliques de quem usa o Mac atravessam a cópia.
#
# As demoras são as chamadas dos logs públicos de 03/12 divididas por dez, em milissegundos. O
# **antes** é `organize.concurrency` 1, que pede o mesmo, na mesma ordem, de antes do ticket
# (`OrganizationConcurrencyTests`); o **depois** é o padrão, sem preferência nenhuma gravada.
#
#   A  1 h 30 min, antes e depois: visão geral e quatro partes; os dois documentos iguais
#   B  2 h 35 min, antes e depois: três blocos, a junção e seis partes
#   C  `very-long` (mais de três horas): os blocos ao mesmo tempo, a junção depois deles
#   D  `organize.partModel`: o modelo vai só nas partes
#   E  `kill -9` com chamadas em andamento: ao reabrir, só o que faltava
#   F  limite do plano no meio: as outras são canceladas, e **Tentar de novo** continua
#   G  `part-once`: uma parte recusada ao mesmo tempo que as outras é repetida sozinha
#   H  o log público: cada chamada e o total, sem o texto da reunião
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou.
#
#   docs/evidencias/30/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT30"
prefix="timbro.t30vf." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t30-verificacao"
pid=""
pids=() # todos os que este roteiro abriu, para achar as linhas deles no log
labels=() # o cenário de cada um, na mesma ordem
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
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t30vf" \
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
mkdir -p "$out" "$work/estados" "$work/documentos"
isolate || { echo "Não consegui montar a cópia isolada do Timbro." >&2; exit 1; }
app="$work/$name.app/Contents/MacOS/$name"

reset_preferences() { # as preferências do conjunto de teste voltam ao começo
  defaults delete "$suite" 2>/dev/null || true
  # Desde a D20 (ticket 25), a organização vem desligada: este roteiro a liga no conjunto de teste.
  defaults write "$suite" files.organizeWithClaude -bool true
}

tool() { "$work/gancho" "$@"; }
launch() { # launch <cenário> <modo do Claude falso> <demoras> [falas]
  TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_CLAUDE="$2" \
    TIMBRO_FAKE_CLAUDE_DELAY_MS="$3" TIMBRO_FAKE_SPEECHES="${4:-}" TIMBRO_CLICK_THROUGH=1 \
    "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  pids+=("$pid")
  labels+=("$1")
  sleep 2.5
}
quit_app() {
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
  sleep 1
}
alive() { # a cópia ainda está rodando, ou o roteiro para aqui
  [[ -z "$pid" ]] || kill -0 "$pid" 2>/dev/null && return 0
  echo "  ABORTADO: a cópia de teste foi encerrada por fora (pelo Dock, por exemplo). Rode de novo."
  exit 4
}
dump() { alive; tool dump-state "$work/estados/$1.json"; sleep 0.4; }
press() { tool a11y press "controls:$1"; sleep 0.5; } # aciona o botão do painel, como o VoiceOver
field() { python3 -c "import json; d=json.load(open('$work/estados/$1.json')); q=d['organization'].get('claude',{}).get('requests',[]); print($2)"; }
check() { # check <descrição> <estado> <expressão python sobre d (e q, as chamadas) verdadeira>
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
wait_until() { # wait_until <expressão python sobre d> [segundos]
  local expression="$1" limit="${2:-40}"
  for _ in $(seq 1 $((limit * 3))); do
    dump poll
    [[ "$(field poll "bool($expression)" 2>/dev/null)" == "True" ]] && return 0
  done
  echo "   (não chegou em $limit s: $expression)"
  return 1
}
wait_state() { wait_until "d['session']['state']=='$1'" "${2:-40}"; }
wait_org() { wait_until "d['organization']['status']=='$1'" "${2:-60}"; }
wait_file() { # wait_file <teste> [segundos]
  for _ in $(seq 1 $((${2:-30} * 20))); do
    eval "$1" >/dev/null 2>&1 && return 0
    sleep 0.05
  done
  echo "   (não chegou: $1)"
  return 1
}
documents="$fake/Documentos/Reuniões"
markdown() { find "$documents" -name '*.md' 2>/dev/null | head -1; }
speeches() { grep -c '^\*\*[0-9:]\{8\} · ' "$1"; } # as falas de um .md
# O documento sem o que muda de uma gravação para outra: o identificador e a data.
stable() { grep -v -e '^sessao:' -e '^data:' -e '^# ' "$1"; }
session_folder() { ls -dt "$fake"/Sessoes/*/ 2>/dev/null | head -1 | sed 's:/$::'; } # a mais nova
record_field() { # record_field <pasta> <expressão python sobre r, o organizacao.json>
  python3 -c "import json; r=json.load(open('$1/organizacao.json')); print($2)" 2>/dev/null
}
stored_parts() { record_field "$(session_folder)" "len(r['progress']['parts'])"; }
stored_overviews() { record_field "$(session_folder)" "len(r['progress'].get('overviews') or {})"; }
record() { # uma gravação curta, até o arquivo salvo
  tool session install-model; sleep 1.5
  tool session start
  wait_state recording 20
  sleep 2
  tool session stop
}
organize() { # grava e espera a reunião sair organizada
  record
  wait_org organized "${1:-90}"
  sleep 0.5
}
calls_line() { # as chamadas de um estado, na ordem em que saíram
  field "$1" "' · '.join(r['call']+(' (repetição)' if r['retry'] else '')+(' RECUSADA' if r['answer']=='refused' else '') for r in q)"
}
# As partes e os blocos de um estado.
parts="sum(r['call'].startswith('parte ') for r in q)"
blocks="sum(r['call'].startswith('visão geral, bloco') for r in q)"

delays_90="visão geral:4700,parte 1:6500,parte 2:6100,parte 3:6400,parte 4:3000"
# Nas reuniões em blocos: cada bloco 30 s, a junção 8 s e cada parte 60 s.
delays_blocks="3000,junção da visão geral:800$(for k in $(seq 1 20); do printf ',parte %d:6000' "$k"; done)"

before_and_after() { # before_and_after <letra> <falas> <demoras>
  local letter="$1" count="$2" delays="$3" label
  for label in antes depois; do
    reset_preferences
    [[ "$label" == antes ]] && defaults write "$suite" organize.concurrency -int 1
    launch "$letter-$label" ok "$delays" "$count"
    organize 120
    dump "$letter-$label"
    echo "     $label: $(field "$letter-$label" "len(q)") chamadas: $(calls_line "$letter-$label")"
    cp "$(markdown)" "$work/documentos/$letter-$label.md" 2>/dev/null
    quit_app
    rm -rf "$fake"
  done
  check_file "o documento organizado é igual nos dois, fora o identificador, a data e o título com a hora" \
    "cmp <(stable '$work/documentos/$letter-antes.md') <(stable '$work/documentos/$letter-depois.md')"
  check_file "e tem as $count falas" \
    "[[ \$(speeches '$work/documentos/$letter-depois.md') == $count ]] && grep -q '^organizado: true' '$work/documentos/$letter-depois.md'"
}

main() {
  echo "Cópia isolada do Timbro com --fake-session e o Claude falso, macOS $(sw_vers -productVersion)"
  echo "Demoras: as dos logs de 03/12 divididas por dez."
  echo

  echo "== A · 1 h 30 min: visão geral de 4,7 s e partes de 6,5, 6,1, 6,4 e 3,0 s =="
  before_and_after A 377 "$delays_90"
  check "antes e depois pedem o mesmo: a visão geral e quatro partes" A-depois "len(q)==5 and $parts==4"

  echo
  echo "== B · 2 h 35 min: blocos de 3 s, junção de 0,8 s e partes de 6 s =="
  before_and_after B 640 "$delays_blocks"
  check "três blocos, a junção e as partes" B-depois "$blocks==3 and $parts>=6 and sum(r['call']=='junção da visão geral' for r in q)==1"

  echo
  echo "== C · mais de três horas (very-long): os blocos ao mesmo tempo, a junção depois deles =="
  reset_preferences
  launch C very-long "$delays_blocks"
  organize 150
  dump C-organizada
  echo "     chamadas: $(calls_line C-organizada)"
  check "os blocos saem primeiro, e a junção só depois que todos voltaram" C-organizada \
    "$blocks>=4 and [r['call'] for r in q[:$blocks]]==['visão geral, bloco %d de %d'%(k,$blocks) for k in range(1,$blocks+1)] and [r['call'] for r in q].index('junção da visão geral')>=$blocks"
  check_file "organizada, com as 1600 falas" \
    "[[ \$(speeches \"\$(markdown)\") == 1600 ]] && grep -q '^organizado: true' \"\$(markdown)\""
  quit_app
  rm -rf "$fake"

  echo
  echo "== D · organize.partModel =="
  reset_preferences
  defaults write "$suite" organize.partModel claude-sonnet-5-5
  launch D ok 300 377
  organize
  dump D-organizada
  echo "     modelo por chamada: $(field D-organizada "' · '.join(r['call']+' → '+(r['model'] or 'o de sempre') for r in q)")"
  check "o modelo vai nas quatro partes, e a visão geral fica no de sempre" D-organizada \
    "$parts==4 and all(r['model']==('claude-sonnet-5-5' if r['call'].startswith('parte ') else '') for r in q)"
  quit_app
  rm -rf "$fake"

  echo
  echo "== E · kill -9 com chamadas em andamento =="
  reset_preferences
  launch E1 ok "visão geral:500,parte 1:500,parte 2:700,parte 3:30000,parte 4:30000" 377
  record
  wait_file "[[ \$(stored_parts) == 2 && \$(stored_overviews) == 1 ]]" 60
  sleep 0.3
  local folder
  folder="$(session_folder)"
  kill -9 "$pid"; wait "$pid" 2>/dev/null; pid=""
  echo "     no momento do kill -9: $(record_field "$folder" "'%s, a visão geral e %d partes guardadas, duas em andamento' % (r['stage'], len(r['progress']['parts']))")"
  check_file "a organização ficou pendente, com a visão geral e as partes 1 e 2" \
    "[[ \$(record_field '$folder' \"r['stage']=='pending' and len(r['progress']['overviews'])==1 and len(r['progress']['parts'])==2\") == True ]]"
  sleep 1
  launch E2 ok 1500 377
  wait_file "grep -q '^organizado: true' \"\$(markdown)\"" 60
  sleep 0.5
  dump E-retomada
  echo "     chamadas ao reabrir: $(calls_line E-retomada)"
  check "ao reabrir, só as partes 3 e 4 são pedidas" E-retomada \
    "sorted(r['call'] for r in q)==['parte 3 de 4','parte 4 de 4']"
  check_file "e a reunião sai organizada, com as 377 falas" "[[ \$(speeches \"\$(markdown)\") == 377 ]]"
  quit_app
  rm -rf "$fake"

  echo
  echo "== F · limite do plano no meio =="
  reset_preferences
  launch F ok "visão geral:500,parte 1:500,parte 2:4000,parte 3:8000,parte 4:8000" 377
  record
  wait_file "[[ \$(stored_parts) == 1 && \$(stored_overviews) == 1 ]]" 60
  tool session claude-limit # a parte 2, que está em andamento, volta com o limite
  wait_org failed 40
  sleep 0.8
  dump F1-falhou
  folder="$(session_folder)"
  echo "     chamadas: $(calls_line F1-falhou)"
  check "o painel diz o limite do plano e oferece Tentar de novo" F1-falhou \
    "d['organization']['failure']=='planLimit' and d['controls']['canRetryOrganization']"
  check_file "o progresso fica: a visão geral e a parte 1" \
    "[[ \$(record_field '$folder' \"r['stage']=='failed' and len(r['progress']['overviews'])==1 and len(r['progress']['parts'])==1 and r['diagnosis']['call']['part']==2\") == True ]]"
  local before
  before="$(field F1-falhou "len(q)")"
  tool session claude-ok; sleep 0.5
  press "Tentar de novo"
  wait_org organized 60
  sleep 0.5
  dump F2-retomada
  echo "     chamadas depois do Tentar de novo: $(field F2-retomada "' · '.join(r['call'] for r in q[$before:])")"
  check "Tentar de novo pede só as partes 2, 3 e 4" F2-retomada \
    "sorted(r['call'] for r in q[$before:])==['parte 2 de 4','parte 3 de 4','parte 4 de 4']"
  check_file "organizada, com as 377 falas" "[[ \$(speeches \"\$(markdown)\") == 377 ]]"
  quit_app
  rm -rf "$fake"

  echo
  echo "== G · uma parte recusada ao mesmo tempo que as outras =="
  reset_preferences
  launch G part-once 400
  organize
  dump G-organizada
  echo "     chamadas: $(calls_line G-organizada)"
  check "só a parte 2 foi repetida, com esforço médio" G-organizada \
    "sorted(r['call'] for r in q)==sorted(['visão geral','parte 1 de 3','parte 2 de 3','parte 2 de 3','parte 3 de 3']) and [(r['call'],r['effort']) for r in q if r['retry']]==[('parte 2 de 3','medium')]"
  check_file "organizada, com as 300 falas" \
    "[[ \$(speeches \"\$(markdown)\") == 300 ]] && grep -q '^organizado: true' \"\$(markdown)\""
  quit_app
  rm -rf "$fake"

  echo
  echo "== H · o log público: cada chamada e o total, sem o texto da reunião =="
  sleep 3
  # Pelo PID: o log unificado dá à cópia o nome do binário de origem.
  local ids index
  ids="$(printf ' OR processID == %s' "${pids[@]}")"
  /usr/bin/log show --last 30m --info --debug --style compact \
    --predicate "subsystem == \"com.kauanbarateli.timbro\" AND (${ids# OR })" > "$work/log.txt" 2>/dev/null
  : > "$out/log-organizacao.txt"
  for index in "${!pids[@]}"; do
    echo "== ${labels[$index]}" >> "$out/log-organizacao.txt"
    grep -E "\[${pids[$index]}:" "$work/log.txt" | grep 'Organização' \
      | sed -E 's/^[0-9-]+ ([0-9:.]+) .*(Organização)/\1 \2/' >> "$out/log-organizacao.txt"
  done
  # Os tempos: a linha do total de cada reunião.
  {
    echo "cenário | total (relógio) | soma das chamadas | chamadas | ao mesmo tempo"
    awk '/^== /{label=$2} /Organização: [0-9]+ chamadas? \(/{print label "|" $0}' "$out/log-organizacao.txt" \
      | sed -E 's/^([^|]+)\|.*Organização: ([0-9]+) chamadas? .* em ([0-9.]+) s, soma ([0-9.]+) s.*até ([0-9]+) ao mesmo tempo \(limite ([0-9]+)\)(.*)$/\1 | \3 s | \4 s | \2 | \5 de \6\7/'
  } > "$out/tempos.txt"
  cat "$out/tempos.txt"
  total_of() { awk -F' \\| ' -v l="$1" '$1==l{sub(/ s$/,"",$2); print $2; exit}' "$out/tempos.txt"; }
  check_file "A: depois leva menos da metade de antes (cerca de 11 s contra 27 s)" \
    "python3 -c \"import sys; a=float('$(total_of A-antes)'); d=float('$(total_of A-depois)'); sys.exit(0 if 26<a<31 and 10<d<14 else 1)\""
  check_file "B: depois leva menos da metade de antes" \
    "python3 -c \"import sys; a=float('$(total_of B-antes)'); d=float('$(total_of B-depois)'); sys.exit(0 if d<a/2 else 1)\""
  check_file "nunca mais de 3 chamadas ao mesmo tempo, e com o antes, uma" \
    "! grep -Eq 'concorrência ([4-9]|[1-9][0-9]) de' '$out/log-organizacao.txt' && awk '/^== /{l=\$2} /até [0-9]+ ao mesmo tempo/{ if (l ~ /antes/ && \$0 !~ /até 1 ao mesmo tempo/) exit 1; if (l ~ /depois/ && \$0 !~ /até 3 ao mesmo tempo/) exit 1 }' '$out/log-organizacao.txt'"
  check_file "C: os blocos andam três de cada vez" \
    "awk '/^== /{l=\$2} l==\"C\" && /chamada visão geral, bloco .*concorrência 3 de 3/{found=1} END{exit !found}' '$out/log-organizacao.txt'"
  check_file "C: a linha da junção vem depois da de todos os blocos" \
    "awk '/^== /{l=\$2} l==\"C\" && /chamada visão geral, bloco/{block=NR} l==\"C\" && /chamada junção/{merge=NR} END{exit !(merge && block && merge>block)}' '$out/log-organizacao.txt'"
  check_file "F: as chamadas em andamento aparecem como canceladas" \
    "awk '/^== /{l=\$2} l==\"F\" && /chamada parte [34] de 4, tentativa 1: cancelada/{n++} END{exit n<2}' '$out/log-organizacao.txt'"
  check_file "nenhuma linha leva fala, resumo, decisão ou título da reunião" \
    "! grep -Eqi 'fornecedor|cronograma|planejamento|Resumo inventado|Decisão de mentira|Assunto do roteiro|Reunião de [0-9]' '$work/log.txt'"

  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main > "$out/resultado.txt" 2>&1
status=$?

# Os estados vão para a evidência só com o que o ticket 30 usa: o resto do despejo leva o nome do
# app da frente e a geometria das telas de quem usa a máquina.
python3 - "$work/estados" "$out/estados" "$work" <<'PY'
import json, os, sys
source, target, work = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(target, exist_ok=True)
home = os.environ["HOME"]
for name in sorted(os.listdir(source)):
    if name == "poll.json":
        continue
    d = json.load(open(os.path.join(source, name)))
    keep = {
        "session": {k: d["session"][k] for k in ("state", "savedVersion")},
        "controls": {k: d["controls"].get(k) for k in ("screen", "canRetryOrganization")},
        "organization": d["organization"],
    }
    text = json.dumps(keep, ensure_ascii=False, indent=2, sort_keys=True)
    text = text.replace(work, "<tmp>").replace(home, "~")
    open(os.path.join(target, name), "w").write(text + "\n")
PY
cat "$out/resultado.txt"
exit "$status"
