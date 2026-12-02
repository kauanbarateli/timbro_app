#!/bin/bash
# Verifica o ticket 24 (Organizar com o Claude) no app de verdade (build Debug, `--fake-session`),
# com o Claude falso (`TIMBRO_FAKE_CLAUDE`): nenhuma chamada ao Claude de verdade, sem microfone,
# sem som, sem permissão do macOS, sem rede e sem tocar nas preferências nem nas pastas de quem usa
# a máquina. As falas e as vozes vêm do modo falso (a reunião inventada de `DebugMeetScript`); o
# resto é o código real: `Session`, fila da organização, `MeetingOrganizer`, conferência da
# resposta, exportador, `organizacao.json`, painel, revisão e Configurações.
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo
# de depuração, do mesmo tamanho): as notificações de depuração chegam a todo build Debug aberto, e
# assim os comandos daqui não chegam ao Timbro de quem usa a máquina, nem os dele chegam à cópia.
#
#   A  salva → organiza: a transcrição fica no lugar enquanto o Claude trabalha e depois é trocada
#      pela versão organizada, no mesmo arquivo
#   B  salvar a revisão de falantes organiza de novo, com os nomes novos
#   C  o plano no limite: a transcrição fica, o painel diz por quê, e **Tentar de novo** resolve
#   D  os outros jeitos de falhar: resposta cortada, tempo esgotado, sem login, sem Claude Code
#   E  o painel fechado no meio: o Claude termina, a pasta da sessão é apagada só depois; se
#      falhar, o painel pronto avisa, com **Tentar de novo** e **Entendi**
#   F  o arquivo editado por fora não é sobrescrito
#   G  `kill -9` no meio da organização: o arquivo fica inteiro e a organização é refeita ao reabrir
#   H  o interruptor desligado e o estado do Claude Code em Configurações › Arquivos
#   I  os logs do app não levam o texto da reunião
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou.
#
#   docs/evidencias/24/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT24"
prefix="timbro.t24vf." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t24-verificacao"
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
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t24vf" \
    "$copy/Contents/Info.plist" || return 1
  swap_prefix "$copy/Contents/MacOS/$name" "$copy/Contents/MacOS/$name" || return 1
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

tool() { "$work/gancho" "$@"; }
launch() { # launch <modo do Claude falso>
  TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_CLAUDE="$1" \
    "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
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
dump() { tool dump-state "$work/estados/$1.json"; sleep 0.4; }
field() { python3 -c "import json; d=json.load(open('$work/estados/$1.json')); print($2)"; }
check() { # check <descrição> <estado> <expressão python sobre d que deve ser verdadeira>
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
wait_org() { wait_until "d['organization']['status']=='$1'" "${2:-40}"; }
wait_file() { # wait_file <teste> [segundos]
  for _ in $(seq 1 $((${2:-30} * 4))); do
    eval "$1" >/dev/null 2>&1 && return 0
    sleep 0.25
  done
  echo "   (não chegou: $1)"
  return 1
}
documents="$fake/Documentos/Reuniões"
markdowns() { find "$documents" -name '*.md' 2>/dev/null; }
markdown() { markdowns | head -1; }
markdown_count() { markdowns | wc -l | tr -d ' '; }
clear_documents() { rm -rf "${documents:?}"; }
session_folder() { ls -dt "$fake"/Sessoes/*/ 2>/dev/null | head -1 | sed 's:/$::'; } # a mais nova
record_stage() { python3 -c "import json; print(json.load(open('$1/organizacao.json'))['stage'])"; }
calls() { dump calls; field calls "d['organization']['claude']['calls']"; }
record() { # uma gravação curta, até o arquivo salvo
  tool session start
  wait_state recording 20
  sleep 2
  tool session stop
  wait_state saved 40
}

main() {
  echo "Cópia isolada do Timbro com --fake-session e o Claude falso, macOS $(sw_vers -productVersion)"
  echo

  launch slow
  tool session install-model; sleep 1.5

  echo "== A · salva e organiza =="
  tool session start
  wait_state recording 20
  tool session meet-signals
  wait_until "d['bridge']['fakeSignals']['sent']==d['bridge']['fakeSignals']['scheduled']>0" 40
  sleep 1
  tool session stop
  wait_state saved 40
  wait_org organizing
  dump A1-organizando
  folder="$(session_folder)"
  first="$(markdown)"
  cp "$first" "$out/A1-transcricao.md"
  check "o painel diz que está organizando" A1-organizando \
    "d['organization']['status']=='organizing' and 'Organizando com o Claude…' in d['voices']['savedNote'] and d['controls']['screen']=='saved'"
  check_file "enquanto o Claude trabalha, o arquivo é o da transcrição" \
    "grep -q '^## Transcrição' '$first' && ! grep -q '^organizado:' '$first'"
  check_file "a pasta da sessão guarda a organização pendente" "[[ \$(record_stage '$folder') == pending ]]"
  tool session claude-ok
  wait_org organized 40
  dump A2-organizada
  cp "$first" "$out/A2-organizada.md"
  check "o painel diz que o Claude organizou, na versão 2" A2-organizada \
    "d['session']['savedVersion']==2 and d['voices']['savedNote'].startswith('Organizada pelo Claude.')"
  check_file "o mesmo arquivo foi trocado, sem cópia" "[[ \$(markdown_count) == 1 && '$(markdown)' == '$first' ]]"
  check_file "o front matter é do app, com organizado: true e versao: 2" \
    "grep -q '^organizado: true' '$first' && grep -q '^versao: 2' '$first' && grep -q '^falantes: \\[Você, Participante 1, Bruno Lima, Participante 3\\]' '$first'"
  check_file "resumo, decisões, tarefas, transcrição e assuntos" \
    "grep -q '^## Resumo' '$first' && grep -q '^## Decisões' '$first' && grep -q '^## Tarefas' '$first' && grep -q '^## Transcrição' '$first' && grep -q '^### ' '$first'"
  check_file "cada fala segue com o horário e o nome que o app deu" \
    "[[ \$(grep -c '^\\*\\*[0-9:]\\{8\\} · ' '$first') == \$(grep -c '^\\*\\*[0-9:]\\{8\\} · ' '$out/A1-transcricao.md') && \$(grep -c '· Bruno Lima\\*\\*' '$first') == 3 ]]"
  check_file "a versão organizada fica registrada em exportacoes.json" "grep -q '\"version\" *: *2' '$folder/exportacoes.json'"

  echo
  echo "== B · salvar a revisão organiza de novo =="
  before="$(calls)"
  tool session review; sleep 0.8
  tool session review-select:participante-1; sleep 0.3
  tool session "review-name:Ana Souza"; sleep 0.3
  tool session review-confirm; sleep 0.3
  tool session review-save
  wait_until "d['session']['state']=='saved' and d['organization']['status']=='organized' and not d['review']['open']" 40
  dump B1-revisada
  cp "$(markdown)" "$out/B1-revisada-e-organizada.md"
  after="$(calls)"
  check_file "a revisão pediu uma nova organização ao Claude" "[[ $after -gt $before ]]"
  check_file "o arquivo organizado traz o nome confirmado, no mesmo lugar" \
    "[[ \$(markdown_count) == 1 ]] && grep -q '^organizado: true' '$(markdown)' && grep -q '^revisado: true' '$(markdown)' && grep -q '· Ana Souza\\*\\*' '$(markdown)' && ! grep -q 'Participante 1\\*\\*' '$(markdown)'"
  tool session dismiss; sleep 1.5
  check_file "organizada e fechada, sem Manter áudio, a pasta da sessão é apagada" "[[ ! -e '$folder' ]]"
  clear_documents

  echo
  echo "== C · limite do plano e Tentar de novo =="
  tool session claude-limit; sleep 0.5
  record
  wait_org failed
  dump C1-falhou
  folder="$(session_folder)"
  cp "$(markdown)" "$work/C1.md"
  check "a falha tem nome e o painel diz que a transcrição está salva" C1-falhou \
    "d['organization']['failure']=='planLimit' and d['organization']['note'].startswith('Não organizei: ') and 'A transcrição está salva.' in d['voices']['savedNote']"
  check_file "o .md da transcrição ficou como estava" "! grep -q '^organizado:' '$work/C1.md' && grep -q '^versao: 1' '$work/C1.md'"
  check_file "a falha fica anotada na pasta da sessão" "[[ \$(record_stage '$folder') == failed ]]"
  tool session claude-ok; sleep 0.5
  tool session organize-retry
  wait_org organized 40
  dump C2-tentou-de-novo
  check_file "Tentar de novo organizou o mesmo arquivo" "[[ \$(markdown_count) == 1 ]] && grep -q '^organizado: true' '$(markdown)'"
  tool session dismiss; sleep 1.5
  clear_documents

  echo
  echo "== D · os outros jeitos de falhar =="
  for pair in bad:rejected.truncated timeout:timedOut logged-out:notLoggedIn absent:claudeNotFound; do
    mode="${pair%%:*}"; code="${pair##*:}"
    tool session "claude-$mode"; sleep 0.5
    record
    wait_org failed
    dump "D-$mode"
    echo "     $mode: $(field "D-$mode" "d['organization']['note']")"
    check "$mode → $code, com o motivo no painel" "D-$mode" "d['organization']['failure']=='$code'"
    check_file "$mode: o .md segue sendo a transcrição" "[[ \$(markdown_count) == 1 ]] && ! grep -q '^organizado:' '$(markdown)'"
    tool session dismiss; sleep 1.5
    clear_documents
  done

  echo
  echo "== E · o painel fechado no meio da organização =="
  tool session claude-slow; sleep 0.5
  record
  wait_org organizing
  folder="$(session_folder)"
  tool session dismiss; sleep 1.5
  dump E1-fechado
  check "o painel volta ao pronto e o Claude segue trabalhando" E1-fechado "d['session']['state']=='ready'"
  check_file "a pasta da sessão fica enquanto o Claude não termina" "[[ -f '$folder/documento.json' ]]"
  tool session claude-ok
  wait_file "[[ ! -e '$folder' ]]"
  check_file "organizado: o arquivo muda e a pasta da sessão é apagada" "[[ ! -e '$folder' ]] && grep -q '^organizado: true' '$(markdown)'"
  clear_documents

  tool session claude-slow; sleep 0.5
  record
  wait_org organizing
  folder="$(session_folder)"
  tool session dismiss; sleep 1.5
  tool session claude-timeout
  wait_until "d['organization']['problem']!=''" 20
  sleep 0.8
  dump E2-aviso
  check "falhando com o painel fechado, o painel pronto abre com o aviso" E2-aviso \
    "d['session']['state']=='ready' and d['controls']['screen']=='notice' and d['controls']['isOpen'] and d['organization']['problem'].startswith('Não organizei “')"
  echo "     aviso: $(field E2-aviso "d['organization']['problem']" | sed 's/“.*”/“…”/')"
  tool session claude-ok; sleep 0.5
  tool session organize-retry
  wait_file "[[ ! -e '$folder' ]]"
  dump E3-aviso-resolvido
  check "Tentar de novo a partir do aviso organiza e tira o aviso" E3-aviso-resolvido "d['organization']['problem']==''"
  check_file "e a pasta da sessão é apagada" "[[ ! -e '$folder' ]] && grep -q '^organizado: true' '$(markdown)'"
  clear_documents

  tool session claude-slow; sleep 0.5
  record
  wait_org organizing
  folder="$(session_folder)"
  tool session dismiss; sleep 1
  tool session claude-limit
  wait_until "d['organization']['problem']!=''" 20
  tool session acknowledge-notice; sleep 1
  dump E4-entendi
  check "Entendi tira o aviso" E4-entendi "d['organization']['problem']==''"
  check_file "com a transcrição como ficou, e a pasta da sessão apagada" "[[ ! -e '$folder' ]] && ! grep -q '^organizado:' '$(markdown)'"
  clear_documents

  echo
  echo "== F · o arquivo editado por fora não é sobrescrito =="
  tool session claude-slow; sleep 0.5
  record
  wait_org organizing
  first="$(markdown)"
  printf '\nAnotação feita por fora.\n' >> "$first"
  cp "$first" "$work/F-editado.md"
  tool session claude-ok
  wait_org organized 40
  dump F1-organizada
  check_file "o arquivo editado ficou byte a byte como a pessoa deixou" "cmp -s '$first' '$work/F-editado.md'"
  check_file "a versão organizada foi para uma cópia ao lado" \
    "[[ \$(markdown_count) == 2 ]] && grep -l '^organizado: true' '$documents'/*'(organizado)'.md"
  markdowns | sed "s:.*/:     :" | sort
  tool session dismiss; sleep 1.5
  clear_documents

  echo
  echo "== G · kill -9 no meio da organização =="
  tool session claude-slow; sleep 0.5
  record
  wait_org organizing
  folder="$(session_folder)"
  first="$(markdown)"
  cp "$first" "$work/G-antes.md"
  kill -9 "$pid"; wait "$pid" 2>/dev/null; pid=""
  check_file "depois do kill -9, o .md da transcrição está inteiro" "cmp -s '$first' '$work/G-antes.md'"
  check_file "e a organização continua pendente na pasta da sessão" "[[ \$(record_stage '$folder') == pending && -f '$folder/documento.json' ]]"
  launch ok
  wait_file "grep -q '^organizado: true' '$first'" 30
  dump G1-reaberto
  check "ao reabrir, a organização foi refeita sozinha" G1-reaberto "d['organization']['claude']['calls']>=1"
  check_file "no mesmo arquivo, e a pasta da sessão segue guardada (nunca foi fechada)" \
    "[[ \$(markdown_count) == 1 ]] && grep -q '^organizado: true' '$first' && [[ -f '$folder/documento.json' && ! -e '$folder/organizacao.json' ]]"
  clear_documents

  echo
  echo "== H · o interruptor e Configurações › Arquivos =="
  tool settings organize off; sleep 0.8
  before="$(calls)"
  record
  sleep 2
  dump H1-desligado
  after="$(calls)"
  check "desligado, nada vai ao Claude e o painel não fala nele" H1-desligado \
    "d['organization']['status']=='off' and 'Claude' not in (d['voices']['savedNote'] or '') and d['settings']['stored']['organizeWithClaude']==False"
  check_file "nenhuma chamada a mais, e o .md é o da transcrição" "[[ $after == $before ]] && ! grep -q '^organizado:' '$(markdown)'"
  tool session dismiss; sleep 1
  tool settings organize on; sleep 0.5
  tool settings open arquivos; sleep 1.5
  dump H2-ajustes
  check "a aba Arquivos mostra o interruptor ligado e o Claude achado" H2-ajustes \
    "d['settings']['stored']['organizeWithClaude']==True and d['settings']['model']['claudeCode']=='Claude Code encontrado e com login'"
  tool session claude-logged-out; sleep 0.8
  dump H3-sem-login
  check "sem login, a aba diz o que fazer" H3-sem-login \
    "d['settings']['model']['claudeCode']=='Claude Code encontrado, sem login. No Terminal: claude auth login'"
  tool session claude-absent; sleep 0.8
  tool settings organize-refresh; sleep 0.8
  dump H4-sem-claude
  check "sem o Claude Code, a aba diz que não achou" H4-sem-claude \
    "d['settings']['model']['claudeCode']=='Claude Code não encontrado neste Mac'"
  tool settings close; sleep 0.5
  quit_app

  echo
  echo "== I · os logs não levam o texto =="
  sleep 2
  # Pelo PID: o log unificado dá à cópia o nome do binário de origem.
  local ids
  ids="$(printf ' OR processID == %s' "${pids[@]}")"
  /usr/bin/log show --last 20m --info --debug --style compact \
    --predicate "subsystem == \"com.kauanbarateli.timbro\" AND (${ids# OR })" > "$work/log.txt" 2>/dev/null
  grep -i 'organiz' "$work/log.txt" | sed -E 's/^[0-9-]+ [0-9:.]+ +[A-Za-z]+ +[A-Za-z0-9]+\[[0-9a-f:]+\] //' \
    | sort | uniq -c > "$out/log-organizacao.txt"
  check_file "o log do app tem as linhas da organização" "[[ -s '$out/log-organizacao.txt' ]]"
  check_file "e nenhuma leva fala, nome, resumo ou título da reunião" \
    "! grep -Eqi 'orçamento|bom dia|Bruno Lima|Ana Souza|Resumo inventado|Decisão de mentira|Reunião de [0-9]' '$work/log.txt'"
  cat "$out/log-organizacao.txt"

  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main > "$out/resultado.txt" 2>&1
status=$?

# Os estados vão para a evidência só com o que o ticket 24 usa: o resto do despejo leva o nome do
# app da frente e a geometria das telas de quem usa a máquina.
python3 - "$work/estados" "$out/estados" "$work" <<'PY'
import json, os, sys
source, target, work = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(target, exist_ok=True)
home = os.environ["HOME"]
for name in sorted(os.listdir(source)):
    if name in ("poll.json", "calls.json"):
        continue
    d = json.load(open(os.path.join(source, name)))
    keep = {
        "session": {k: d["session"][k] for k in ("state", "savedVersion", "sessionFolders")},
        "controls": {k: d["controls"].get(k) for k in ("isOpen", "screen", "canReview")},
        "savedNote": d["voices"]["savedNote"],
        "organization": d["organization"],
        "settings": {
            "organizeWithClaude": d["settings"]["stored"]["organizeWithClaude"],
            "claudeCode": d["settings"]["model"]["claudeCode"],
        },
    }
    text = json.dumps(keep, ensure_ascii=False, indent=2, sort_keys=True)
    text = text.replace(work, "<tmp>").replace(home, "~")
    open(os.path.join(target, name), "w").write(text + "\n")
PY
cat "$out/resultado.txt"
exit "$status"
