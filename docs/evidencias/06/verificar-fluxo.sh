#!/bin/bash
# Percorre o fluxo do ticket 06 (microfone + áudio da reunião) sem microfone, sem áudio do sistema,
# sem permissão do macOS e sem tocar em Documentos. O app roda com `--fake-session`: o microfone e
# o áudio da reunião são tons gerados em tempo real, a transcrição é combinada e as pastas são
# temporárias. Todo o resto é o código real: Session, TrackRecorder (alinhamento e lacunas),
# manifesto, renderizador de Markdown, exportador, painel, ícone e barra de menus.
#
# Três gravações:
#   A  permissão do áudio do sistema negada → painel "Permitir áudio da reunião" → permitida →
#      Tentar novamente → grava com as duas fontes → a fonte da reunião cai por 2,6 s (lacuna) →
#      volta → Encerrar → `.md` com Você e Participante 1 intercalados e a lacuna
#   B  a reunião grava mudo → aviso "Sem áudio do Firefox" → o som chega → o aviso some
#   C  sem origem escolhida: só o microfone ("Microfone ativo")
#
# Só encerra o processo que ele mesmo iniciou, pelo PID, e apaga a pasta temporária que o app usou.
#
#   docs/evidencias/06/verificar-fluxo.sh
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
if pgrep -x Timbro >/dev/null; then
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
  field "$1" "'sessão=%s | tela=%s %s | faltam=%s | assunto=\"%s\" | aviso=\"%s\"' % (d['session']['state'], d['controls']['screen'], d['controls']['contentSize'], d['session']['missingPermissions'], d['session']['meetingAudio']['subtitle'], d['session']['meetingAudio']['warning'])"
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

{
  echo "Timbro (PID $pid) com --fake-session, macOS $(sw_vers -productVersion)"
  echo "Origem escolhida no modo falso: Firefox"
  echo
  echo "== A · permissão, duas fontes, lacuna, Markdown =="
  dump 00-pronto;            echo "00 pronto:                $(summary 00-pronto)"
  tool click-icon; sleep 0.8
  dump 01-painel-aberto;     echo "01 painel aberto:         $(summary 01-painel-aberto)"

  tool session deny-system-audio
  tool session start; sleep 1.5
  dump 02-permissao-negada;  echo "02 áudio do sistema negado: $(summary 02-permissao-negada)"

  tool session grant-system-audio
  tool session retry; sleep 3.5
  dump 03-gravando;          echo "03 gravando:               $(summary 03-gravando)"

  tool session remote-drop;  sleep 2.6
  tool session remote-sound; sleep 3
  dump 04-depois-da-queda;   echo "04 depois da queda:        $(summary 04-depois-da-queda)"
  stop_and_save
  dump 05-salvo;             echo "05 salvo:                  $(summary 05-salvo)"

  folder="$(field 05-salvo "d['fakeWorkFolder']")"
  md="$(find "$folder/Documentos" -name '*.md' | head -1)"
  cp "$md" "$out/exemplo-gerado.md"
  cp "$(find "$folder/Sessoes" -name manifesto.json | head -1)" "$out/manifesto.json"
  echo
  echo "Pasta da sessão antes de fechar:"
  (cd "$folder/Sessoes" && find . -type f | sort | sed 's/^\.\/[0-9a-f-]*\//   <id>\//')
  tool session dismiss; sleep 1

  echo
  echo "== B · reunião muda, aviso, som chega =="
  tool session remote-silent
  tool session start; sleep 4.5
  dump 06-reuniao-muda;      echo "06 reunião muda:          $(summary 06-reuniao-muda)"
  tool session remote-sound; sleep 2.5
  dump 07-som-chegou;        echo "07 som chegou:            $(summary 07-som-chegou)"
  stop_and_save
  tool session dismiss; sleep 1

  echo
  echo "== C · só o microfone =="
  tool session start-mic-only; sleep 2.5
  dump 08-so-microfone;      echo "08 só microfone:          $(summary 08-so-microfone)"
  stop_and_save
  tool session dismiss; sleep 1
  dump 09-fechado;           echo "09 fechado:               $(summary 09-fechado)"
} | tee "$out/saida.txt"
rm -f "$out/poll.json"
