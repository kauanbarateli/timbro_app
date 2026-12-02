#!/bin/bash
# Percorre o fluxo do ticket 10 (revisão de falantes) sem microfone, sem áudio do sistema, sem
# permissão do macOS, sem Reconhecimento de Fala, sem rede e sem tocar em Documentos. O app roda
# com `--fake-session` (veja `docs/evidencias/09/verificar-fluxo.sh`): as fontes são tons, a
# transcrição é combinada, as vozes são separadas por um diarizador falso e as pastas são
# temporárias. O tocador do trecho também é falso (`SilentClipPlayer`): não faz som, só anota o
# trecho pedido. Todo o resto é o código real: Session (estado `reviewing`, nova versão, retenção),
# ReviewModel, operações de revisão, renderizador de Markdown, exportador e painel.
#
# Os comandos `session review-*` chamam os mesmos métodos que as teclas chamam em `ReviewModel`
# (setas, Espaço, Return, ⌘S, Esc). Teclas de verdade e VoiceOver ficam para o Kauan (README).
#
# Cinco gravações:
#   A  duas vozes → o painel oferece **Revisar falantes** → renomear, confirmar, tocar o trecho e
#      **Salvar revisão** → nova versão do arquivo, com o nome no lugar de "Participante 2"
#   B  mover uma fala e **Sair sem revisar**: com correção por salvar, pede confirmação; cancelar
#      volta; confirmar mantém o arquivo e apaga a pasta da sessão (retenção)
#   C  **Sair sem revisar** sem correção: sai direto, o arquivo fica como estava
#   D  só o microfone: não há o que revisar, e o painel não oferece o botão
#   E  mover a única fala de um grupo e salvar: a fala vai para o outro falante, e o grupo que
#      ficou sem falas sai do `falantes:` do arquivo
#
# Só encerra o processo que ele mesmo iniciou, pelo PID, e apaga a pasta temporária que o app usou.
#
#   docs/evidencias/10/verificar-fluxo.sh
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
if pgrep -fl "Timbro.app/Contents/MacOS/Timbro" >/dev/null; then
  echo "Já existe um Timbro aberto. Feche-o antes, para ele não receber os comandos de teste." >&2
  exit 1
fi

[[ -x "$app" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out"
swiftc "$here/../01/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null

# Socket próprio: o teste não pisa no da ponte de verdade.
TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" "$app" --fake-session >/dev/null 2>&1 &
pid=$!
sleep 2

tool() { "$work/timbro-debug" "$@"; }
dump() { # dump <nome>: grava o estado das janelas em fluxo-com-falsos/<nome>.json
  tool dump-state "$out/$1.json"
  sleep 0.3
}
field() { # field <nome> <expressão python sobre d>
  python3 -c "import json,sys; d=json.load(open('$out/$1.json')); print($2)"
}
panel() { # panel <nome>
  field "$1" "'sessão=%s versão=%s | painel=%s revisar=%s' % (d['session']['state'], d['session']['savedVersion'], d['controls']['screen'], d['controls']['canReview'])"
}
review() { # review <nome>
  field "$1" "'aberta=%s selecionado=\"%s\" campo=\"%s\" mudanças=%s tocando=%s sair?=%s' % (d['review'].get('open'), d['review'].get('selectedGroup'), d['review'].get('nameDraft'), d['review'].get('hasChanges'), d['review'].get('isPlaying'), d['review'].get('isConfirmingLeave'))"
}
groups() { # groups <nome>
  field "$1" "'; '.join('%s (%s falas, %s p/ conferir, confirmado=%s)' % (g['displayName'], g['utterances'], g['flagged'], g['confirmed']) for g in d['review'].get('groups', []))"
}
wait_state() { # wait_state <estado> [segundos]
  local target="$1" limit="${2:-40}" kind=""
  for _ in $(seq 1 $((limit * 5))); do
    dump poll
    kind="$(field poll "d['session']['state']")"
    [[ "$kind" == "$target" ]] && return 0
  done
  echo "   (o estado $target não chegou em $limit s; parou em $kind)"
  return 1
}
record() { # record <segundos gravando> [start|start-mic-only]
  tool session "${2:-start}"; sleep "$1"
  tool session stop
  wait_state saved 40
  rm -f "$out/poll.json"
}
documents() { # documents <nome>: lista os .md e a pasta da sessão do modo falso
  local folder
  folder="$(field "$1" "d['fakeWorkFolder']")"
  echo "   arquivos .md:"
  (cd "$folder/Documentos" && find . -name '*.md' | sort | sed 's/^/      /')
  echo "   pastas de sessão: $(find "$folder/Sessoes" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' ')"
}
keep_markdown() { # keep_markdown <nome-do-estado> <nome-do-arquivo>
  local folder md
  folder="$(field "$1" "d['fakeWorkFolder']")"
  md="$(find "$folder/Documentos" -name '*.md' | head -1)"
  cp "$md" "$out/$2.md"
}
clear_documents() { # clear_documents <nome>
  local folder
  folder="$(field "$1" "d['fakeWorkFolder']")"
  rm -rf "${folder:?}/Documentos/Reuniões"
}

{
  echo "Timbro (PID $pid) com --fake-session, macOS $(sw_vers -productVersion)"
  echo "Modelo de vozes falso, duas vozes na faixa remota. Tocador do trecho falso."
  echo
  echo "== A · revisar, renomear, tocar o trecho e salvar =="
  tool session install-model; sleep 1.5
  record 4
  dump A-1-salvo;            echo "salvo:               $(panel A-1-salvo)"
  keep_markdown A-1-salvo A-1-antes
  tool session review; sleep 0.8
  dump A-2-revisando;        echo "revisando:           $(panel A-2-revisando)"
  echo "                     $(review A-2-revisando)"
  echo "   grupos:           $(groups A-2-revisando)"
  tool session review-next; sleep 0.2
  tool session review-name:Bernardo; sleep 0.2
  dump A-3-nome-digitado;    echo "nome digitado:       $(review A-3-nome-digitado)"
  echo "   opções:           $(field A-3-nome-digitado "d['review']['nameOptions']")"
  tool session review-confirm; sleep 0.2
  tool session review-play; sleep 0.3
  dump A-4-confirmado;       echo "confirmado e tocando: $(review A-4-confirmado)"
  echo "   grupos:           $(groups A-4-confirmado)"
  echo "   anúncio:          $(field A-4-confirmado "d['review']['announcement']")"
  echo "   trechos pedidos:  $(field A-4-confirmado "d['review'].get('clips')")"
  tool session review-save
  wait_state saved 20
  dump A-5-salvo-v2;         echo "revisão salva:       $(panel A-5-salvo-v2)"
  documents A-5-salvo-v2
  keep_markdown A-5-salvo-v2 A-5-depois
  clear_documents A-5-salvo-v2
  tool session dismiss; sleep 1

  echo
  echo "== B · mover uma fala e sair sem salvar =="
  record 4
  tool session review; sleep 0.8
  dump B-1-revisando;        echo "revisando:           $(review B-1-revisando)"
  first="$(field B-1-revisando "d['review']['groups'][0]['id']")"
  tool session review-next; sleep 0.2
  tool session "review-move-first:$first"; sleep 0.2
  dump B-2-movida;           echo "fala movida:         $(review B-2-movida)"
  echo "   grupos:           $(groups B-2-movida)"
  echo "   anúncio:          $(field B-2-movida "d['review']['announcement']")"
  tool session review-leave; sleep 0.2
  dump B-3-pergunta;         echo "Esc com mudança:     $(review B-3-pergunta)"
  tool session review-leave-cancel; sleep 0.2
  dump B-4-cancelado;        echo "cancelou:            $(review B-4-cancelado)"
  tool session review-leave; sleep 0.2
  tool session review-leave-confirm; sleep 1
  dump B-5-saiu;             echo "saiu:                $(panel B-5-saiu) | janela aberta=$(field B-5-saiu "d['review']['open']")"
  documents B-5-saiu
  clear_documents B-5-saiu

  echo
  echo "== C · sair sem revisar, sem correção =="
  record 4
  tool session review; sleep 0.8
  tool session review-leave; sleep 1
  dump C-1-saiu;             echo "saiu direto:        $(panel C-1-saiu) | janela aberta=$(field C-1-saiu "d['review']['open']")"
  documents C-1-saiu
  clear_documents C-1-saiu

  echo
  echo "== E · mover a única fala de um grupo e salvar =="
  record 4
  tool session review; sleep 0.8
  dump E-1-revisando
  first="$(field E-1-revisando "d['review']['groups'][0]['id']")"
  tool session review-next; sleep 0.2
  tool session "review-move-first:$first"; sleep 0.2
  dump E-2-movida;           echo "fala movida:         $(review E-2-movida)"
  echo "   grupos:           $(groups E-2-movida)"
  tool session review-save
  wait_state saved 20
  dump E-3-salvo-v2;         echo "revisão salva:       $(panel E-3-salvo-v2)"
  keep_markdown E-3-salvo-v2 E-3-depois
  echo "   falantes no arquivo: $(grep '^falantes:' "$out/E-3-depois.md")"
  clear_documents E-3-salvo-v2
  tool session dismiss; sleep 1

  echo
  echo "== D · só o microfone: nada a revisar =="
  record 3 start-mic-only
  dump D-1-salvo;            echo "salvo:               $(panel D-1-salvo)"
  tool session dismiss; sleep 1
} | tee "$out/saida.txt"
rm -f "$out/poll.json"
