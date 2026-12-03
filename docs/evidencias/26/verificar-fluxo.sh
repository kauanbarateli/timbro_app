#!/bin/bash
# Verifica o ticket 26 (organização de reuniões longas) no app de verdade (build Debug,
# `--fake-session`) com o Claude falso: nenhuma chamada ao Claude, sem microfone, sem som, sem
# permissão do macOS, sem rede e sem tocar nas preferências, nas pastas ou nas sessões de quem usa
# a máquina. A reunião é inventada (`DebugLongMeeting`, 300 falas, que vão ao Claude em partes); o
# resto é o código real: `Session`, fila, `MeetingOrganizer`, conferência, `organizacao.json`,
# exportador e painel.
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo
# de depuração): os comandos daqui não chegam ao Timbro de quem usa a máquina, nem os dele chegam à
# cópia. Ela aparece no Dock como **Timbro TESTE**. Os botões são acionados como o VoiceOver
# aciona (`a11y press`), sem tomar o teclado, e os cliques de quem usa o Mac atravessam a cópia.
#
#   A  `part-once`: a parte 2 é recusada uma vez, repetida sozinha, e a reunião sai organizada
#   B  `part-refused`: a parte 2 nunca passa → repetida, dividida em metades até o menor trecho e
#      só então falha, com o diagnóstico e a resposta recusada na pasta; **Tentar de novo**
#      continua dos trechos, sem refazer a visão geral nem a parte 1
#   C  falhou e o app foi fechado: ao reabrir, avisa sem chamar o Claude; Tentar de novo continua
#      de onde parou
#   D  `kill -9` no meio: ao reabrir, continua sozinho da parte que faltava
#   E  `part-halves`: a parte 2 só passa dividida, e a reunião sai organizada
#   F  `very-long` (mais de três horas): resumo, decisões e tarefas por blocos, juntados no fim
#   G  **Nova gravação** com a anterior no Claude: grava, e a anterior sai organizada no meio
#   H  **Iniciar gravação** do menu, e a anterior falha no meio: o painel de gravação não muda; o
#      aviso vem depois, com **Tentar de novo**
#   I  falha na tela e outra gravação: a anterior fica guardada, com **Entendi**
#   J  **Nova gravação** com a falha na tela: vai aos controles; o aviso volta ao reabrir o painel
#   K  os logs: categoria, chamada e tentativa, sem o texto da reunião
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou.
#
#   docs/evidencias/26/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT26"
prefix="timbro.t26vf." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t26-verificacao"
pid=""
pids=() # todos os que este roteiro abriu, para achar as linhas deles no log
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
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t26vf" \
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
# Desde a D20 (ticket 25), a organização vem desligada: este roteiro a liga no conjunto de teste.
defaults write "$suite" files.organizeWithClaude -bool true
# Desde o ticket 30 as chamadas andam juntas. Este roteiro confere a ordem delas, uma de cada vez;
# as simultâneas são do `docs/evidencias/30/verificar-fluxo.sh`.
defaults write "$suite" organize.concurrency -int 1

tool() { "$work/gancho" "$@"; }
launch() { # launch <modo do Claude falso>
  TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_CLAUDE="$1" \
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
  for _ in $(seq 1 $((${2:-30} * 4))); do
    eval "$1" >/dev/null 2>&1 && return 0
    sleep 0.25
  done
  echo "   (não chegou: $1)"
  return 1
}
documents="$fake/Documentos/Reuniões"
markdown() { find "$documents" -name '*.md' 2>/dev/null | head -1; }
speeches() { grep -c '^\*\*[0-9:]\{8\} · ' "$1"; } # as falas de um .md
clear_documents() { rm -rf "${documents:?}"; }
session_folder() { ls -dt "$fake"/Sessoes/*/ 2>/dev/null | head -1 | sed 's:/$::'; } # a mais nova
record_field() { # record_field <pasta> <expressão python sobre r, o organizacao.json>
  python3 -c "import json; r=json.load(open('$1/organizacao.json')); print($2)" 2>/dev/null
}
record() { # uma gravação curta, até o arquivo salvo
  tool session start
  wait_state recording 20
  sleep 2
  tool session stop
  wait_state saved 90
}
snapshot() { tool a11y snapshot "controls:$out/$1.png"; sleep 0.6; } # o painel como está
organized_files() { grep -l '^organizado: true' "$documents"/*.md 2>/dev/null | wc -l | tr -d ' '; }
folders() { ls -d "$fake"/Sessoes/*/ 2>/dev/null | wc -l | tr -d ' '; }
calls_line() { # as chamadas de um estado, com quantas falas cada uma levou
  field "$1" "' · '.join(r['call']+' '+str(r['speeches'])+' falas'+(' (repetição)' if r['retry'] else '')+(' RECUSADA' if r['answer']=='refused' else '')+' ['+r['effort']+']' for r in q)"
}
# Quantas partes a reunião teve, pelo nome da segunda chamada.
parts="int(q[1]['call'].split()[-1])"
# Uma retomada de quem parou na parte 2 já dividida: começa num trecho menor que a parte, não refaz
# a visão geral nem a parte 1, e vai até a última.
resumed="q[0]['call'].startswith('parte 2 de') and q[0]['speeches']<60 and all(r['call'].startswith('parte ') and not r['call'].startswith('parte 1 de') for r in q) and q[-1]['call'].split()[1]==q[-1]['call'].split()[-1]"

main() {
  echo "Cópia isolada do Timbro com --fake-session e o Claude falso, macOS $(sw_vers -productVersion)"
  echo

  echo "== A · uma parte recusada uma vez =="
  launch part-once
  tool session install-model; sleep 1.5
  record
  wait_org organized 90
  dump A-organizada
  folder="$(session_folder)"
  echo "     chamadas: $(calls_line A-organizada)"
  check "a reunião longa foi em pelo menos três partes" A-organizada "$parts>=3"
  check "só a parte 2 foi repetida, e as outras uma vez" A-organizada \
    "[r['call'] for r in q]==['visão geral','parte 1 de %d'%$parts,'parte 2 de %d'%$parts]+['parte %d de %d'%(k,$parts) for k in range(2,$parts+1)]"
  check "a repetição foi com esforço médio, e a primeira tentativa com baixo" A-organizada \
    "q[2]['answer']=='refused' and q[2]['effort']=='low' and not q[2]['retry'] and q[3]['retry'] and q[3]['effort']=='medium'"
  check_file "o documento tem as 300 falas, e o .md organizado também" \
    "[[ \$(python3 -c \"import json; print(len(json.load(open('$folder/documento.json'))['utterances']))\") == 300 && \$(speeches \"\$(markdown)\") == 300 ]] && grep -q '^organizado: true' \"\$(markdown)\""
  check_file "o registro não guarda diagnóstico nem progresso depois de pronto" \
    "[[ \$(record_field '$folder' \"r['stage']=='done' and 'diagnosis' not in r and 'progress' not in r\") == True ]]"
  check_file "a resposta recusada ficou na pasta da sessão" "[[ -s '$folder/resposta-recusada.txt' ]]"
  tool session dismiss; sleep 1.5
  check_file "fechada, sem Manter áudio, a pasta some com a resposta recusada" "[[ ! -e '$folder' ]]"
  clear_documents
  quit_app

  echo
  echo "== B · a parte 2 nunca passa: repete, divide e só então falha; Tentar de novo continua =="
  launch part-refused
  tool session install-model; sleep 1.5
  record
  wait_org failed 90
  sleep 0.8
  dump B1-falhou
  folder="$(session_folder)"
  echo "     chamadas: $(calls_line B1-falhou)"
  check "visão geral, parte 1 e depois só a parte 2; nada da parte 3" B1-falhou \
    "[r['call'] for r in q[:2]]==['visão geral','parte 1 de %d'%$parts] and all(r['call']=='parte 2 de %d'%$parts and r['answer']=='refused' for r in q[2:])"
  check "três vezes a parte inteira, três a primeira metade, e assim até o menor trecho" B1-falhou \
    "len(q[2:])%3==0 and len(q[2:])>=9 and all(len({r['speeches'] for r in q[k:k+3]})==1 and [r['retry'] for r in q[k:k+3]]==[False,True,True] for k in range(2,len(q),3)) and all(q[k+3]['speeches']<q[k]['speeches'] for k in range(2,len(q)-3,3))"
  check "o painel diz que a transcrição está salva e oferece Tentar de novo" B1-falhou \
    "d['organization']['failure']=='rejected.missingUtterances' and d['controls']['canRetryOrganization'] and 'A transcrição está salva.' in d['voices']['savedNote']"
  diagnosis="$(record_field "$folder" "json.dumps(r['diagnosis'], ensure_ascii=False, sort_keys=True)")"
  echo "     organizacao.json, diagnosis: $diagnosis"
  check_file "o diagnóstico diz a parte 2, o trecho, três tentativas, a recusa e a linha" \
    "[[ \$(record_field '$folder' \"r['stage']=='failed' and r['diagnosis']['call']['kind']=='part' and r['diagnosis']['call']['part']==2 and len(r['diagnosis']['call']['halves'])>=2 and r['diagnosis']['attempts']==3 and r['diagnosis']['rejection']=='missingUtterances' and r['diagnosis']['line']>0\") == True ]]"
  check_file "o diagnóstico não tem texto da reunião" "! grep -Eqi 'fornecedor|cronograma|item [0-9]' <<<'$diagnosis'"
  check_file "o progresso guardado tem a visão geral, a parte 1 e o que foi dividido" \
    "[[ \$(record_field '$folder' \"len(r['progress']['overviews'])==1 and len(r['progress']['parts'])==1 and len(r['progress']['splits'])>=2\") == True ]]"
  line="$(record_field "$folder" "r['diagnosis']['line']")"
  check_file "a linha anotada existe em resposta-recusada.txt" "[[ -n \"\$(sed -n '${line}p' '$folder/resposta-recusada.txt')\" ]]"
  head -n 4 "$folder/resposta-recusada.txt" | cut -c1-90 > "$out/B1-resposta-recusada-inicio.txt"
  check_file "o .md segue sendo a transcrição" "! grep -q '^organizado:' \"\$(markdown)\""
  before="$(field B1-falhou "len(q)")"
  tool session claude-ok; sleep 0.5
  press "Tentar de novo"
  wait_org organized 90
  sleep 0.5
  dump B2-retomada
  retried="$(field B2-retomada "' · '.join(r['call']+' '+str(r['speeches'])+' falas' for r in q[$before:])")"
  echo "     chamadas depois do Tentar de novo: $retried"
  check "Tentar de novo começa num trecho da parte 2: nem visão geral nem parte 1" B2-retomada \
    "(lambda q: $resumed)(q[$before:])"
  check_file "organizada, com as 300 falas, no mesmo arquivo" \
    "[[ \$(speeches \"\$(markdown)\") == 300 ]] && grep -q '^organizado: true' \"\$(markdown)\""
  tool session dismiss; sleep 1.5
  clear_documents
  quit_app

  echo
  echo "== C · falhou, o app foi fechado, e Tentar de novo continua de onde parou =="
  launch part-refused
  tool session install-model; sleep 1.5
  record
  wait_org failed 90
  folder="$(session_folder)"
  quit_app
  launch ok
  sleep 1
  dump C1-aviso
  check "ao reabrir, avisa a falha sem chamar o Claude" C1-aviso \
    "d['organization']['problem'].startswith('Não organizei “') and q==[]"
  tool session organize-retry # o gancho age como o botão do aviso
  wait_file "grep -q '^organizado: true' \"\$(markdown)\"" 60
  dump C2-retomada
  echo "     chamadas: $(calls_line C2-retomada)"
  check "a nova tentativa começa num trecho da parte 2" C2-retomada "$resumed"
  quit_app
  clear_documents

  echo
  echo "== D · kill -9 no meio de uma reunião longa =="
  launch part-once
  tool session install-model; sleep 1.5
  tool session start
  wait_state recording 20
  sleep 2
  tool session stop
  # Sem esperar pelo despejo: o que vale é o momento em que a primeira parte fica guardada.
  for _ in $(seq 1 600); do
    folder="$(session_folder)"
    done_parts="$(record_field "$folder" "len(r['progress']['parts'])")"
    [[ "${done_parts:-0}" -ge 1 ]] && break
    sleep 0.05
  done
  kill -9 "$pid"; wait "$pid" 2>/dev/null; pid=""
  stored="$(record_field "$folder" "'%s, %d parte(s) guardada(s)' % (r['stage'], len(r['progress']['parts']))")"
  echo "     no momento do kill -9: $stored"
  check_file "a organização ficou pendente, com a visão geral e as partes prontas" \
    "[[ \$(record_field '$folder' \"r['stage']=='pending' and len(r['progress']['overviews'])==1 and 1<=len(r['progress']['parts'])<=3\") == True ]]"
  launch ok
  wait_file "grep -q '^organizado: true' \"\$(markdown)\"" 60
  dump D-retomada
  echo "     chamadas ao reabrir: $(calls_line D-retomada)"
  check "ao reabrir, continua sozinho: nem visão geral nem parte 1" D-retomada \
    "len(q)>=1 and all(r['call']!='visão geral' and not r['call'].startswith('parte 1 de') for r in q)"
  check_file "e a reunião sai organizada, com as 300 falas" "[[ \$(speeches \"\$(markdown)\") == 300 ]]"
  quit_app
  rm -rf "$fake"

  echo
  echo "== E · uma parte que só passa dividida =="
  launch part-halves
  tool session install-model; sleep 1.5
  record
  wait_org organized 120
  dump E-organizada
  echo "     chamadas: $(calls_line E-organizada)"
  check "a parte 2 só foi aceita em trechos de até 30 falas" E-organizada \
    "all((r['answer']=='refused')==(r['speeches']>30) for r in q if r['call'].startswith('parte 2 de'))"
  check "a parte 2 inteira e as metades foram recusadas três vezes cada" E-organizada \
    "sum(r['answer']=='refused' for r in q)==9"
  check_file "organizada até o fim, com as 300 falas" \
    "[[ \$(speeches \"\$(markdown)\") == 300 ]] && grep -q '^organizado: true' \"\$(markdown)\""
  quit_app
  rm -rf "$fake"

  echo
  echo "== F · mais de três horas: a visão geral sai por blocos =="
  launch very-long
  tool session install-model; sleep 1.5
  record
  wait_org organized 240
  dump F-organizada
  echo "     chamadas: $(field F-organizada "str(len(q))+' · '+' · '.join(r['call']+' '+str(r['speeches'])+' falas' for r in q if not r['call'].startswith('parte '))")"
  blocks="sum(r['call'].startswith('visão geral, bloco') for r in q)"
  check "pelo menos quatro blocos, juntados numa chamada, antes das partes" F-organizada \
    "$blocks>=4 and [r['call'] for r in q[:$blocks]]==['visão geral, bloco %d de %d'%(k,$blocks) for k in range(1,$blocks+1)] and q[$blocks]['call']=='junção da visão geral' and all(r['call'].startswith('parte ') for r in q[$blocks+1:])"
  check "os blocos cobrem as 1600 falas, e as partes também" F-organizada \
    "sum(r['speeches'] for r in q[:$blocks])==1600 and sum(r['speeches'] for r in q[$blocks+1:])==1600"
  check_file "organizada, com as 1600 falas" \
    "[[ \$(speeches \"\$(markdown)\") == 1600 ]] && grep -q '^organizado: true' \"\$(markdown)\""
  quit_app
  rm -rf "$fake"

  echo
  echo "== G · Nova gravação com a anterior ainda no Claude =="
  launch slow
  tool session install-model; sleep 1.5
  record
  wait_org organizing 30
  sleep 0.5
  dump G1-organizando
  check "o painel salvo oferece Nova gravação enquanto organiza" G1-organizando \
    "d['controls']['screen']=='saved' and d['controls']['offersNewRecording']"
  snapshot G1-salvo-organizando
  press "Nova gravação"
  dump G2-controles
  check "vai aos controles, com o painel aberto" G2-controles \
    "d['session']['state']=='ready' and d['controls']['screen']=='controls' and d['controls']['isOpen']"
  tool session start
  wait_state recording 20
  sleep 1
  tool session claude-ok
  wait_file "[[ \$(organized_files) == 1 ]]" 30
  sleep 1
  dump G3-gravando
  snapshot G3-gravando-anterior-organizada
  check "a anterior saiu organizada, e o painel segue na gravação, sem tomar o teclado" G3-gravando \
    "d['session']['state']=='recording' and d['controls']['screen']=='recording' and not d['controls']['isKeyWindow'] and d['organization']['problem']==''"
  check_file "só a pasta da gravação em curso ficou" "[[ \$(folders) == 1 ]]"
  tool session stop
  wait_state saved 60
  wait_org organized 60
  sleep 0.8
  dump G4-salva
  snapshot G4-salvo-com-anterior-organizada
  check "o painel da nova conta que a anterior foi organizada" G4-salva \
    "'A reunião anterior foi organizada.' in d['voices']['savedNote']"
  check_file "as duas reuniões estão organizadas" "[[ \$(organized_files) == 2 ]]"
  tool session dismiss; sleep 1
  quit_app
  rm -rf "$fake"

  echo
  echo "== H · Iniciar pelo menu, e a anterior falha no meio da gravação =="
  launch slow
  tool session install-model; sleep 1.5
  record
  wait_org organizing 30
  tool session start # o **Iniciar gravação** do menu, com o painel salvo aberto
  wait_state recording 20
  sleep 1
  tool session claude-limit
  wait_until "d['organization']['problem']!=''" 30
  sleep 0.8
  dump H1-gravando
  snapshot H1-gravando-anterior-falhou
  check "a falha da anterior fica guardada, e o painel segue na gravação, sem tomar o teclado" H1-gravando \
    "d['session']['state']=='recording' and d['controls']['screen']=='recording' and not d['controls']['isKeyWindow']"
  tool session claude-ok; sleep 0.3
  tool session stop
  wait_state saved 60
  wait_org organized 60
  sleep 0.8
  dump H2-salva
  snapshot H2-salvo-com-anterior-sem-organizar
  check "o painel da nova diz que uma anterior não foi organizada" H2-salva \
    "d['controls']['screen']=='saved' and 'Uma reunião anterior não foi organizada.' in d['voices']['savedNote']"
  press "Fechar"
  sleep 0.8
  dump H3-aviso
  snapshot H3-aviso
  check "ao fechar, o painel fica e mostra o aviso, com Tentar de novo" H3-aviso \
    "d['session']['state']=='ready' and d['controls']['isOpen'] and d['controls']['screen']=='notice' and d['controls']['canRetryOrganization']"
  press "Tentar de novo"
  wait_file "[[ \$(organized_files) == 2 ]]" 40
  sleep 1
  check_file "a anterior sai organizada, e as pastas somem" "[[ \$(organized_files) == 2 && \$(folders) == 0 ]]"
  quit_app
  rm -rf "$fake"

  echo
  echo "== I · falha na tela e outra gravação: a anterior não se perde =="
  launch limit
  tool session install-model; sleep 1.5
  record
  wait_org failed 40
  folder="$(session_folder)"
  tool session claude-ok; sleep 0.3
  tool session start
  wait_state recording 20
  sleep 1
  dump I1-gravando
  check "a falha da anterior segue guardada durante a gravação" I1-gravando \
    "d['session']['state']=='recording' and d['organization']['problem']!=''"
  check_file "e a pasta dela ficou, marcada como fechada" \
    "[[ \$(record_field '$folder' \"r['stage']=='failed' and r['isClosed']\") == True ]]"
  tool session stop
  wait_state saved 60
  wait_org organized 60
  tool session dismiss; sleep 1
  dump I2-aviso
  check "fechada a nova, o aviso aparece" I2-aviso \
    "d['controls']['isOpen'] and d['controls']['screen']=='notice'"
  press "Entendi"
  sleep 1
  check_file "entendida, a pasta some e a transcrição fica" "[[ ! -e '$folder' && \$(organized_files) == 1 ]]"
  quit_app
  rm -rf "$fake"

  echo
  echo "== J · Nova gravação com a falha na tela =="
  launch limit
  tool session install-model; sleep 1.5
  record
  wait_org failed 40
  sleep 0.8
  dump J1-falhou
  snapshot J1-salvo-falhou
  check "o painel salvo oferece Tentar de novo e Nova gravação" J1-falhou \
    "d['controls']['canRetryOrganization'] and d['controls']['offersNewRecording']"
  press "Nova gravação"
  dump J2-controles
  check "vai aos controles, sem o aviso na frente" J2-controles \
    "d['session']['state']=='ready' and d['controls']['screen']=='controls' and d['organization']['problem']!=''"
  tool session reopen-panel; sleep 1
  dump J3-reaberto
  check "ao reabrir o painel, o aviso está lá" J3-reaberto \
    "d['controls']['screen']=='notice' and d['controls']['canRetryOrganization']"
  quit_app

  echo
  echo "== K · o log leva categoria, chamada e tentativa, e nada da reunião =="
  sleep 2
  # Pelo PID: o log unificado dá à cópia o nome do binário de origem.
  local ids
  ids="$(printf ' OR processID == %s' "${pids[@]}")"
  /usr/bin/log show --last 30m --info --debug --style compact \
    --predicate "subsystem == \"com.kauanbarateli.timbro\" AND (${ids# OR })" > "$work/log.txt" 2>/dev/null
  grep -i 'organiz' "$work/log.txt" | sed -E 's/^[0-9-]+ [0-9:.]+ +[A-Za-z]+ +[A-Za-z0-9]+\[[0-9a-f:]+\] //' \
    | sort | uniq -c > "$out/log-organizacao.txt"
  cat "$out/log-organizacao.txt"
  check_file "cada recusa diz a categoria, a chamada e a tentativa" \
    "grep -Eq 'resposta recusada \\(rejected.missingUtterances\\), parte 2 de [0-9]+, tentativa 3' '$out/log-organizacao.txt'"
  check_file "a divisão e o trecho em que parou também" \
    "grep -Eq 'Organização: parte 2 de [0-9]+ dividida' '$out/log-organizacao.txt' && grep -Eq 'Organização falhou: rejected.missingUtterances, parte 2 de [0-9]+, trecho [0-9.]+, tentativa 3' '$out/log-organizacao.txt'"
  check_file "nenhuma linha leva fala, resumo, decisão ou título da reunião" \
    "! grep -Eqi 'fornecedor|cronograma|planejamento|Resumo inventado|Decisão de mentira|Reunião de [0-9]' '$work/log.txt'"

  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main > "$out/resultado.txt" 2>&1
status=$?

# Os estados vão para a evidência só com o que o ticket 26 usa: o resto do despejo leva o nome do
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
        "controls": {
            k: d["controls"].get(k)
            for k in ("isOpen", "screen", "canRetryOrganization", "offersNewRecording", "isKeyWindow")
        },
        "savedNote": d["voices"]["savedNote"],
        "organization": d["organization"],
    }
    text = json.dumps(keep, ensure_ascii=False, indent=2, sort_keys=True)
    text = text.replace(work, "<tmp>").replace(home, "~")
    open(os.path.join(target, name), "w").write(text + "\n")
PY
cat "$out/resultado.txt"
exit "$status"
