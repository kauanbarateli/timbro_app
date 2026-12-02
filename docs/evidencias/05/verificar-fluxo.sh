#!/bin/bash
# Percorre o fluxo inteiro do ticket 05 (Iniciar → Gravando → Encerrar → Preparando → Salvo → Fechar)
# sem microfone, sem permissão do macOS e sem tocar em Documentos. O app roda com `--fake-session`:
# permissão sempre concedida, uma fonte de tom no lugar do microfone, uma transcrição combinada e
# pastas temporárias. Tudo o mais é o código real: Session, Timeline, manifesto, renderizador de
# Markdown, exportador atômico, painel, ícone e item da barra de menus.
#
# Os ganchos só existem no build Debug (`make build`). O script só encerra o processo que ele mesmo
# iniciou, pelo PID, e apaga a pasta temporária que o app usou.
#
#   docs/evidencias/05/verificar-fluxo.sh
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

dump() { # dump <nome>: grava o estado das janelas em fluxo-com-falsos/<nome>.json
  "$work/timbro-debug" dump-state "$out/$1.json"
  sleep 0.4
}
field() { # field <nome> <expressão python sobre d>
  python3 -c "import json,sys; d=json.load(open('$out/$1.json')); print($2)"
}
summary() { # summary <nome>
  field "$1" "'sessão=%s | tela=%s %s | painel aberto=%s | frame do painel=%s' % (d['session']['state'], d['controls']['screen'], d['controls']['contentSize'], d['controls']['isOpen'], d['controls'].get('frame'))"
}

{
  echo "Timbro (PID $pid) com --fake-session, macOS $(sw_vers -productVersion)"
  echo
  dump 00-pronto;          echo "00 pronto:           $(summary 00-pronto)"
  "$work/timbro-debug" click-icon; sleep 0.8
  dump 01-painel-aberto;   echo "01 painel aberto:    $(summary 01-painel-aberto)"
  "$work/timbro-debug" session start; sleep 2.5
  dump 02-gravando;        echo "02 gravando:         $(summary 02-gravando)"
  echo "   item da barra de menus: $(field 02-gravando "d['statusItem']")"
  "$work/timbro-debug" session stop

  echo
  echo "Estados vistos depois de Encerrar (a cada 0,25 s):"
  last=""
  for _ in $(seq 1 60); do
    dump poll
    now="$(summary poll)"
    kind="$(field poll "d['session']['state']")"
    if [[ "$now" != "$last" ]]; then
      echo "   $now"
      last="$now"
      if [[ "$kind" == "processing" && ! -e "$out/03-preparando.json" ]]; then cp "$out/poll.json" "$out/03-preparando.json"; fi
    fi
    [[ "$kind" == "saved" ]] && break
  done
  rm -f "$out/poll.json"
  dump 04-salvo
  echo "04 salvo:            $(summary 04-salvo)"

  folder="$(field 04-salvo "d['fakeWorkFolder']")"
  md="$(find "$folder/Documentos" -name '*.md' | head -1)"
  echo
  echo "Arquivo exportado: ${md#$folder/}"
  cp "$md" "$out/exemplo-gerado.md"
  echo
  echo "Pasta da sessão antes de fechar:"
  (cd "$folder/Sessoes" && find . -type f | sort | sed 's/^\.\/[0-9a-f-]*\//   <id>\//')
  sess="$(find "$folder/Sessoes" -name manifesto.json | head -1)"
  cp "$sess" "$out/manifesto.json"

  "$work/timbro-debug" session dismiss; sleep 1
  dump 05-depois-de-fechar; echo
  echo "05 fechado:          $(summary 05-depois-de-fechar)"
  echo "Arquivos na pasta da sessão depois de fechar: $(find "$folder/Sessoes" -type f | wc -l | tr -d ' ') (a faixa é apagada, sem Manter áudio)"
  echo "Markdown continua em Documentos/Reuniões: $(find "$folder/Documentos" -name '*.md' | wc -l | tr -d ' ') arquivo"
} | tee "$out/saida.txt"
