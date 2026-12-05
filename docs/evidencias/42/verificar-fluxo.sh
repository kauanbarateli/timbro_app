#!/bin/bash
# Verifica o ticket 42 (limpeza local sem o Claude) no app de verdade (build Debug,
# `--fake-session`), com o modelo falso da limpeza (`TIMBRO_FAKE_LOCAL_CLEANUP`): sem o Apple
# Intelligence, sem Claude, sem rede, sem microfone, sem som, sem permissão do macOS e sem tocar nas
# preferências nem nas pastas de quem usa a máquina. As falas vêm do modo falso, com hesitações; o
# resto é o código real: `Session`, `CleanupQueue`, `TranscriptCleaner`, conferência, exportador,
# `limpeza.json`, painel e Configurações.
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo de
# depuração, do mesmo tamanho): as notificações de depuração chegam a todo build Debug aberto, e
# assim os comandos daqui não chegam ao Timbro de quem usa a máquina, nem os dele chegam à cópia.
# Nada aqui toma o teclado: os cliques de quem usa o Mac atravessam a cópia (`TIMBRO_CLICK_THROUGH`).
#
#   A  salva → limpa: o `.md` da transcrição fica no lugar enquanto o modelo trabalha, e depois é a
#      versão limpa, no mesmo arquivo; o documento guarda o texto reconhecido e o limpo
#   B  salvar a revisão de falantes leva o texto limpo, sem limpar de novo
#   L  **Transcrever de novo** (ticket 43) limpa o texto novo
#   C  o que o modelo inventa é recusado: a fala fica como foi reconhecida
#   D  o modelo que falha: a transcrição fica e o painel diz o motivo
#   E  sem o Apple Intelligence: o interruptor desligado e explicado, e a limpeza pendente diz o motivo
#   F  desligada ao gravar, nada é limpo; com o Claude organizando, também não
#   G  o interruptor vale o que estava ligado no começo da gravação
#   H  gravar outra reunião segura a limpeza da anterior, que termina depois
#   I  `kill -9` no meio: o arquivo fica inteiro e a limpeza continua da fala que faltava
#   J  os logs do app não levam o texto da reunião
#   K  Configurações › Organização e o painel desenhados pelo próprio app, em PNG
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou.
#
#   docs/evidencias/42/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT42"
prefix="timbro.t42vf." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t42-verificacao"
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
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t42vf" \
    "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleName -string "Timbro TESTE" "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleDisplayName -string "Timbro TESTE" "$copy/Contents/Info.plist" || return 1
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

tool() { "$work/gancho" "$@"; }
launch() { # launch <modo da limpeza falsa> [modo do Claude falso]
  if [[ -n "${2:-}" ]]; then
    TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_LOCAL_CLEANUP="$1" \
      TIMBRO_FAKE_CLAUDE="$2" TIMBRO_CLICK_THROUGH=1 \
      "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  else
    TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_LOCAL_CLEANUP="$1" \
      TIMBRO_CLICK_THROUGH=1 "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  fi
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
wait_cleanup() { wait_until "d['cleanup']['status']=='$1'" "${2:-40}"; }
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
record_stage() { python3 -c "import json; print(json.load(open('$1/limpeza.json'))['stage'])"; }
record_count() { python3 -c "import json; print(len(json.load(open('$1/limpeza.json'))['utterances']))"; }
calls() { dump calls; field calls "d['cleanup']['fake']['calls']"; }
a11y() { # o despejo da árvore de acessibilidade (a que o VoiceOver percorre), em $work/arvore.json
  rm -f "$work/arvore.json"
  tool dump-accessibility "$work/arvore.json"
  wait_file "python3 -c \"import json; json.load(open('$work/arvore.json'))\"" 5
}
tree_has() { # tree_has <janela> <expressão python sobre n, um nó da árvore>
  python3 - "$work/arvore.json" "$1" "$2" <<'PY'
import json, sys
def walk(node):
    yield node
    for child in node.get("children", []):
        yield from walk(child)
nodes = walk(json.load(open(sys.argv[1]))[sys.argv[2]]["content"])
sys.exit(0 if any(eval(sys.argv[3], {"n": n}) for n in nodes) else 1)
PY
}
toggle() { # toggle <valor> <True|False habilitado>: o interruptor da limpeza, com nome e explicação
  tree_has settings "n.get('role')=='AXCheckBox' and n.get('label')=='Limpar a transcrição no Mac' and str(n.get('value'))=='$1' and bool(n.get('enabled'))==$2 and bool(n.get('help'))"
}
record() { # uma gravação curta, até o arquivo salvo
  tool session start
  wait_state recording 20
  sleep 2
  tool session stop
  wait_state saved 40
}
switch_on() { tool settings local-cleanup on; sleep 0.6; }
leave() { tool session dismiss; sleep 1.5; clear_documents; }

# F2 num app à parte: o Claude falso só existe com a variável na abertura.
claude_organizes() {
  launch ok ok
  tool session install-model; sleep 1.5
  tool settings organize on; sleep 0.6
  switch_on
  dump F2-ajustes
  check "com o Claude ligado, o interruptor da limpeza fica desligado e explicado" F2-ajustes \
    "not d['settings']['model']['canUseLocalCleanup'] and d['settings']['model']['localCleanupDetail']=='Com o Claude organizando, a limpeza já vem dele.'"
  record
  wait_until "d['organization']['status']=='organized'" 40
  dump F2-organizada
  check "o Claude organiza e a limpeza no Mac não roda" F2-organizada \
    "d['cleanup']['status']=='off' and d['cleanup']['fake']['calls']==0"
  tool settings organize off; sleep 0.6
  leave
  quit_app
}

main() {
  echo "Cópia isolada do Timbro com --fake-session e o modelo falso da limpeza, macOS $(sw_vers -productVersion)"
  echo

  launch slow
  tool session install-model; sleep 1.5
  switch_on
  dump 0-ligada
  check "a opção vem desligada e, ligada, fica guardada" 0-ligada \
    "d['settings']['model']['localCleanup'] and d['settings']['model']['canUseLocalCleanup'] and d['settings']['stored']['localCleanup']"
  tool settings offscreen organizacao; sleep 1.2
  a11y
  check_file "o VoiceOver lê o interruptor pelo nome, ligado e com a explicação" "toggle 1 True"
  tool settings close; sleep 0.6

  echo "== A · salva e limpa =="
  record
  wait_until "d['cleanup']['status']=='cleaning' and d['cleanup']['fake']['answered']>=2" 20
  sleep 0.5
  dump A1-limpando
  a11y
  check_file "o VoiceOver lê o andamento no painel, e nenhum controle fica sem nome" \
    "tree_has controls \"str(n.get('value','')).startswith('Limpando no Mac…')\" && python3 '$here/../19/arvore.py' unlabeled '$work/arvore.json' controls"
  folder="$(session_folder)"
  first="$(markdown)"
  cp "$first" "$out/A1-transcricao.md"
  check "o painel diz que está limpando no Mac" A1-limpando \
    "d['cleanup']['note'].startswith('Limpando no Mac…') and d['voices']['savedNote'].startswith('Limpando no Mac…') and d['controls']['screen']=='saved'"
  check_file "enquanto o modelo trabalha, o arquivo é o da transcrição" \
    "grep -q 'Bom dia, hum,' '$first' && ! grep -q '^limpo:' '$first'"
  check_file "a pasta da sessão guarda a limpeza pendente, fala por fala" \
    "[[ \$(record_stage '$folder') == pending && \$(record_count '$folder') == 2 ]]"
  tool session cleanup-ok
  wait_cleanup cleaned 40
  dump A2-limpa
  cp "$first" "$out/A2-limpa.md"
  check "o painel diz que limpou, na versão 2" A2-limpa \
    "d['session']['savedVersion']==2 and d['voices']['savedNote']=='Limpa no Mac.' and d['cleanup']['fake']['calls']==4"
  check_file "o mesmo arquivo foi trocado, sem cópia" "[[ \$(markdown_count) == 1 && '$(markdown)' == '$first' ]]"
  check_file "o front matter marca limpo: true e versao: 2" \
    "grep -q '^limpo: true' '$first' && grep -q '^versao: 2' '$first'"
  check_file "sem hesitações no texto, e o resto das falas intacto" \
    "! grep -Eqi '\\bhum\\b|\\bahn\\b' '$first' && grep -q 'Preciso falar sobre o orçamento de dezembro\\.' '$first'"
  check_file "cada fala segue com o mesmo horário e o mesmo nome" \
    "[[ \"\$(grep -o '^\\*\\*[0-9:]\\{8\\} · [^*]*\\*\\*' '$first')\" == \"\$(grep -o '^\\*\\*[0-9:]\\{8\\} · [^*]*\\*\\*' '$out/A1-transcricao.md')\" ]]"
  check_file "o documento guarda o texto reconhecido e o limpo" \
    "grep -q 'Bom dia, hum, vamos' '$folder/documento.json' && grep -q '\"cleanedText\"' '$folder/documento.json'"

  echo
  echo "== B · salvar a revisão leva o texto limpo =="
  before="$(calls)"
  tool session review; sleep 0.8
  tool session review-select:participante-1; sleep 0.3
  tool session "review-name:Ana Souza"; sleep 0.3
  tool session review-confirm; sleep 0.3
  tool session review-save
  wait_until "d['session']['state']=='saved' and not d['review']['open']" 40
  dump B1-revisada
  cp "$(markdown)" "$out/B1-revisada.md"
  after="$(calls)"
  check_file "a revisão não pede nada de novo ao modelo" "[[ $after == $before ]]"
  check_file "o arquivo revisado segue limpo, com o nome confirmado" \
    "[[ \$(markdown_count) == 1 ]] && grep -q '^limpo: true' '$(markdown)' && grep -q '^revisado: true' '$(markdown)' && grep -q '· Ana Souza\\*\\*' '$(markdown)' && ! grep -qi '\\bhum\\b' '$(markdown)'"
  leave
  check_file "fechada, sem Manter áudio, a pasta da sessão é apagada" "[[ ! -e '$folder' ]]"

  echo
  echo "== L · transcrever de novo limpa o texto novo =="
  record
  wait_cleanup cleaned 40
  folder="$(session_folder)"
  before="$(calls)"
  tool session retranscribe:apple
  wait_until "d['session']['state']=='saved' and d['session']['savedVersion']==4 and d['cleanup']['status']=='cleaned'" 60
  dump L1-retranscrita
  cp "$(markdown)" "$out/L1-retranscrita.md"
  after="$(calls)"
  check "o painel diz que transcreveu de novo e limpou, na versão 4" L1-retranscrita \
    "d['session']['savedVersion']==4 and d['voices']['savedNote']=='Limpa no Mac.\nTranscrito de novo com a Apple.'"
  check_file "o texto novo passou pelo modelo outra vez" "[[ $after == \$((before + 4)) ]]"
  check_file "o mesmo arquivo, limpo e sem hesitações" \
    "[[ \$(markdown_count) == 1 ]] && grep -q '^limpo: true' '$(markdown)' && grep -q '^versao: 4' '$(markdown)' && ! grep -Eqi '\\bhum\\b|\\bahn\\b' '$(markdown)'"
  leave

  echo
  echo "== C · o que o modelo inventa é recusado =="
  tool session cleanup-bad; sleep 0.5
  record
  wait_until "d['cleanup']['status'] in ('unchanged','cleaned','failed')" 40
  dump C1-recusada
  check "a conferência recusa tudo, e o painel diz que nada mudou" C1-recusada \
    "d['cleanup']['status']=='unchanged' and d['voices']['savedNote']=='Nada mudou na limpeza: a transcrição ficou como foi reconhecida.'"
  check_file "o arquivo continua o da transcrição, sem o que foi inventado" \
    "grep -q 'Bom dia, hum,' '$(markdown)' && ! grep -q 'inventado' '$(markdown)' && ! grep -q '^limpo:' '$(markdown)'"
  leave

  echo
  echo "== D · o modelo que falha =="
  tool session cleanup-fail; sleep 0.5
  record
  wait_cleanup failed 40
  sleep 0.5
  dump D1-falhou
  check "a falha tem nome, e a transcrição está salva" D1-falhou \
    "d['cleanup']['failure']=='modelo falhou' and d['voices']['savedNote']=='Não limpei no Mac: o modelo da Apple falhou. A transcrição está salva.'"
  check "o painel continua aberto sozinho, sem tomar o teclado e sem botão novo" D1-falhou \
    "d['controls']['screen']=='saved' and not d['controls']['isKeyWindow'] and not d['controls']['canRetryOrganization']"
  check_file "o .md segue sendo o da transcrição" "grep -q 'Bom dia, hum,' '$(markdown)' && ! grep -q '^limpo:' '$(markdown)'"
  leave

  echo
  echo "== E · sem o Apple Intelligence =="
  tool session cleanup-unavailable; sleep 0.5
  tool settings tab organizacao; sleep 0.8
  tool settings cleanup-refresh; sleep 0.8
  dump E1-indisponivel
  check "o interruptor fica desligado e explicado" E1-indisponivel \
    "not d['settings']['model']['canUseLocalCleanup'] and not d['settings']['model']['showsLocalCleanup'] and 'Apple Intelligence' in d['settings']['model']['localCleanupDetail']"
  echo "     detalhe: $(field E1-indisponivel "d['settings']['model']['localCleanupDetail']")"
  tool settings offscreen organizacao; sleep 1.2
  a11y
  check_file "o VoiceOver lê o interruptor desligado, com o motivo" "toggle 0 False"
  tool settings close; sleep 0.6
  record
  wait_cleanup failed 40
  dump E2-aviso
  check "uma limpeza pedida ao gravar diz o motivo, sem chamar o modelo" E2-aviso \
    "d['voices']['savedNote']=='Não limpei no Mac: o Apple Intelligence está desligado. A transcrição está salva.'"
  leave
  tool session cleanup-ok; sleep 0.5
  tool settings cleanup-refresh; sleep 0.8
  dump E3-volta
  check "com o modelo de volta, a opção volta ligada" E3-volta "d['settings']['model']['showsLocalCleanup']"

  echo
  echo "== F · desligada, nada é limpo =="
  tool settings local-cleanup off; sleep 0.6
  before="$(calls)"
  record
  sleep 2
  dump F1-desligada
  after="$(calls)"
  check "desligada, o painel não fala de limpeza" F1-desligada \
    "d['cleanup']['status']=='off' and 'Limp' not in (d['voices']['savedNote'] or '')"
  check_file "nenhuma chamada a mais, e o .md é o da transcrição" "[[ $after == $before ]] && ! grep -q '^limpo:' '$(markdown)'"
  leave
  quit_app

  echo
  echo "== F2 · com o Claude organizando, a limpeza não roda =="
  claude_organizes

  echo
  echo "== G · vale o que estava ligado no começo da gravação =="
  launch ok
  tool session install-model; sleep 1.5
  switch_on
  tool session start
  wait_state recording 20
  tool settings local-cleanup off; sleep 0.8
  tool session stop
  wait_state saved 40
  wait_cleanup cleaned 40
  dump G1-ligada-no-comeco
  check "desligada durante a gravação, ela ainda é limpa" G1-ligada-no-comeco "d['cleanup']['status']=='cleaned'"
  leave
  tool session start
  wait_state recording 20
  switch_on
  tool session stop
  wait_state saved 40
  sleep 2
  dump G2-desligada-no-comeco
  check "ligada durante a gravação, só vale para a próxima" G2-desligada-no-comeco "d['cleanup']['status']=='off'"
  leave
  quit_app

  echo
  echo "== H · gravar outra reunião segura a limpeza da anterior =="
  launch slow
  tool session install-model; sleep 1.5
  switch_on
  record
  wait_until "d['cleanup']['status']=='cleaning' and d['cleanup']['fake']['answered']>=2" 20
  old="$(session_folder)"
  oldfile="$(markdown)"
  tool session start
  wait_state recording 20
  tool session cleanup-ok
  before="$(calls)"
  sleep 2
  dump H1-gravando
  after="$(calls)"
  check_file "gravando, nenhum pedido novo vai ao modelo" "[[ $after == $before ]]"
  check_file "e a anterior segue pendente" "[[ \$(record_stage '$old') == pending ]]"
  tool session stop
  wait_state saved 40
  wait_file "grep -q '^limpo: true' '$oldfile'" 30
  wait_cleanup cleaned 40
  wait_until "'anterior' in d['voices']['savedNote']" 20
  dump H2-as-duas
  check "as duas saem limpas, e o painel conta a anterior" H2-as-duas \
    "d['voices']['savedNote']=='Limpa no Mac.\nA reunião anterior foi limpa no Mac.'"
  check_file "a pasta da sessão fechada sai conforme a retenção" "[[ ! -e '$old' ]]"
  leave
  quit_app

  echo
  echo "== I · kill -9 no meio da limpeza =="
  launch slow
  tool session install-model; sleep 1.5
  switch_on
  record
  wait_until "d['cleanup']['status']=='cleaning' and d['cleanup']['fake']['answered']>=2" 20
  sleep 0.5
  folder="$(session_folder)"
  first="$(markdown)"
  cp "$first" "$work/I-antes.md"
  kill -9 "$pid"; wait "$pid" 2>/dev/null; pid=""
  check_file "depois do kill -9, o .md da transcrição está inteiro" "cmp -s '$first' '$work/I-antes.md'"
  check_file "e a limpeza continua pendente, com as duas falas prontas" \
    "[[ \$(record_stage '$folder') == pending && \$(record_count '$folder') == 2 ]]"
  launch ok
  wait_file "grep -q '^limpo: true' '$first'" 30
  dump I1-reaberto
  cp "$first" "$out/I1-limpa-depois-de-fechar.md"
  check "ao reabrir, a limpeza continua só do que faltava" I1-reaberto "d['cleanup']['fake']['calls']==2"
  check_file "no mesmo arquivo, sem hesitações, e a pasta segue guardada (nunca foi fechada)" \
    "[[ \$(markdown_count) == 1 ]] && ! grep -Eqi '\\bhum\\b|\\bahn\\b' '$first' && [[ -f '$folder/documento.json' ]]"
  clear_documents
  quit_app

  echo
  echo "== K · Configurações e painel desenhados pelo app =="
  mkdir -p "$out/telas"
  TIMBRO_FAKE_FOLDER="$work/desenho" TIMBRO_BRIDGE_SOCKET="$work/desenho.sock" \
    "$app" --fake-session --preferences-suite "$suite.desenho" --render-settings "$work/ajustes" 2 >/dev/null 2>&1
  TIMBRO_FAKE_FOLDER="$work/desenho2" TIMBRO_BRIDGE_SOCKET="$work/desenho2.sock" \
    "$app" --fake-session --preferences-suite "$suite.desenho" --render-states "$work/painel" 2 >/dev/null 2>&1
  defaults delete "$suite.desenho" 2>/dev/null || true
  for theme in claro escuro; do
    mkdir -p "$out/telas/$theme"
    cp "$work/ajustes/$theme"/04-*.png "$work/ajustes/$theme"/04[jk]-*.png "$out/telas/$theme/" 2>/dev/null
  done
  cp "$work"/painel/26*.png "$out/telas/" 2>/dev/null
  check_file "Organização com a limpeza, ligada e indisponível, em claro e escuro" \
    "[[ -f '$out/telas/claro/04j-organizacao-limpeza-ligada.png' && -f '$out/telas/escuro/04k-organizacao-limpeza-indisponivel.png' ]]"
  check_file "o painel limpando, limpo, sem mudança e sem limpar" \
    "[[ \$(ls '$out'/telas/26*.png | wc -l | tr -d ' ') == 4 ]]"

  echo
  echo "== J · os logs não levam o texto =="
  sleep 2
  # Pelo PID: o log unificado dá à cópia o nome do binário de origem.
  local ids
  ids="$(printf ' OR processID == %s' "${pids[@]}")"
  /usr/bin/log show --last 20m --info --debug --style compact \
    --predicate "subsystem == \"com.kauanbarateli.timbro\" AND (${ids# OR })" > "$work/log.txt" 2>/dev/null
  grep -i 'limpeza' "$work/log.txt" | sed -E 's/^[0-9-]+ [0-9:.]+ +[A-Za-z]+ +[A-Za-z0-9]+\[[0-9a-f:]+\] //' \
    | sort | uniq -c > "$out/log-limpeza.txt"
  check_file "o log do app tem as linhas da limpeza" "[[ -s '$out/log-limpeza.txt' ]]"
  check_file "e nenhuma leva fala, nome ou título da reunião" \
    "! grep -Eqi 'orçamento|bom dia|Ana Souza|Reunião de [0-9]' '$work/log.txt'"
  cat "$out/log-limpeza.txt"

  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main > "$out/resultado.txt" 2>&1
status=$?

# Os estados vão para a evidência só com o que o ticket 42 usa: o resto do despejo leva o nome do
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
        "controls": {
            k: d["controls"].get(k)
            for k in ("isOpen", "isKeyWindow", "screen", "title", "canReview", "canRetryOrganization")
        },
        "savedNote": d["voices"]["savedNote"],
        "cleanup": d["cleanup"],
        "settings": {
            "localCleanup": d["settings"]["stored"]["localCleanup"],
            "showsLocalCleanup": d["settings"]["model"]["showsLocalCleanup"],
            "localCleanupDetail": d["settings"]["model"]["localCleanupDetail"],
            "cleanupAvailability": d["settings"]["model"]["cleanupAvailability"],
        },
    }
    text = json.dumps(keep, ensure_ascii=False, indent=2, sort_keys=True)
    text = text.replace(work, "<tmp>").replace(home, "~")
    open(os.path.join(target, name), "w").write(text + "\n")
PY
cat "$out/resultado.txt"
exit "$status"
