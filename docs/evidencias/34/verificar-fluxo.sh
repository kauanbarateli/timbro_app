#!/bin/bash
# Verifica o ticket 34 (transcrição na nuvem, opcional) no app de verdade (build Debug,
# `--fake-session`) com a AssemblyAI falsa (`DebugCloud`, um `URLProtocol` no lugar da rede): sem
# microfone, sem som, sem permissão do macOS, sem rede, sem chave de verdade e sem tocar no Keychain,
# nas preferências, nas pastas ou nas sessões de quem usa a máquina. O resto é o código real:
# `Session`, gravadores, compactação em AAC, cliente HTTP, registro na pasta, exclusão, recuperação,
# exportador, painel e Configurações.
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo
# de depuração): os comandos daqui não chegam ao Timbro de quem usa a máquina, nem os dele chegam à
# cópia. Ela aparece no Dock como **Timbro TESTE**, e os cliques de quem usa o Mac atravessam a
# cópia. Nenhum item do Keychain é lido ou gravado: o cofre do modo falso fica só na memória.
#
#   A  desligado (o padrão): nada vai ao serviço, e o arquivo é o do motor local
#   B  com sinais do Meet: a reunião sai da nuvem, com **Você** no microfone, o nome sugerido na
#      faixa remota, as transcrições apagadas e nada sobrando na pasta
#   C  cada falha (chave recusada, limite, prazo, resposta ruim, sem rede, sem chave): o motor local
#      assume com o aviso e o motivo; com a transcrição ao vivo, é ela a reserva
#   D  `kill -9` com o pedido em andamento: a recuperação consulta o mesmo pedido, sem subir de novo
#   E  `kill -9` e **Descartar**: os pedidos são apagados no serviço
#   F  a exclusão que falha fica anotada e é tentada de novo ao reabrir
#   G  **Transcrever na nuvem** fica congelado na gravação, nos dois sentidos, pelas Configurações
#   H  nem o log, nem o dump-state, nem os arquivos têm a chave ou o texto
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou.
#
#   docs/evidencias/34/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT34"
prefix="timbro.t34vf." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t34-verificacao"
key="chave-de-teste-t34"
pid=""
pids=()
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
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t34vf" \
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

make -C "$root" build >/dev/null || { echo "O build falhou." >&2; exit 1; }
rm -rf "$out"
mkdir -p "$out" "$work/estados"
isolate || { echo "Não consegui montar a cópia isolada do Timbro." >&2; exit 1; }
app="$work/$name.app/Contents/MacOS/$name"
defaults delete "$suite" 2>/dev/null || true

tool() { "$work/gancho" "$@"; }
launch() { # launch <modo da nuvem> [chave, vazia para sem chave]; LIVE=canned liga o ao vivo falso
  local mode="$1" stored="${2-$key}"
  # Sem LIVE, a variável nem existe: vazia, ela já ligaria as vozes ao vivo do modo falso.
  env ${LIVE:+TIMBRO_FAKE_LIVE="$LIVE"} TIMBRO_FAKE_FOLDER="$fake" \
    TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_CLOUD="$mode" \
    TIMBRO_FAKE_CLOUD_KEY="$stored" TIMBRO_CLICK_THROUGH=1 \
    "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  pids+=("$pid")
  sleep 2.5
  tool session diarization-model-present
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
alive() {
  [[ -z "$pid" ]] || kill -0 "$pid" 2>/dev/null && return 0
  echo "  ABORTADO: a cópia de teste foi encerrada por fora (pelo Dock, por exemplo). Rode de novo."
  exit 4
}
dump() { alive; tool dump-state "$work/estados/$1.json"; sleep 0.4; }
field() { python3 -c "import json; d=json.load(open('$work/estados/$1.json')); print($2)"; }
wait_state() { # wait_state <estado> [segundos]
  for _ in $(seq 1 $((${2:-40} * 3))); do
    dump poll
    [[ "$(field poll "d['session']['state']" 2>/dev/null)" == "$1" ]] && return 0
  done
  echo "   (não chegou ao estado $1)"
  return 1
}
check() { # check <descrição> <comando de teste>
  if eval "$2" >/dev/null 2>&1; then echo "  ok      $1"; else echo "  FALHOU  $1"; failures=$((failures + 1)); fi
}
fresh() { # zera a pasta falsa e as preferências entre cenários, com a nuvem como pedida
  rm -rf "${fake:?}"
  defaults delete "$suite" 2>/dev/null || true
  [[ "${1:-on}" == on ]] && defaults write "$suite" processing.cloudTranscription -bool true
}
folder() { ls -dt "$fake"/Sessoes/*/ 2>/dev/null | head -1 | sed 's:/$::'; }
md() { ls -t "$fake"/Documentos/Reuniões/*.md 2>/dev/null | head -1; }
requests="$fake/pedidos-a-nuvem.jsonl"
asked() { # asked <expressão python sobre r, a lista de pedidos>
  python3 -c "
import json, os
r = [json.loads(l) for l in open('$requests')] if os.path.exists('$requests') else []
print($1)"
}
count() { # count <MÉTODO> <prefixo do caminho> [a partir do pedido n]
  asked "sum(1 for x in r[${3:-0}:] if x['method'] == '$1' and x['path'] == '$2' or '$2'.endswith('/') and x['method'] == '$1' and x['path'].startswith('$2'))"
}
kept() { dump kept; field kept "d['cloud']['fake']['kept']"; }
wait_kept() { # wait_kept <n> [segundos]: o serviço falso chega a guardar n transcrições
  for _ in $(seq 1 $((${2:-15} * 2))); do
    [[ "$(kept 2>/dev/null)" == "$1" ]] && return 0
    sleep 0.5
  done
  return 1
}
leftovers() { # o que a nuvem deixou na pasta da sessão e na pasta das sessões
  { ls "$(folder)" 2>/dev/null; ls "$fake/Sessoes" 2>/dev/null; } | grep -E '^envio-|nuvem' | tr '\n' ' '
}
record() { # record <segundos>: grava, para e espera salvar
  tool session start
  wait_state recording 20
  sleep "$1"
  tool session stop
  wait_state saved 60
}
saved_note() { dump note; field note "d['voices']['savedNote']"; }
wait_submits() { # wait_submits <n>
  for _ in $(seq 1 80); do
    [[ "$(count POST /v2/transcript)" -ge "$1" ]] && return 0
    sleep 0.5
  done
  return 1
}

main() {
  echo "Cópia isolada do Timbro com --fake-session e a AssemblyAI falsa, macOS $(sw_vers -productVersion)"
  echo "Carga da máquina:$(uptime | sed 's/.*load averages*:/ /')"
  echo

  echo "== A · desligado por padrão =="
  fresh off
  launch ok
  check "salva" "record 11"
  dump a
  check "a nuvem vem desligada" "[[ \$(field a \"d['cloud']['enabled']\") == False ]]"
  check "nenhum pedido foi ao serviço" "[[ ! -e '$requests' ]]"
  check "o arquivo é o do motor local" "grep -q '· Você\\*\\* Bom dia, vamos começar a reunião.' \"\$(md)\""
  check "sem aviso no painel" "[[ -z \"\$(saved_note)\" || \"\$(saved_note)\" != *nuvem* ]]"
  check "nada da nuvem na pasta" "[[ -z \"\$(leftovers)\" ]]"
  quit_app

  echo
  echo "== B · a reunião sai da nuvem, com os sinais do Meet =="
  fresh on
  launch ok
  tool settings terms $'Marina Albuquerque\nTimbro\nMarkdown'
  tool session start
  wait_state recording 20
  tool session meet-signals
  sleep 43
  tool session stop
  check "salva" "wait_state saved 60"
  dump b
  cp "$(md)" "$out/B-reuniao.md"
  check "o microfone é Você e vem da nuvem" "grep -q '· Você\\*\\* Nuvem: bom dia a todos' \"\$(md)\""
  check "o nome sugerido entra na faixa remota (Bruno Lima)" "grep -q '· Bruno Lima\\*\\* Nuvem:' \"\$(md)\""
  check "as outras vozes são Participante N" "grep -q '· Participante [0-9]\\*\\* Nuvem:' \"\$(md)\""
  check "o motor local não foi usado" "[[ ! -e '$fake/pedidos-ao-motor.jsonl' ]]"
  check "sem aviso da nuvem" "[[ -z \$(field b \"d['cloud']['note']\") ]]"
  check "dois envios e dois pedidos" "[[ \$(count POST /v2/upload) == 2 && \$(count POST /v2/transcript) == 2 ]]"
  check "o microfone vai sem separação de vozes e a remota com ela, em pt" \
    "[[ \$(asked \"sorted(x['speakerLabels'] for x in r if x['method']=='POST' and x['path']=='/v2/transcript')\") == '[False, True]' && \$(asked \"{x['language'] for x in r if 'language' in x}\") == \"{'pt'}\" ]]"
  check "os termos preferidos vão no pedido" \
    "[[ \$(asked \"{x['terms'] for x in r if 'terms' in x}\") == '{3}' ]]"
  check "a chave guardada vai em todos os pedidos, e a região é a UE" \
    "[[ \$(asked \"{(x['usedStoredKey'], x['host']) for x in r}\") == \"{(True, 'api.eu.assemblyai.com')}\" ]]"
  echo "     tamanho dos envios: $(asked "[x['bytes'] for x in r if x['path']=='/v2/upload']") bytes (gravação de ~45 s)"
  check "as duas transcrições são apagadas no serviço" "wait_kept 0 && [[ \$(count DELETE /v2/transcript/) == 2 ]]"
  check "nada da nuvem fica na pasta" "sleep 1; [[ -z \"\$(leftovers)\" ]]"
  asked "'\\n'.join(f\"{x['method']} {x['path']} {x['status']} bytes={x['bytes']}\" for x in r)" >"$out/B-pedidos.txt"
  quit_app

  echo
  echo "== C · cada falha, e o motor local assume =="
  local mode reason
  for pair in "unauthorized|A AssemblyAI recusou a chave." "limit|A AssemblyAI limitou os pedidos." \
    "timeout|O tempo esgotou." "bad|A resposta veio ruim." "offline|Sem conexão com a AssemblyAI." \
    "ok|Falta a chave da AssemblyAI."; do
    mode="${pair%%|*}"
    reason="${pair#*|}"
    fresh on
    if [[ "$reason" == Falta* ]]; then
      launch ok ""
      mode="sem chave"
    else
      launch "$mode"
    fi
    echo "-- $mode"
    check "$mode: salva" "record 9"
    note="$(saved_note)"
    echo "     painel: $note"
    check "$mode: aviso com o motivo" \
      "[[ \"\$note\" == *'A nuvem não respondeu; a transcrição saiu do motor local. $reason'* ]]"
    check "$mode: nenhuma fala se perde: o arquivo é o do motor local" \
      "grep -q 'Bom dia, vamos começar a reunião.' \"\$(md)\" && grep -q 'Preciso falar sobre o orçamento de dezembro.' \"\$(md)\" && ! grep -q 'Nuvem:' \"\$(md)\""
    check "$mode: nada da nuvem fica na pasta" "sleep 1.5; [[ -z \"\$(leftovers | sed 's/nuvem-exclusoes.json//')\" ]]"
    if [[ "$mode" == timeout || "$mode" == bad ]]; then
      check "$mode: o que o serviço aceitou é apagado" "wait_kept 0"
    fi
    quit_app
  done
  echo "-- sem rede, com a transcrição ao vivo"
  fresh on
  LIVE=canned launch offline
  check "salva" "record 13"
  check "a reserva é o que foi ouvido ao vivo" "grep -q 'Trecho ao vivo 1.' \"\$(md)\" && ! grep -q 'Nuvem:' \"\$(md)\""
  check "aviso com o motivo" "[[ \"\$(saved_note)\" == *'Sem conexão com a AssemblyAI.'* ]]"
  quit_app

  echo
  echo "== D · kill -9 com o pedido em andamento =="
  fresh on
  launch slow
  tool session start
  wait_state recording 20
  sleep 9
  tool session stop
  check "os dois pedidos chegam ao serviço" "wait_submits 2"
  sleep 1.5
  dump d
  check "o painel está transcrevendo na nuvem" \
    "[[ \$(field d \"d['session']['state'] + ' ' + d['session']['step']\") == 'processing transcribingInCloud' ]]"
  check "o registro da pasta guarda os dois pedidos" \
    "python3 -c \"import json; t=json.load(open('\$(folder)/transcricao-na-nuvem.json'))['tracks']; assert len([x for x in t.values() if x.get('request')]) == 2\""
  cp "$(folder)/transcricao-na-nuvem.json" "$out/D-registro-antes-da-queda.json"
  echo ">> kill -9 (PID $pid)"
  crash
  before="$(asked 'len(r)')"
  launch ok
  check "ao reabrir, a gravação interrompida é oferecida" "wait_state interrupted 20"
  tool session recover
  check "recuperada" "wait_state saved 60"
  check "nenhum envio nem pedido novo" \
    "[[ \$(count POST /v2/upload $before) == 0 && \$(count POST /v2/transcript $before) == 0 ]]"
  check "o arquivo veio da nuvem" "grep -q 'Nuvem: preciso falar' \"\$(md)\""
  check "os dois pedidos antigos são apagados" "wait_kept 0 && [[ \$(count DELETE /v2/transcript/ $before) == 2 ]]"
  check "nada da nuvem fica na pasta" "sleep 1; [[ -z \"\$(leftovers)\" ]]"
  asked "'\\n'.join(f\"{x['method']} {x['path']} {x['status']}\" for x in r[$before:])" >"$out/D-pedidos-depois-da-queda.txt"
  quit_app

  echo
  echo "== E · kill -9 e Descartar =="
  fresh on
  launch slow
  tool session start
  wait_state recording 20
  sleep 9
  tool session stop
  check "os dois pedidos chegam ao serviço" "wait_submits 2"
  sleep 1
  crash
  launch ok
  check "ao reabrir, a gravação interrompida é oferecida" "wait_state interrupted 20"
  sleep 1.5
  check "enquanto a pessoa não decide, nada é apagado" "[[ \$(count DELETE /v2/transcript/) == 0 ]]"
  tool session discard
  check "os dois pedidos são apagados no serviço" "wait_kept 0"
  check "a pasta e a nota somem" "sleep 1; [[ -z \"\$(folder)\" && ! -e '$fake/Sessoes/nuvem-exclusoes.json' ]]"
  quit_app

  echo
  echo "== F · a exclusão que falha é tentada de novo =="
  fresh on
  launch slow
  tool session start
  wait_state recording 20
  sleep 9
  tool session stop
  check "os dois pedidos chegam ao serviço" "wait_submits 2"
  sleep 1
  crash
  launch offline
  check "ao reabrir, a gravação interrompida é oferecida" "wait_state interrupted 20"
  tool session recover
  check "sem rede, sai do motor local" "wait_state saved 60 && grep -q 'Preciso falar sobre o orçamento' \"\$(md)\""
  sleep 2
  check "os pedidos que não deu para apagar ficam anotados" \
    "python3 -c \"import json; e=json.load(open('$fake/Sessoes/nuvem-exclusoes.json')); assert len(e) == 2 and all(x['isDone'] for x in e)\""
  cp "$fake/Sessoes/nuvem-exclusoes.json" "$out/F-exclusoes-pendentes.json"
  quit_app
  before="$(asked 'len(r)')"
  launch ok
  check "ao reabrir com rede, são apagados" "wait_kept 0 && [[ \$(count DELETE /v2/transcript/ $before) == 2 ]]"
  check "a nota some" "sleep 1; [[ ! -e '$fake/Sessoes/nuvem-exclusoes.json' ]]"
  quit_app

  echo
  echo "== G · Transcrever na nuvem fica congelado na gravação =="
  fresh on
  launch ok
  tool session start
  wait_state recording 20
  tool settings cloud off
  sleep 9
  tool session stop
  check "ligada ao iniciar e desligada no meio: sai da nuvem" "wait_state saved 60 && grep -q 'Nuvem:' \"\$(md)\""
  dump g1
  check "a escolha nova vale para a próxima" "[[ \$(field g1 \"d['cloud']['enabled']\") == False ]]"
  before="$(asked 'len(r)')"
  tool session new-recording
  sleep 1
  tool session start
  wait_state recording 20
  tool settings cloud on
  tool settings cloud confirm
  sleep 9
  tool session stop
  check "desligada ao iniciar e ligada no meio: sai do motor local" \
    "wait_state saved 60 && ! grep -q 'Nuvem:' \"\$(md)\""
  check "nada foi ao serviço na segunda" "[[ \$(count POST /v2/upload $before) == 0 ]]"
  quit_app

  echo
  echo "== H · nem o log, nem o dump-state, nem os arquivos levam a chave ou o texto =="
  sleep 2
  # Pelo PID: o log unificado dá à cópia o nome do binário de origem.
  local ids
  ids="$(printf ' OR processID == %s' "${pids[@]}")"
  /usr/bin/log show --last 30m --info --debug --style compact \
    --predicate "subsystem == \"com.kauanbarateli.timbro\" AND (${ids# OR })" >"$work/log.txt" 2>/dev/null
  grep -E 'Nuvem' "$work/log.txt" \
    | sed -E 's/^[0-9-]+ [0-9:.]+ +[A-Za-z]+ +[A-Za-z0-9]+\[[0-9a-f:]+\] //' | sed -E 's/[0-9]+([.,][0-9]+)? (s|KB)/N \2/g' \
    | sort | uniq -c >"$out/log-nuvem.txt"
  cat "$out/log-nuvem.txt"
  check "o log registra a nuvem" "grep -q 'Nuvem' '$out/log-nuvem.txt'"
  check "nenhuma linha leva a chave" "! grep -q '$key' '$work/log.txt'"
  check "nenhuma linha leva o texto das falas" "! grep -Eq 'Nuvem: (bom|preciso|vou|Bom)|orçamento|Bruno Lima' '$work/log.txt'"
  check "nenhum dump-state leva a chave" "! grep -rq '$key' '$work/estados'"
  check "nenhum arquivo nem preferência leva a chave" \
    "! grep -rq '$key' '$fake' && ! defaults read '$suite' 2>/dev/null | grep -q '$key'"
  dump_example="$(ls -t "$work"/estados/*.json | head -1)"
  python3 -c "import json; print(json.dumps(json.load(open('$work/estados/b.json'))['cloud'], indent=2, ensure_ascii=False, sort_keys=True))" >"$out/B-dump-state-nuvem.json"

  echo
  echo "falhas: $failures"
  return "$failures"
}

# Sem `| tee`: o `pid` do que está aberto precisa ficar neste shell, para o `cleanup` encerrá-lo.
main >"$out/resultado.txt" 2>&1
status=$?
sed -i '' -e "s#$work#<tmp>#g" -e "s#$HOME#~#g" "$out"/*.txt "$out"/*.json "$out"/*.md 2>/dev/null || true
cat "$out/resultado.txt"
exit "$status"
