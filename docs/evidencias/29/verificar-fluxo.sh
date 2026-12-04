#!/bin/bash
# Verifica o ticket 29 (orientações para o Claude) no app de verdade (build Debug, `--fake-session`),
# com o Claude falso (`TIMBRO_FAKE_CLAUDE`): nenhuma chamada ao Claude de verdade nem à API, sem
# microfone, sem som, sem permissão do macOS, sem rede e sem tocar nas preferências, nas pastas nem
# no Keychain de quem usa a máquina. A reunião é a inventada do modo falso (`DebugMeetScript`); o
# resto é o código real: Configurações, preferências, `Session`, fila da organização,
# `MeetingOrganizer`, conferência da resposta, `OrganizedMarkdown` e `manifesto.json`.
#
# Roda numa cópia isolada do Timbro (`docs/evidencias/19/isolar.sh`, com um prefixo de depuração
# só deste roteiro): os comandos daqui não chegam ao Timbro de quem usa a máquina.
#
#   A  as orientações e duas seções extras, preenchidas em Configurações › Organização e mudadas
#      durante a gravação: a reunião sai organizada com as de quando começou
#   B  a reunião seguinte já sai com as novas
#   C  **Tentar de novo** depois de uma falha usa as da gravação
#   D  `kill -9` no meio da organização: ao reabrir, ela é refeita com as da gravação
#   E  reabrir o app mantém o que foi escrito; sem orientações nem seções, o arquivo é o de sempre
#   F  limites: a sexta seção, um título fixo e uma chave colada nas orientações
#   G  a seção Organização desenhada pela cópia (PNG) e os controles como o VoiceOver os lê
#   H  o log do app não leva as orientações, os nomes das seções nem o texto da reunião
#
# Com `TIMBRO_CLICK_THROUGH=1`, os cliques de quem usa o Mac atravessam a cópia. A janela de
# Configurações é desenhada sem aparecer (`settings tab`), sem ativar o app nem tomar o teclado.
# A cópia aparece no Dock como **Timbro TESTE**: encerrá-la aborta a verificação.
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou.
#
#   docs/evidencias/29/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT29"
suite="com.kauanbarateli.timbro.t29-verificacao"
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

source "$here/../19/isolar.sh"
isolated_prefix="timbro.t29vf." # mesmo comprimento de "timbro.debug."

[[ -x "$built/Contents/MacOS/Timbro" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out" "$work/estados"
app="$(isolate_app "$built/Contents/MacOS/Timbro" "$work" "$name")" \
  && plutil -replace CFBundleName -string "Timbro TESTE" "$work/$name.app/Contents/Info.plist" \
  && plutil -replace CFBundleDisplayName -string "Timbro TESTE" "$work/$name.app/Contents/Info.plist" \
  && codesign --force --sign - "$work/$name.app" >/dev/null 2>&1 \
  && build_tool "$here/../01/timbro-debug.swift" "$work/gancho" \
  || { echo "Não consegui montar a cópia isolada do Timbro." >&2; exit 1; }
defaults delete "$suite" 2>/dev/null || true
# Desde a D20 (ticket 25), a organização vem desligada: este roteiro a liga no conjunto de teste.
defaults write "$suite" files.organizeWithClaude -bool true

tool() { "$work/gancho" "$@"; }
setting() { tool settings "$@"; sleep 0.3; }
launch() { # launch <modo do Claude falso>
  TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_CLAUDE="$1" TIMBRO_CLICK_THROUGH=1 \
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
alive() { # a cópia ainda está rodando, ou o roteiro para aqui
  [[ -z "$pid" ]] || kill -0 "$pid" 2>/dev/null && return 0
  echo "  ABORTADO: a cópia de teste foi encerrada por fora (pelo Dock, por exemplo). Rode de novo."
  exit 4
}
dump() { alive; tool dump-state "$work/estados/$1.json"; sleep 0.4; }
arvore="$here/../19/arvore.py"
a11y() { # o despejo da árvore de acessibilidade, em $work/arvore.json
  rm -f "$work/arvore.json"
  tool dump-accessibility "$work/arvore.json"
  for _ in $(seq 1 40); do
    python3 -c "import json; json.load(open('$work/arvore.json'))" 2>/dev/null && return 0
    sleep 0.1
  done
  return 1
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
markdown() { find "$documents" -name '*.md' 2>/dev/null | head -1; }
clear_documents() { rm -rf "${documents:?}"; }
session_folder() { ls -dt "$fake"/Sessoes/*/ 2>/dev/null | head -1 | sed 's:/$::'; } # a mais nova
# Os títulos ## do arquivo, na ordem.
headings() { grep '^## ' "$1" | sed 's/^## //' | tr '\n' '|'; }
# As orientações e as seções que o manifesto da sessão congelou.
frozen() {
  python3 - "$1/manifesto.json" <<'PY'
import json, sys
instructions = json.load(open(sys.argv[1]))["instructions"]
print(instructions["guidance"].replace("\n", " / ") + " [" + ", ".join(instructions["extraSections"]) + "]")
PY
}
record() { # uma gravação curta, até o arquivo salvo
  tool session start
  wait_state recording 20
  sleep 2
  tool session stop
  wait_state saved 40
}
close_session() { tool session dismiss; sleep 1.5; clear_documents; }

# As duas versões que o roteiro alterna.
old_guidance='Destaque riscos e prazos.\nResumo em tópicos curtos.'
new_guidance='Fale só de custos.'
old_frozen='Destaque riscos e prazos. / Resumo em tópicos curtos. [Riscos, Perguntas em aberto]'
with_old='Resumo|Decisões|Tarefas|Riscos|Perguntas em aberto|Transcrição|'
with_new='Resumo|Decisões|Tarefas|Custos|Transcrição|'
without='Resumo|Decisões|Tarefas|Transcrição|'
use_old() { # as orientações e as duas seções do começo
  setting section-remove Custos
  setting guidance "$old_guidance"
  setting section-add Riscos
  setting section-add "Perguntas em aberto"
  sleep 0.5
}
use_new() { # outras, como quem muda de ideia
  setting section-remove Riscos
  setting section-remove "Perguntas em aberto"
  setting guidance "$new_guidance"
  setting section-add Custos
  sleep 0.5
}

main() {
  echo "Cópia isolada do Timbro com --fake-session e o Claude falso, macOS $(sw_vers -productVersion)"
  echo

  launch ok
  tool session install-model; sleep 1.5
  tool settings tab organizacao; sleep 1

  echo "== A · mudadas durante a gravação, valem as de quando ela começou =="
  use_old
  dump A1-preenchidas
  check "as orientações e as duas seções ficam guardadas" A1-preenchidas \
    "d['settings']['stored']['guidance']=='Destaque riscos e prazos.\nResumo em tópicos curtos.' and d['settings']['stored']['extraSections']==['Riscos','Perguntas em aberto']"
  check "a prévia mostra as seções entre Tarefas e Transcrição" A1-preenchidas \
    "[d['settings']['model']['organizedPreview'].index(h) for h in ('## Tarefas','## Riscos','## Perguntas em aberto','## Transcrição')]==sorted(d['settings']['model']['organizedPreview'].index(h) for h in ('## Tarefas','## Riscos','## Perguntas em aberto','## Transcrição'))"
  tool session start
  wait_state recording 20
  tool session meet-signals
  wait_until "d['bridge']['fakeSignals']['sent']==d['bridge']['fakeSignals']['scheduled']>0" 40
  use_new
  dump A2-mudadas-gravando
  check "no meio da gravação, a janela já tem as novas" A2-mudadas-gravando \
    "d['session']['state']=='recording' and d['settings']['stored']['extraSections']==['Custos'] and d['settings']['stored']['guidance']=='Fale só de custos.'"
  tool session stop
  wait_state saved 40
  wait_org organized 40
  folder="$(session_folder)"
  file="$(markdown)"
  cp "$file" "$out/A-organizada.md"
  check_file "o .md organizado traz Riscos e Perguntas em aberto entre Tarefas e Transcrição, sem Custos" \
    "[[ \$(headings '$file') == '$with_old' ]]"
  check_file "e cada uma com o que o Claude devolveu para ela" \
    "grep -q 'Item de mentira da seção Riscos ' '$file' && grep -q 'Item de mentira da seção Perguntas em aberto ' '$file'"
  check_file "o manifesto da sessão guarda as de quando a gravação começou" \
    "[[ \$(frozen '$folder') == '$old_frozen' ]]"
  echo "          títulos: $(headings "$file")"
  echo "          manifesto: $(frozen "$folder")"
  close_session

  echo
  echo "== B · a reunião seguinte sai com as novas =="
  record
  wait_org organized 40
  file="$(markdown)"
  cp "$file" "$out/B-seguinte.md"
  check_file "o .md traz Custos, sem Riscos nem Perguntas em aberto" "[[ \$(headings '$file') == '$with_new' ]]"
  echo "          títulos: $(headings "$file")"
  close_session

  echo
  echo "== C · Tentar de novo usa as da gravação =="
  use_old
  tool session claude-limit; sleep 0.5
  record
  wait_org failed
  use_new
  tool session claude-ok; sleep 0.5
  tool session organize-retry
  wait_org organized 40
  file="$(markdown)"
  check_file "a repetição organiza com Riscos e Perguntas em aberto" "[[ \$(headings '$file') == '$with_old' ]]"
  echo "          títulos: $(headings "$file")"
  close_session

  echo
  echo "== D · kill -9 no meio da organização =="
  use_old
  tool session claude-slow; sleep 0.5
  record
  wait_org organizing
  folder="$(session_folder)"
  file="$(markdown)"
  use_new
  kill -9 "$pid"; wait "$pid" 2>/dev/null; pid=""
  launch ok
  wait_file "grep -q '^organizado: true' '$file'" 30
  check_file "ao reabrir, a organização é refeita com as da gravação" "[[ \$(headings '$file') == '$with_old' ]]"
  check_file "que o manifesto manteve" "[[ \$(frozen '$folder') == '$old_frozen' ]]"
  echo "          títulos: $(headings "$file")"
  clear_documents

  echo
  echo "== E · reabrir mantém o escrito; sem nada, o arquivo é o de sempre =="
  tool settings tab organizacao; sleep 1
  dump E1-reaberto
  check "o app reaberto mostra as orientações e a seção escritas antes" E1-reaberto \
    "d['settings']['model']['guidance']=='Fale só de custos.' and d['settings']['model']['extraSections']==['Custos']"
  setting section-remove Custos
  setting guidance ""
  record
  wait_org organized 40
  file="$(markdown)"
  check_file "sem orientações nem seções, só os títulos fixos" "[[ \$(headings '$file') == '$without' ]]"
  echo "          títulos: $(headings "$file")"
  close_session

  echo
  echo "== F · limites =="
  for section in Riscos "Perguntas em aberto" "Próximos passos por pessoa" "Objeções do cliente" Orçamento; do
    setting section-add "$section"
  done
  setting section-draft Cronograma
  setting section-submit
  sleep 0.5
  dump F1-sexta
  check "a sexta seção não entra, e a janela diz por quê" F1-sexta \
    "len(d['settings']['stored']['extraSections'])==5 and 'Cronograma' not in d['settings']['stored']['extraSections'] and d['settings']['model']['sectionProblem']=='No máximo 5 seções extras.'"
  setting section-remove Orçamento
  setting section-draft "resumo:"
  setting section-submit
  sleep 0.5
  dump F2-titulo-fixo
  check "um título fixo não vira seção extra" F2-titulo-fixo \
    "len(d['settings']['stored']['extraSections'])==4 and d['settings']['model']['sectionProblem']=='Resumo, Decisões, Tarefas e Transcrição já fazem parte do arquivo.'"
  setting guidance "sk-ant-isto-e-de-mentira-para-o-roteiro"
  sleep 0.5
  dump F3-chave
  check "uma chave colada nas orientações não é guardada, e a janela avisa" F3-chave \
    "d['settings']['stored']['guidance']=='' and d['settings']['model']['guidanceWarning'].startswith('Isso parece uma chave')"
  check_file "nem fica nas preferências do conjunto de teste" "! defaults read '$suite' | grep -q 'sk-ant-'"

  echo
  echo "== G · a seção Organização na cópia =="
  setting section-remove "Próximos passos por pessoa"
  setting section-remove "Objeções do cliente"
  setting section-draft ""
  setting guidance "$old_guidance"
  tool settings tab organizacao; sleep 1
  tool settings snapshot-tall "$out/instrucoes-na-copia.png"; sleep 1.5
  check_file "a janela é desenhada sem aparecer" "[[ -s '$out/instrucoes-na-copia.png' ]]"
  a11y
  python3 "$arvore" controls "$work/arvore.json" settings > "$out/acessibilidade-instrucoes.txt" 2>&1
  for label in "TextArea: Orientações para o Claude" "Button: Tirar a seção Riscos" \
    "Button: Tirar a seção Perguntas em aberto" "Button: Adicionar a seção Próximos passos por pessoa" \
    "Button: Adicionar a seção Objeções do cliente" "TextField: Nome da seção extra"; do
    check_file "o VoiceOver lê “${label#*: }”" "grep -q '^$label' '$out/acessibilidade-instrucoes.txt'"
  done
  check_file "e nenhum controle da janela fica sem nome" "python3 '$arvore' unlabeled '$work/arvore.json' settings"
  quit_app

  echo
  echo "== H · os logs não levam o texto =="
  sleep 2
  # Pelo PID: o log unificado dá à cópia o nome do binário de origem.
  local ids
  ids="$(printf ' OR processID == %s' "${pids[@]}")"
  /usr/bin/log show --last 20m --info --debug --style compact \
    --predicate "subsystem == \"com.kauanbarateli.timbro\" AND (${ids# OR })" > "$work/log.txt" 2>/dev/null
  grep -i 'organiz' "$work/log.txt" | sed -E 's/^[0-9-]+ [0-9:.]+ +[A-Za-z]+ +[A-Za-z0-9]+\[[0-9a-f:]+\] //' \
    | sort | uniq -c > "$out/log-organizacao.txt"
  check_file "o log do app tem as linhas da organização" "[[ -s '$out/log-organizacao.txt' ]]"
  check_file "e nenhuma leva orientação, nome de seção, fala, nome ou resumo da reunião" \
    "! grep -Eqi 'Destaque riscos|tópicos curtos|Fale só de custos|Perguntas em aberto|Objeções do cliente|sk-ant-|Item de mentira|Resumo inventado|Bruno Lima|bom dia|Reunião de [0-9]' '$work/log.txt'"

  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main > "$out/resultado.txt" 2>&1
status=$?
# A árvore traz o caminho da pasta de teste: troca a pasta pessoal e as temporárias.
python3 "$arvore" scrub "$out/acessibilidade-instrucoes.txt" "$out/resultado.txt" >/dev/null 2>&1
cat "$out/resultado.txt"
exit $status
