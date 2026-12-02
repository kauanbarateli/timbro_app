#!/bin/bash
# Percorre o fluxo do ticket 08 (recuperação, pasta indisponível, versões e retenção) sem microfone,
# sem áudio do sistema, sem permissão do macOS e sem tocar em Documentos. O app roda com
# `--fake-session` e com `TIMBRO_FAKE_FOLDER`, que fixa a pasta de trabalho entre execuções: é o que
# deixa um Timbro aberto depois de um `kill -9` encontrar a gravação que o anterior deixou. O resto
# é o código real: Session, TrackRecorder (as faixas CAF no disco), manifesto, SessionStore,
# exportador, painel e ícone.
#
# Seis cenários:
#   A  `kill -9` com 65 s de gravação, uma pausa e uma queda do microfone; reabre → painel
#      **Gravação interrompida**; **Processar o que foi gravado** → `.md` com a pausa e a lacuna;
#      fechar apaga a pasta da sessão
#   B  `kill -9` e **Descartar**: a pasta some e nada é exportado
#   C  a pasta de destino some (volume removido): exportPending com o texto guardado;
#      **Escolher outro local** exporta sem transcrever de novo
#   D  exportPending, **Agora não**, o app fecha; ao reabrir com a pasta de volta, o `.md` sai sozinho
#   E  retenção: com o relógio do manifesto atrasado, a sessão de 8 dias é apagada com aviso, a de
#      6 dias é oferecida, e a guardada com **Manter áudio** fica
#   F  **Manter áudio** (TIMBRO_FAKE_KEEP_AUDIO=1): fechar a sessão salva guarda a pasta
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga a pasta temporária que o app usou.
# Se houver outro Timbro aberto, espera (até 30 min) em vez de mandar comandos para ele.
#
#   docs/evidencias/08/verificar-fluxo.sh
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
app="$root/build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro"
out="$here/fluxo-com-falsos"
work="$(mktemp -d)"
fake="$work/fake"
pid=""

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  rm -rf "$work"
}
trap cleanup EXIT

# Um Timbro de verdade aberto também receberia os comandos (as notificações são para todos).
busy() { # só conta o executável do Timbro, não um shell cuja linha de comando cita o caminho
  pgrep -f "Timbro.app/Contents/MacOS/Timbro" | while read -r p; do
    case "$(ps -o comm= -p "$p" 2>/dev/null)" in
      */Timbro.app/Contents/MacOS/Timbro) echo busy ;;
    esac
  done | grep -q busy
}
wait_free() {
  for _ in $(seq 1 360); do busy || return 0; sleep 5; done
  echo "Outro Timbro segue aberto depois de 30 min." >&2
  return 1
}

[[ -x "$app" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out"
swiftc "$here/../01/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null

tool() { "$work/timbro-debug" "$@"; }
launch() { # launch [VAR=valor ...]: abre um Timbro falso na pasta de trabalho fixa
  wait_free
  env TIMBRO_FAKE_FOLDER="$fake" "$@" "$app" --fake-session >/dev/null 2>&1 &
  pid=$!
  sleep 2.5
}
crash() { # kill -9 pelo PID: o app não tem como se despedir
  kill -9 "$pid"
  wait "$pid" 2>/dev/null || true
  pid=""
}
quit() { # encerra com SIGTERM o processo que este script abriu
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
}
dump() { # dump <nome>: grava o estado das janelas em fluxo-com-falsos/<nome>.json
  rm -f "$out/$1.json"
  tool dump-state "$out/$1.json"
  sleep 0.5
}
field() { # field <nome> <expressão python sobre d>
  python3 -c "import json,sys; d=json.load(open('$out/$1.json')); print($2)"
}
summary() { # summary <nome>
  field "$1" "'sessão=%s | tela=%s | pastas=%d%s%s%s' % (d['session']['state'], d['controls']['screen'], len(d['session']['sessionFolders']), (' | aviso=\"%s\"' % d['session']['retentionNotice']) if d['session']['retentionNotice'] else '', (' | painel=\"%s\"' % d['session']['exportPending']['panel']) if d['session']['exportPending'] else '', (' | resumo=\"%s\"' % d['session']['recovery']['message']) if d['session']['recovery'] else '')"
}
wait_for() { # wait_for <estado> [segundos]: espera a sessão chegar ao estado
  local target="$1" limit="${2:-30}" kind=""
  for _ in $(seq 1 $((limit * 4))); do
    dump poll
    kind="$(field poll "d['session']['state']" 2>/dev/null || true)"
    [[ "$kind" == "$target" ]] && { rm -f "$out/poll.json"; return 0; }
  done
  rm -f "$out/poll.json"
  echo "   (o estado $target não chegou em $limit s; parou em '$kind')"
  return 1
}
sessions() { ls "$fake/Sessoes" 2>/dev/null | wc -l | tr -d ' '; }
markdowns() { # markdowns <pasta>: os .md exportados, um por linha
  find "$1" -name '*.md' 2>/dev/null | sort
}
check() { # check <descrição> <comando...>: registra ✔ ou ✘
  local what="$1"; shift
  if "$@"; then echo "   ✔ $what"; else echo "   ✘ $what"; failed=1; fi
}
failed=0
folders_gone() { [[ "$(sessions)" == "0" ]]; }
no_markdown() { [[ -z "$(markdowns "$fake/Documentos")" ]]; }
first_session() { ls -d "$fake/Sessoes"/*/ | head -1 | sed 's:/$::'; }
manifest_state() { python3 -c "import json,sys; print(json.load(open(sys.argv[1] + '/manifesto.json'))['state'])" "$1"; }
backdate() { # backdate <pasta da sessão> <dias> [estado] [id novo]: envelhece o manifesto
  python3 - "$@" <<'PY'
import json, sys, datetime
folder, days = sys.argv[1], float(sys.argv[2])
state = sys.argv[3] if len(sys.argv) > 3 and sys.argv[3] != "-" else None
new_id = sys.argv[4] if len(sys.argv) > 4 else None
path = folder + "/manifesto.json"
m = json.load(open(path))
when = datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=days)
m["updatedAt"] = when.strftime("%Y-%m-%dT%H:%M:%SZ")
if state: m["state"] = state
if new_id: m["id"] = new_id
json.dump(m, open(path, "w"), indent=2, sort_keys=True)
PY
}

{
  echo "Timbro (macOS $(sw_vers -productVersion)) com --fake-session e TIMBRO_FAKE_FOLDER"
  echo "Origem escolhida no modo falso: Firefox"

  echo
  echo "== A · kill -9 com 65 s de gravação, uma pausa e uma queda do microfone =="
  launch
  tool session start; sleep 10
  tool session mic-drop; sleep 4.5      # 3 s sem buffers: lacuna
  tool session mic-sound; sleep 3
  tool session pause; sleep 3
  tool session resume; sleep 2
  sleep 42                              # o manifesto se atualiza a cada 15 s: guarda a lacuna e a duração
  dump 00-gravando;          echo "00 gravando:                 $(summary 00-gravando)"
  cp "$(first_session)/manifesto.json" "$out/A-manifesto-antes-do-kill.json"
  echo "   arquivos da sessão no disco:  $(ls "$(first_session)" | tr '\n' ' ')"
  echo "   estado no manifesto:          $(manifest_state "$(first_session)")"
  echo ">> kill -9 (PID $pid)"
  crash
  echo "   estado no manifesto depois:   $(manifest_state "$(first_session)")  (ninguém gravou o fim)"
  launch
  wait_for interrupted 20
  dump 01-interrompida;      echo "01 reaberto:                $(summary 01-interrompida)"
  check "estado interrupted, painel da gravação interrompida" \
    test "$(field 01-interrompida "d['session']['state'] + '/' + d['controls']['screen']")" = "interrupted/interrupted"
  check "o resumo diz 1 min de áudio" \
    test "$(field 01-interrompida "'1 min de áudio' in d['session']['recovery']['message']")" = "True"
  check "nada foi exportado ainda" no_markdown
  tool session recover
  wait_for saved 60
  dump 02-recuperada;        echo "02 recuperada:              $(summary 02-recuperada)"
  md="$(markdowns "$fake/Documentos" | head -1)"
  cp "$md" "$out/exemplo-recuperada.md"
  cp "$(first_session)/manifesto.json" "$out/exemplo-recuperada-manifesto.json"
  check "o .md tem a lacuna do microfone registrada antes do kill" grep -q "> Lacuna de .*microfone indisponível" "$md"
  check "o .md tem a duração de cerca de 1 min, sem a pausa" grep -q '^duracao: "00:01:' "$md"
  check "o manifesto guarda a pausa registrada antes do kill" \
    test "$(python3 -c "import json; print(len(json.load(open('$out/exemplo-recuperada-manifesto.json'))['pauses']))")" = "1"
  tool session dismiss; sleep 1
  dump 03-fechada;           echo "03 fechada:                 $(summary 03-fechada)"
  check "fechar apaga a pasta da sessão" folders_gone
  quit

  echo
  echo "== B · kill -9 e Descartar =="
  rm -rf "$fake/Documentos/Reuniões"
  launch
  tool session start; sleep 5
  crash
  launch
  wait_for interrupted 20
  dump 04-interrompida-b;    echo "04 reaberto:                $(summary 04-interrompida-b)"
  tool session discard; sleep 1
  dump 05-descartada;        echo "05 descartada:              $(summary 05-descartada)"
  check "Descartar apaga a pasta da sessão" folders_gone
  check "nada foi exportado" no_markdown
  check "a sessão volta a ready, com os controles" \
    test "$(field 05-descartada "d['session']['state'] + '/' + d['controls']['screen']")" = "ready/controls"
  quit

  echo
  echo "== C · pasta de destino indisponível e Escolher outro local =="
  launch
  tool session destination-gone
  tool session start; sleep 5
  tool session stop
  wait_for exportPending 40
  dump 06-pasta-indisponivel; echo "06 pasta indisponível:      $(summary 06-pasta-indisponivel)"
  check "exportPending, com o painel da pasta indisponível" \
    test "$(field 06-pasta-indisponivel "d['session']['state'] + '/' + d['controls']['screen']")" = "exportPending/exportPending"
  check "a pasta ausente não foi criada" test ! -e "$fake/Volumes"
  check "o texto processado ficou guardado na sessão" test -f "$(first_session)/documento.json"
  check "o manifesto diz exportPending" test "$(manifest_state "$(first_session)")" = "exportPending"
  other="$work/Outra pasta"
  mkdir -p "$other"
  tool session "export-to:$other"
  wait_for saved 20
  dump 07-outro-local;       echo "07 outro local:             $(summary 07-outro-local)"
  check "o .md está na pasta escolhida" test -n "$(markdowns "$other")"
  check "nenhum .md em Documentos" no_markdown
  cp "$(markdowns "$other" | head -1)" "$out/exemplo-outro-local.md"
  cp "$(first_session)/exportacoes.json" "$out/exemplo-exportacoes.json"
  tool session dismiss; sleep 1
  check "fechar apaga a pasta da sessão" folders_gone
  quit

  echo
  echo "== D · Agora não; ao reabrir com a pasta de volta, exporta sozinho =="
  launch
  tool session destination-gone
  tool session start; sleep 5
  tool session stop
  wait_for exportPending 40
  tool session dismiss; sleep 1
  dump 08-agora-nao;         echo "08 Agora não:               $(summary 08-agora-nao)"
  check "a sessão fica guardada" test "$(sessions)" = "1"
  quit
  launch                                # a pasta de destino de verdade está de volta
  wait_for saved 30
  dump 09-reaberto-salvo;    echo "09 reaberto, salvo:          $(summary 09-reaberto-salvo)"
  check "o .md saiu em Documentos/Reuniões, sem transcrever de novo" test -n "$(markdowns "$fake/Documentos")"
  tool session dismiss; sleep 1
  check "fechar apaga a pasta da sessão" folders_gone
  quit

  echo
  echo "== E · retenção de 7 dias =="
  rm -rf "$fake/Documentos/Reuniões"
  launch
  tool session start; sleep 4
  crash
  base="$(first_session)"
  for entry in "velha:8:-:11111111-1111-4111-8111-111111111111" \
               "recente:6:-:22222222-2222-4222-8222-222222222222" \
               "guardada:90:kept:33333333-3333-4333-8333-333333333333"; do
    IFS=: read -r name days state newid <<<"$entry"
    cp -R "$base" "$fake/Sessoes/$newid"
    backdate "$fake/Sessoes/$newid" "$days" "$state" "$newid"
  done
  rm -rf "$base"
  echo "   pastas antes de abrir: $(ls "$fake/Sessoes" | tr '\n' ' ')"
  launch
  wait_for interrupted 20
  dump 10-retencao;          echo "10 reaberto:                $(summary 10-retencao)"
  check "a de 8 dias foi apagada, a de 6 e a guardada ficaram" \
    test "$(field 10-retencao "sorted(d['session']['sessionFolders'])")" = "['22222222-2222-4222-8222-222222222222', '33333333-3333-4333-8333-333333333333']"
  check "o aviso conta 1 gravação apagada" \
    test "$(field 10-retencao "d['session']['retentionNotice']")" = "Apaguei 1 gravação que estava guardada havia mais de 7 dias."
  check "a de 6 dias é oferecida como interrompida" \
    test "$(field 10-retencao "d['session']['recovery']['sessionID']")" = "22222222-2222-4222-8222-222222222222"
  tool session discard; sleep 1
  dump 11-aviso;             echo "11 depois de Descartar:      $(summary 11-aviso)"
  check "o painel mostra o aviso da retenção" \
    test "$(field 11-aviso "d['session']['state'] + '/' + d['controls']['screen']")" = "ready/notice"
  tool session acknowledge-notice; sleep 1
  dump 12-aviso-lido;        echo "12 Entendi:                 $(summary 12-aviso-lido)"
  check "o aviso some e a pasta guardada continua" \
    test "$(field 12-aviso-lido "d['session']['state'] + '/' + d['controls']['screen'] + '/' + str(len(d['session']['sessionFolders']))")" = "ready/controls/1"
  quit
  rm -rf "$fake/Sessoes"

  echo
  echo "== F · Manter áudio =="
  launch TIMBRO_FAKE_KEEP_AUDIO=1
  tool session start; sleep 5
  tool session stop
  wait_for saved 40
  tool session dismiss; sleep 1
  dump 13-audio-guardado;    echo "13 fechada com Manter áudio: $(summary 13-audio-guardado)"
  check "a pasta ficou, com as faixas" test -f "$(first_session)/microfone.caf"
  check "o manifesto diz kept" test "$(manifest_state "$(first_session)")" = "kept"
  cp "$(first_session)/manifesto.json" "$out/exemplo-guardada-manifesto.json"
  quit
  backdate "$(first_session)" 30
  launch
  dump 14-reaberto-guardada; echo "14 reaberta 30 dias depois:  $(summary 14-reaberto-guardada)"
  check "a pasta guardada continua e não há aviso" \
    test "$(field 14-reaberto-guardada "d['session']['state'] + '/' + str(len(d['session']['sessionFolders'])) + '/' + d['session']['retentionNotice']")" = "ready/1/"
  quit

  echo
  if [[ "$failed" == 0 ]]; then echo "Tudo conferido."; else echo "HOUVE FALHAS (linhas com ✘)."; fi
} | tee "$out/saida.txt"
rm -f "$out/poll.json"
grep -q "✘" "$out/saida.txt" && exit 1
exit 0
