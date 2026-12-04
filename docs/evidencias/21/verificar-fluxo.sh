#!/bin/bash
# Verifica o ticket 21 (modo API) no app de verdade (build Debug, `--fake-session`), com a Messages
# API falsa (`TIMBRO_FAKE_API`) e uma chave de teste inventada na hora: nenhum pedido sai do Mac,
# nada vai ao Keychain, sem microfone, sem som, sem permissão do macOS e sem tocar nas preferências
# nem nas pastas de quem usa a máquina. As falas e as vozes vêm do modo falso (a reunião inventada
# de `DebugMeetScript`); o resto é o código real: Configurações › Organização, `APIAccessModel`,
# `AnthropicAPI` (pedido, streaming, erros e novas tentativas), `Session`, fila da organização,
# `MeetingOrganizer`, conferência da resposta, exportador, `organizacao.json`, painel e revisão.
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo
# de depuração, do mesmo tamanho): as notificações de depuração chegam a todo build Debug aberto, e
# assim os comandos daqui não chegam ao Timbro de quem usa a máquina, nem os dele chegam à cópia.
#
#   A  Configurações › Organização: a escolha do provedor, a chave (só `hasKey`), **Testar conexão**,
#      URL recusada, chave colada no campo errado e os botões acionados como o VoiceOver aciona
#   B  salva → organiza pela API: a transcrição fica enquanto a API responde e depois é trocada pela
#      versão organizada, no mesmo arquivo
#   C  salvar a revisão de falantes organiza de novo
#   D  cada falha: chave recusada, limite de gasto, servidor ocupado (com as duas novas
#      tentativas), tempo esgotado, sem rede, resposta cortada e sem chave; **Tentar de novo**
#   E  o painel fechado no meio: o aviso, **Tentar de novo** e **Entendi** (nada mais sai)
#   F  `kill -9` no meio da organização: o arquivo fica inteiro e a organização é refeita ao reabrir
#   G  o interruptor desligado e a volta para o Claude Code: nenhum pedido à API
#   H  o painel e Configurações desenhados pelo próprio app, em PNG
#   I  a chave não aparece em estado, preferências, pasta de trabalho, evidência nem log, e o log
#      não leva o texto da reunião
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou. A cópia aparece no Dock como **Timbro TESTE**: encerrá-la aborta tudo.
#
#   docs/evidencias/21/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
screens="$here/telas"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT21"
prefix="timbro.t21vf." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t21-verificacao"
pid=""
pids=() # todos os que este roteiro abriu, para achar as linhas deles no log
failures=0
fake="$work/falso"
# Chave inventada, nova a cada execução: serve para procurar, depois, onde ela não pode estar.
testkey="sk-ant-api03-ROTEIRO-$(uuidgen | tr -d '-')"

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
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t21vf" \
    "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleName -string "Timbro TESTE" "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleDisplayName -string "Timbro TESTE" "$copy/Contents/Info.plist" || return 1
  swap_prefix "$copy/Contents/MacOS/$name" "$copy/Contents/MacOS/$name" || return 1
  codesign --force --sign - "$copy" >/dev/null 2>&1 || return 1
  swap_prefix "$here/../01/timbro-debug.swift" "$work/gancho.swift" || return 1
  swiftc "$work/gancho.swift" -o "$work/gancho" 2>/dev/null
}

[[ -x "$built/Contents/MacOS/Timbro" ]] || make -C "$root" build >/dev/null
rm -rf "$out" "$screens"
mkdir -p "$out/janela" "$work/estados"
isolate || { echo "Não consegui montar a cópia isolada do Timbro." >&2; exit 1; }
app="$work/$name.app/Contents/MacOS/$name"
defaults delete "$suite" 2>/dev/null || true
# A organização vem desligada (ticket 25): este roteiro a liga no conjunto de teste.
defaults write "$suite" files.organizeWithClaude -bool true

tool() { "$work/gancho" "$@"; }
launch() { # launch <modo da API falsa> [chave que já está no cofre]
  TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_CLICK_THROUGH=1 \
    TIMBRO_FAKE_API="$1" TIMBRO_FAKE_API_KEY="${2:-}" \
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
buttons() { a11y && python3 "$arvore" controls "$work/arvore.json" "${1:-controls}"; }
has_button() { buttons | grep -qx "Button: $1"; }
press() { tool a11y press "${2:-controls}:$1"; sleep 0.6; } # aciona o botão, como o VoiceOver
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
wait_test() { wait_until "d['settings']['api']['test']=='$1'" "${2:-30}"; }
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
calls() { dump calls; field calls "d['organization']['api']['calls']"; }
record() { # uma gravação curta, até o arquivo salvo
  tool session start
  wait_state recording 20
  sleep 2
  tool session stop
  wait_state saved 40
}
window_png() { tool settings snapshot-tall "$out/janela/$1.png"; sleep 0.8; }

configuracoes() {
  echo "== A · Configurações › Organização =="
  tool settings tab organizacao; sleep 1
  dump A1-inicio
  check "o padrão é o Claude Code do Mac, sem chave guardada, e o cofre é só em memória" A1-inicio \
    "d['settings']['stored']['organizationProvider']=='claude-code' and not d['settings']['api']['hasKey'] and d['settings']['api']['vault']=='memória'"
  check_file "os dois provedores estão na árvore que o VoiceOver lê" \
    "buttons settings | grep -q 'Claude Code do Mac' && buttons settings | grep -q 'Chave da API da Anthropic'"
  press "Chave da API da Anthropic" settings
  dump A2-api
  check "o botão da API escolhe a API, guarda a escolha e diz o que sai" A2-api \
    "d['settings']['stored']['organizationProvider']=='api' and 'à API da Anthropic' in d['settings']['model']['organizationDetail'] and 'O áudio não sai do Mac' in d['settings']['model']['organizationDetail']"
  check "com os padrões: Claude Opus 5.5 na API da Anthropic" A2-api \
    "d['settings']['api']['model']=='claude-opus-5-5' and d['settings']['api']['baseURL']=='https://api.anthropic.com' and d['settings']['stored']['apiModel']=='' and d['settings']['stored']['apiBaseURL']==''"
  window_png 1-api-sem-chave
  tool settings api-test
  wait_test api.missingKey
  dump A3-sem-chave
  check "Testar conexão sem chave diz o motivo, e nada sai" A3-sem-chave \
    "d['settings']['api']['testText']=='Não funcionou: falta a chave da API nas Configurações.' and d['organization']['api']['calls']==0"
  tool settings api-key "$testkey"; sleep 0.8
  dump A4-com-chave
  check "salva, a chave vira só hasKey e Chave guardada no Keychain" A4-com-chave \
    "d['settings']['api']['hasKey'] and d['settings']['api']['keyStatus']=='Chave guardada no Keychain' and d['settings']['api']['keyProblem']=='' and d['settings']['api']['test']=='idle'"
  check_file "a seção mostra Remover chave e Testar conexão" \
    "buttons settings | grep -q 'Remover chave' && buttons settings | grep -q 'Testar conexão'"
  press "Testar conexão" settings
  wait_test succeeded
  dump A5-testada
  check "o botão testa com um texto sintético, na chave guardada, e funciona" A5-testada \
    "d['settings']['api']['testText']=='Conexão funcionando.' and d['organization']['api']['calls']==1 and d['organization']['api']['requests'][0]['isConnectionTest'] and d['organization']['api']['requests'][0]['usedStoredKey']"
  check "o pedido vai a api.anthropic.com, com o Opus 5.5, esforço baixo e o fallback de recusa" A5-testada \
    "(lambda r: r['host']=='api.anthropic.com' and r['path']=='/v1/messages' and r['model']=='claude-opus-5-5' and r['effort']=='low' and r['fallback']=='default')(d['organization']['api']['requests'][0])"
  window_png 2-api-testada
  for pair in unauthorized:api.unauthorized limit:api.spendLimit offline:api.offline; do
    mode="${pair%%:*}"; code="${pair##*:}"
    tool session "api-$mode"; sleep 0.3
    tool settings api-test
    wait_test "$code"
    dump "A-teste-$mode"
    echo "     $mode: $(field "A-teste-$mode" "d['settings']['api']['testText']")"
    check "Testar conexão com $mode diz o motivo" "A-teste-$mode" \
      "d['settings']['api']['testText'].startswith('Não funcionou: ')"
  done
  tool session api-ok; sleep 0.3
  before="$(calls)"
  tool settings api-url "http://ia.empresa-inventada.com.br"; sleep 0.6
  dump A6-url-sem-https
  check "uma URL sem https fora deste Mac é avisada na hora" A6-url-sem-https \
    "d['settings']['api']['urlWarning']!='' and d['settings']['api']['test']=='idle'"
  tool settings api-test
  wait_test api.invalidURL
  dump A7-url-recusada
  check "e a chave não vai para ela" A7-url-recusada "d['organization']['api']['calls']==$before"
  press "Opções avançadas" settings
  check_file "Opções avançadas abre o campo URL" "buttons settings | grep -qx 'TextField: URL'"
  window_png 3-api-url-recusada
  tool settings api-url "https://ia.empresa-inventada.com.br"; sleep 0.4
  tool settings api-test
  wait_test succeeded
  dump A8-outra-url
  check "outra URL https recebe o pedido, sem o fallback que só a Anthropic tem" A8-outra-url \
    "(lambda r: r['host']=='ia.empresa-inventada.com.br' and r['fallback']=='')(d['organization']['api']['requests'][-1])"
  tool settings api-url ""; sleep 0.4
  tool settings api-model "$testkey"; sleep 0.6
  dump A9-chave-no-lugar-errado
  check "uma chave colada no campo Modelo é avisada e não é guardada" A9-chave-no-lugar-errado \
    "d['settings']['api']['fieldWarning']!='' and d['settings']['stored']['apiModel']=='' and d['settings']['api']['model']=='claude-opus-5-5'"
  check_file "nem nas preferências em disco" "! defaults export '$suite' - | grep -q 'sk-ant'"
  tool settings api-model ""; sleep 0.4
  a11y
  check_file "nenhum controle da janela fica sem nome para o VoiceOver" \
    "python3 '$arvore' unlabeled '$work/arvore.json' settings"
  buttons settings | sed 's/^/     /'
}

organiza() {
  echo
  echo "== B · salva e organiza pela API =="
  tool session api-slow; sleep 0.5
  before="$(calls)"
  tool session start
  wait_state recording 20
  tool session meet-signals
  wait_until "d['bridge']['fakeSignals']['sent']==d['bridge']['fakeSignals']['scheduled']>0" 40
  sleep 1
  tool session stop
  wait_state saved 40
  wait_org organizing
  dump B1-organizando
  folder="$(session_folder)"
  first="$(markdown)"
  cp "$first" "$out/B1-transcricao.md"
  check "o painel diz que está organizando" B1-organizando \
    "d['organization']['status']=='organizing' and 'Organizando com o Claude…' in d['voices']['savedNote'] and d['controls']['screen']=='saved'"
  check_file "enquanto a API não responde, o arquivo é o da transcrição" \
    "grep -q '^## Transcrição' '$first' && ! grep -q '^organizado:' '$first'"
  check_file "a pasta da sessão guarda a organização pendente" "[[ \$(record_stage '$folder') == pending ]]"
  tool session api-ok
  wait_org organized 40
  dump B2-organizada
  cp "$first" "$out/B2-organizada.md"
  check "o painel diz que o Claude organizou, na versão 2" B2-organizada \
    "d['session']['savedVersion']==2 and d['voices']['savedNote'].startswith('Organizada pelo Claude.')"
  check "um pedido só, com a reunião, na chave guardada, esforço médio" B2-organizada \
    "d['organization']['api']['calls']==$before+1 and (lambda r: not r['isConnectionTest'] and r['usedStoredKey'] and r['effort']=='medium' and r['characters']>200 and r['model']=='claude-opus-5-5')(d['organization']['api']['requests'][-1])"
  check "o Claude Code não foi chamado" B2-organizada "d['organization']['claude']['mode']=='off'"
  check_file "o mesmo arquivo foi trocado, sem cópia" "[[ \$(markdown_count) == 1 && '$(markdown)' == '$first' ]]"
  check_file "o front matter é do app, com organizado: true e versao: 2" \
    "grep -q '^organizado: true' '$first' && grep -q '^versao: 2' '$first' && grep -q '^falantes: \\[Você, Participante 1, Bruno Lima, Participante 3\\]' '$first'"
  check_file "resumo, decisões, tarefas, transcrição e assuntos" \
    "grep -q '^## Resumo' '$first' && grep -q '^## Decisões' '$first' && grep -q '^## Tarefas' '$first' && grep -q '^## Transcrição' '$first' && grep -q '^### ' '$first'"

  echo
  echo "== C · salvar a revisão organiza de novo =="
  before="$(calls)"
  tool session review; sleep 0.8
  tool session review-select:participante-1; sleep 0.3
  tool session "review-name:Ana Souza"; sleep 0.3
  tool session review-confirm; sleep 0.3
  tool session review-save
  wait_until "d['session']['state']=='saved' and d['organization']['status']=='organized' and not d['review']['open']" 40
  dump C1-revisada
  cp "$(markdown)" "$out/C1-revisada-e-organizada.md"
  after="$(calls)"
  check_file "a revisão pediu uma nova organização à API" "[[ $after -gt $before ]]"
  check_file "o arquivo organizado traz o nome confirmado, no mesmo lugar" \
    "[[ \$(markdown_count) == 1 ]] && grep -q '^organizado: true' '$(markdown)' && grep -q '^revisado: true' '$(markdown)' && grep -q '· Ana Souza\\*\\*' '$(markdown)'"
  tool session dismiss; sleep 1.5
  check_file "organizada e fechada, sem Manter áudio, a pasta da sessão é apagada" "[[ ! -e '$folder' ]]"
  clear_documents
}

falhas() {
  echo
  echo "== D · cada jeito de falhar =="
  for triple in unauthorized:api.unauthorized:1 limit:api.spendLimit:1 overloaded:api.overloaded:3 \
    timeout:timedOut:1 offline:api.offline:1 bad:rejected.truncated:1; do
    IFS=: read -r mode code expected <<<"$triple"
    tool session "api-$mode"; sleep 0.3
    before="$(calls)"
    record
    wait_org failed
    sleep 0.5
    dump "D-$mode"
    echo "     $mode: $(field "D-$mode" "d['organization']['note']")"
    check "$mode → $code, com o motivo e Tentar de novo no painel" "D-$mode" \
      "d['organization']['failure']=='$code' and d['controls']['canRetryOrganization'] and 'A transcrição está salva.' in d['voices']['savedNote']"
    check "$mode: $expected pedido(s)" "D-$mode" "d['organization']['api']['calls']==$before+$expected"
    check_file "$mode: o .md segue sendo a transcrição" "[[ \$(markdown_count) == 1 ]] && ! grep -q '^organizado:' '$(markdown)'"
    tool session dismiss; sleep 1.5
    clear_documents
  done

  tool session api-ok; sleep 0.3
  tool settings api-key-remove; sleep 0.6
  before="$(calls)"
  record
  wait_org failed
  sleep 0.5
  dump D-sem-chave
  folder="$(session_folder)"
  echo "     sem chave: $(field D-sem-chave "d['organization']['note']")"
  check "sem chave → api.missingKey, e nenhum pedido sai" D-sem-chave \
    "d['organization']['failure']=='api.missingKey' and d['organization']['api']['calls']==$before and not d['settings']['api']['hasKey']"
  check_file "a falha fica anotada na pasta da sessão" "[[ \$(record_stage '$folder') == failed ]]"
  check_file "o botão Tentar de novo está na árvore que o VoiceOver lê" "has_button 'Tentar de novo'"
  tool settings api-key "$testkey"; sleep 0.6
  press "Tentar de novo"
  wait_org organized 40
  dump D-tentou-com-a-chave
  check "com a chave salva, Tentar de novo no painel organiza" D-tentou-com-a-chave \
    "d['session']['savedVersion']==2 and d['organization']['api']['calls']==$before+1 and d['organization']['api']['requests'][-1]['usedStoredKey'] and not d['controls']['canRetryOrganization']"
  check_file "no mesmo arquivo" "[[ \$(markdown_count) == 1 ]] && grep -q '^organizado: true' '$(markdown)'"
  tool session dismiss; sleep 1.5
  clear_documents
}

aviso() {
  echo
  echo "== E · o painel fechado no meio: o aviso =="
  tool session api-slow; sleep 0.5
  record
  wait_org organizing
  folder="$(session_folder)"
  tool session dismiss; sleep 1.5
  tool session api-unauthorized
  wait_until "d['organization']['problem']!=''" 20
  sleep 0.8
  dump E1-aviso
  check "falhando com o painel fechado, o painel pronto abre sozinho com o aviso, sem tomar o teclado" E1-aviso \
    "d['controls']['screen']=='notice' and d['controls']['title']=='Reunião não organizada' and d['controls']['isOpen'] and not d['controls']['isKeyWindow'] and 'a chave da API foi recusada' in d['organization']['problem']"
  echo "     aviso: $(field E1-aviso "d['organization']['problem']" | sed 's/“.*”/“…”/')"
  check_file "o aviso tem os botões Tentar de novo e Entendi" "has_button 'Tentar de novo' && has_button 'Entendi'"
  tool session api-ok; sleep 0.3
  press "Tentar de novo"
  wait_file "[[ ! -e '$folder' ]]"
  dump E2-resolvido
  check "Tentar de novo no aviso organiza, e o aviso some" E2-resolvido \
    "d['organization']['problem']=='' and not d['controls']['isOpen']"
  check_file "o arquivo é a versão organizada, e a pasta da sessão é apagada" \
    "[[ ! -e '$folder' ]] && grep -q '^organizado: true' '$(markdown)'"
  clear_documents

  tool session api-slow; sleep 0.5
  record
  wait_org organizing
  folder="$(session_folder)"
  tool session dismiss; sleep 1
  tool session api-limit
  wait_until "d['organization']['problem']!=''" 20
  sleep 0.8
  before="$(calls)"
  press "Entendi"
  sleep 2.5
  dump E3-entendi
  check "Entendi tira o aviso e fecha o painel: fica o local, e nada mais sai" E3-entendi \
    "d['organization']['problem']=='' and not d['controls']['isOpen'] and d['organization']['api']['calls']==$before"
  check_file "com a transcrição como ficou, e a pasta da sessão apagada" "[[ ! -e '$folder' ]] && ! grep -q '^organizado:' '$(markdown)'"
  clear_documents
}

queda() {
  echo
  echo "== F · kill -9 no meio da organização =="
  tool session api-slow; sleep 0.5
  record
  wait_org organizing
  folder="$(session_folder)"
  first="$(markdown)"
  cp "$first" "$work/F-antes.md"
  kill -9 "$pid"; wait "$pid" 2>/dev/null; pid=""
  check_file "depois do kill -9, o .md da transcrição está inteiro" "cmp -s '$first' '$work/F-antes.md'"
  check_file "e a organização continua pendente na pasta da sessão" "[[ \$(record_stage '$folder') == pending && -f '$folder/documento.json' ]]"
  check_file "sem a chave na pasta da sessão" "! grep -rq 'sk-ant' '$folder'"
  launch ok "$testkey"
  wait_file "grep -q '^organizado: true' '$first'" 30
  dump F1-reaberto
  check "ao reabrir, a organização é refeita sozinha, pela API" F1-reaberto \
    "d['organization']['api']['calls']>=1 and d['organization']['api']['requests'][-1]['usedStoredKey'] and d['settings']['stored']['organizationProvider']=='api'"
  check_file "no mesmo arquivo, e a pasta da sessão segue guardada (nunca foi fechada)" \
    "[[ \$(markdown_count) == 1 ]] && grep -q '^organizado: true' '$first' && [[ -f '$folder/documento.json' && ! -e '$folder/organizacao.json' ]]"
  clear_documents
}

desligado() {
  echo
  echo "== G · desligado, e a volta para o Claude Code =="
  tool settings organize off; sleep 0.8
  before="$(calls)"
  record
  sleep 2
  dump G1-desligado
  check "desligado, nada vai à API e o painel não fala no Claude" G1-desligado \
    "d['organization']['status']=='off' and d['organization']['api']['calls']==$before and 'Claude' not in (d['voices']['savedNote'] or '')"
  check_file "o .md é o da transcrição" "! grep -q '^organizado:' '$(markdown)'"
  tool session dismiss; sleep 1
  clear_documents
  tool settings organize on; sleep 0.3
  tool settings tab organizacao; sleep 0.8
  press "Claude Code do Mac" settings
  before="$(calls)"
  record
  wait_org failed
  dump G2-claude-code
  check "de volta ao Claude Code, a API não recebe nada" G2-claude-code \
    "d['settings']['stored']['organizationProvider']=='claude-code' and d['organization']['failure']=='claudeNotFound' and d['organization']['api']['calls']==$before"
  tool session dismiss; sleep 1.5
  clear_documents
}

desenhos() {
  echo
  echo "== H · o painel e Configurações desenhados pelo app =="
  TIMBRO_FAKE_FOLDER="$work/desenho" TIMBRO_BRIDGE_SOCKET="$work/desenho.sock" \
    "$app" --fake-session --preferences-suite "$suite" --render-states "$work/painel" 2 >/dev/null 2>&1
  mkdir -p "$out/painel"
  cp "$work"/painel/23d*.png "$work"/painel/24b*.png "$out/painel/" 2>/dev/null
  check_file "o painel salvo e o aviso com uma falha da API" "[[ \$(ls '$out/painel' | wc -l | tr -d ' ') == 2 ]]"
  TIMBRO_FAKE_FOLDER="$work/desenho" TIMBRO_BRIDGE_SOCKET="$work/desenho.sock" \
    "$app" --fake-session --preferences-suite "$suite" --render-settings "$work/telas" 2 >/dev/null 2>&1
  for theme in claro escuro; do
    mkdir -p "$screens/$theme"
    cp "$work/telas/$theme"/04-organizacao.png "$work/telas/$theme"/04[def]-*.png "$screens/$theme/" 2>/dev/null
  done
  check_file "Organização com o Claude Code e as três telas da API, nos dois temas" \
    "[[ \$(find '$screens' -name '*.png' | wc -l | tr -d ' ') == 8 ]]"
  TIMBRO_FAKE_FOLDER="$work/desenho" TIMBRO_BRIDGE_SOCKET="$work/desenho.sock" TIMBRO_INCREASE_CONTRAST=1 \
    "$app" --fake-session --preferences-suite "$suite" --render-settings "$work/contraste" 2 >/dev/null 2>&1
  for theme in claro escuro; do
    mkdir -p "$screens/contraste/$theme"
    cp "$work/contraste/$theme"/04d-*.png "$screens/contraste/$theme/" 2>/dev/null
  done
  check_file "a seção da API com Aumentar Contraste simulado, nos dois temas" \
    "[[ \$(find '$screens/contraste' -name '*.png' | wc -l | tr -d ' ') == 2 ]]"
}

chave_e_logs() {
  echo
  echo "== I · onde a chave e o texto não podem estar =="
  quit_app
  sleep 2
  # Pelo PID: o log unificado dá à cópia o nome do binário de origem.
  local ids
  ids="$(printf ' OR processID == %s' "${pids[@]}")"
  /usr/bin/log show --last 20m --info --debug --style compact \
    --predicate "${ids# OR }" > "$work/log.txt" 2>/dev/null
  grep -E 'com\.kauanbarateli\.timbro' "$work/log.txt" | grep -Ei 'API|organiz' \
    | sed -E 's/^[0-9-]+ [0-9:.]+ +[A-Za-z]+ +[A-Za-z0-9]+\[[0-9a-f:]+\] //' \
    | sort | uniq -c > "$out/log-organizacao.txt"
  check_file "o log do app tem as linhas da API e da organização" "grep -q 'API:' '$out/log-organizacao.txt'"
  check_file "a chave não está em nenhuma linha do log destes processos (nem do sistema)" \
    "[[ -s '$work/log.txt' ]] && ! grep -q 'ROTEIRO' '$work/log.txt' && ! grep -q 'sk-ant' '$work/log.txt'"
  check_file "nem nos estados despejados (todos os $(ls "$work/estados" | wc -l | tr -d ' '))" \
    "! grep -rq 'sk-ant' '$work/estados'"
  check_file "nem nas preferências em disco" "! defaults export '$suite' - | grep -q 'sk-ant'"
  check_file "nem na pasta de trabalho do app (sessões, documentos e arquivos)" \
    "! grep -rq 'sk-ant' '$fake'"
  check_file "nem na evidência que este roteiro grava" "! grep -rq 'ROTEIRO' '$out' '$screens'"
  check_file "o log não leva fala, nome, resumo ou título da reunião" \
    "! grep -E 'com\.kauanbarateli\.timbro' '$work/log.txt' | grep -Eqi 'orçamento|bom dia|Bruno Lima|Ana Souza|Resumo inventado|Decisão de mentira|Reunião de [0-9]'"
  cat "$out/log-organizacao.txt"
}

main() {
  echo "Cópia isolada do Timbro com --fake-session e a Messages API falsa, macOS $(sw_vers -productVersion)"
  echo

  launch ok
  tool session install-model; sleep 1.5
  configuracoes
  organiza
  falhas
  aviso
  queda
  desligado
  quit_app
  desenhos
  chave_e_logs

  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main > "$out/resultado.txt" 2>&1
status=$?

# Os estados vão para a evidência só com o que o ticket 21 usa: o resto do despejo leva o nome do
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
        "organization": d["organization"],
        "settings": {
            "organizationProvider": d["settings"]["model"]["organizationProvider"],
            "organizationDetail": d["settings"]["model"]["organizationDetail"],
            "api": d["settings"]["api"],
            "stored": {
                k: d["settings"]["stored"][k]
                for k in ("organizeWithClaude", "organizationProvider", "apiModel", "apiBaseURL")
            },
        },
    }
    text = json.dumps(keep, ensure_ascii=False, indent=2, sort_keys=True)
    text = text.replace(work, "<tmp>").replace(home, "~")
    open(os.path.join(target, name), "w").write(text + "\n")
PY
cat "$out/resultado.txt"
exit "$status"
