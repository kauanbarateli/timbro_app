#!/bin/bash
# Percorre o fluxo do ticket 07 (pausa, quedas de fonte, repouso do Mac e disco cheio) sem
# microfone, sem áudio do sistema, sem permissão do macOS e sem tocar em Documentos. O app roda com
# `--fake-session`: as duas fontes são tons gerados em tempo real, e a transcrição e o disco são
# combinados. O resto é o código real: Session, TrackRecorder (pausa, alinhamento e lacunas),
# vigílias, manifesto, Markdown, exportador, painel, ícone e barra de menus.
#
# Quatro gravações:
#   A  três pausas (uma pelo gancho, uma pelo repouso do Mac, uma de novo pelo gancho), com a
#      fonte falsa teimando em entregar durante elas; o microfone cai por 4 s → aviso "Microfone
#      sem sinal" → volta; Encerrar → `.md` sem as pausas e com a lacuna
#   B  a fonte da reunião cai → aviso "Firefox sem sinal" → volta
#   C  disco abaixo de 200 MB: a gravação encerra sozinha, com a nota no `.md`
#   D  Encerrar com a gravação pausada
#
# Só encerra o processo que ele mesmo iniciou, pelo PID, e apaga a pasta temporária que o app usou.
#
#   docs/evidencias/07/verificar-fluxo.sh
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
app="$root/build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro"
out="$here/fluxo-com-falsos"
work="$(mktemp -d)"
pid=""

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  rm -rf "$work" "${TMPDIR:-/tmp}/TimbroDebug-${pid:-x}"
}
trap cleanup EXIT

# Um Timbro de verdade aberto também receberia os comandos (as notificações são para todos).
if pgrep -f "Timbro.app/Contents/MacOS/Timbro" >/dev/null; then
  echo "Já existe um Timbro aberto. Feche-o antes, para ele não receber os comandos de teste." >&2
  exit 1
fi

[[ -x "$app" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out"
swiftc "$here/../01/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null

"$app" --fake-session >/dev/null 2>&1 &
pid=$!
sleep 2

tool() { "$work/timbro-debug" "$@"; }
dump() { # dump <nome>: grava o estado das janelas em fluxo-com-falsos/<nome>.json
  tool dump-state "$out/$1.json"
  sleep 0.4
}
field() { # field <nome> <expressão python sobre d>
  python3 -c "import json,sys; d=json.load(open('$out/$1.json')); print($2)"
}
summary() { # summary <nome>
  field "$1" "'sessão=%s | tela=%s | motivo=%s | assunto=\"%s\" | aviso=\"%s\" | nível mic=%.2f' % (d['session']['state'], d['controls']['screen'], d['session']['pauseReason'], d['session']['meetingAudio']['subtitle'], d['session']['meetingAudio']['warning'], d['session']['levels']['microphone'])"
}
wait_for() { # wait_for <estado> [segundos]: espera a sessão chegar ao estado
  local target="$1" limit="${2:-30}" kind
  for _ in $(seq 1 $((limit * 4))); do
    dump poll
    kind="$(field poll "d['session']['state']")"
    [[ "$kind" == "$target" ]] && return 0
  done
  echo "   (o estado $target não chegou em $limit s; parou em $kind)"
  return 1
}
stop_and_save() { # espera o fim do processamento, até salvar
  tool session stop
  wait_for saved 40
  rm -f "$out/poll.json"
}
keep_outputs() { # keep_outputs <prefixo>: guarda o .md e o manifesto da gravação salva
  local folder md
  folder="$(field "$1" "d['fakeWorkFolder']")"
  md="$(find "$folder/Documentos" -name '*.md' -newer "$work/marker" | head -1)"
  cp "$md" "$out/$2.md"
  cp "$(find "$folder/Sessoes" -name manifesto.json -newer "$work/marker" | head -1)" "$out/$2-manifesto.json"
}

{
  echo "Timbro (PID $pid) com --fake-session, macOS $(sw_vers -productVersion)"
  echo "Origem escolhida no modo falso: Firefox"
  echo
  echo "== A · três pausas e a queda do microfone =="
  touch "$work/marker"; sleep 1
  tool session start; sleep 3.5
  dump 00-gravando;          echo "00 gravando:              $(summary 00-gravando)"

  tool session pause; sleep 4          # pausa 1, pelo gancho: a fonte teima em entregar
  dump 01-pausado;           echo "01 pausado:               $(summary 01-pausado)"
  tool session resume; sleep 2.5
  dump 02-continuou;         echo "02 continuou:             $(summary 02-continuou)"

  tool session sleep; sleep 1.5        # pausa 2, pelo repouso do Mac
  dump 03-repouso;           echo "03 repouso do Mac:        $(summary 03-repouso)"
  sleep 3                              # o Mac "acorda", mas a sessão espera a pessoa
  dump 04-depois-do-repouso; echo "04 depois do repouso:     $(summary 04-depois-do-repouso)"
  tool session resume; sleep 2

  tool session mic-drop; sleep 4.5     # 3 s sem buffers: aviso e lacuna
  dump 05-microfone-caiu;    echo "05 microfone caiu:        $(summary 05-microfone-caiu)"
  tool session mic-sound; sleep 2
  dump 06-microfone-voltou;  echo "06 microfone voltou:      $(summary 06-microfone-voltou)"

  tool session pause; sleep 2          # pausa 3
  tool session resume; sleep 2
  stop_and_save
  dump 07-salvo;             echo "07 salvo:                 $(summary 07-salvo)"
  keep_outputs 07-salvo exemplo-pausas-e-lacuna
  tool session dismiss; sleep 1

  echo
  echo "== B · a fonte da reunião cai =="
  tool session start; sleep 3
  tool session remote-drop; sleep 4.5
  dump 08-reuniao-caiu;      echo "08 reunião caiu:          $(summary 08-reuniao-caiu)"
  tool session remote-sound; sleep 2
  dump 09-reuniao-voltou;    echo "09 reunião voltou:        $(summary 09-reuniao-voltou)"
  stop_and_save
  tool session dismiss; sleep 1

  echo
  echo "== C · disco abaixo de 200 MB =="
  touch "$work/marker"; sleep 1
  tool session start; sleep 12          # mais que as falas combinadas do modo falso
  tool session disk-full; sleep 1.5
  wait_for saved 40
  rm -f "$out/poll.json"
  dump 10-disco-cheio;       echo "10 disco cheio:           $(summary 10-disco-cheio)"
  keep_outputs 10-disco-cheio exemplo-disco-cheio
  tool session dismiss; sleep 1
  tool session disk-ok

  echo
  echo "== D · encerrar com a gravação pausada =="
  tool session start; sleep 3
  tool session pause; sleep 2
  dump 11-pausado-de-novo;   echo "11 pausado:               $(summary 11-pausado-de-novo)"
  stop_and_save
  dump 12-salvo;             echo "12 salvo:                 $(summary 12-salvo)"
  tool session dismiss; sleep 1
  dump 13-fechado;           echo "13 fechado:               $(summary 13-fechado)"
} | tee "$out/saida.txt"
rm -f "$out/poll.json"
