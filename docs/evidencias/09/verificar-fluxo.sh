#!/bin/bash
# Percorre o fluxo do ticket 09 (separar participantes) sem microfone, sem áudio do sistema, sem
# permissão do macOS, sem Reconhecimento de Fala, sem rede e sem tocar em Documentos. O app roda
# com `--fake-session`: as fontes são tons gerados em tempo real, a transcrição é combinada, o
# diarizador e o modelo de vozes são falsos (`DebugFakes.swift`: o "download" são cinco passos de
# mentira) e as pastas são temporárias. Todo o resto é o código real: Session (etapas do
# processamento), montagem por voz, renderizador de Markdown, exportador e painel.
#
# Quatro gravações:
#   A  modelo não baixado (como o app sai de fábrica): o painel mostra a linha do modelo e o campo
#      do nome → grava → a sessão NÃO falha, sai com Participante 1 e o painel diz por quê
#   B  **Baixar** (ação explícita) → modelo baixado, a linha some → grava → etapas transcribing,
#      separatingVoices, writingMarkdown → `.md` com Participante 1 e 2
#   C  chamada individual: uma voz só e o nome "Bernardo" → todas as falas remotas são do Bernardo;
#      o campo do nome volta vazio depois da sessão
#   D  só o microfone: sem etapa de separar vozes
#
# Só encerra o processo que ele mesmo iniciou, pelo PID, e apaga a pasta temporária que o app usou.
#
#   docs/evidencias/09/verificar-fluxo.sh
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
summary() { # summary <nome>
  field "$1" "'sessão=%s etapa=%s | tela=%s %s | modelo=%s | nome=\"%s\" | nota=\"%s\"' % (d['session']['state'], d['session']['step'] or '-', d['controls']['screen'], d['controls']['contentSize'], d['voices']['model'], d['voices']['otherPersonName'], d['voices']['note'])"
}
wait_state() { # wait_state <estado> [segundos] — registra as etapas por que a sessão passa
  local target="$1" limit="${2:-40}" kind step last=""
  seen_steps=""
  for _ in $(seq 1 $((limit * 5))); do
    dump poll
    kind="$(field poll "d['session']['state']")"
    step="$(field poll "d['session']['step']")"
    if [[ -n "$step" && "$step" != "$last" ]]; then
      seen_steps="${seen_steps:+$seen_steps → }$step"
      last="$step"
    fi
    [[ "$kind" == "$target" ]] && return 0
  done
  echo "   (o estado $target não chegou em $limit s; parou em $kind)"
  return 1
}
wait_model() { # wait_model <estado do modelo> [segundos]
  local target="$1" limit="${2:-10}" model
  for _ in $(seq 1 $((limit * 5))); do
    dump poll
    model="$(field poll "d['voices']['model']")"
    [[ "$model" == "$target" ]] && return 0
  done
  echo "   (o modelo não chegou a $target em $limit s; parou em $model)"
  return 1
}
record() { # record <segundos gravando> [start|start-mic-only]
  tool session "${2:-start}"; sleep "$1"
  tool session stop
  wait_state saved 40
  rm -f "$out/poll.json"
}
keep_markdown() { # keep_markdown <nome>: guarda o .md gerado e a lista de arquivos da sessão
  local folder md
  folder="$(field "$1" "d['fakeWorkFolder']")"
  md="$(find "$folder/Documentos" -name '*.md' | head -1)"
  cp "$md" "$out/$1.md"
  echo "   arquivos da sessão:"
  (cd "$folder/Sessoes" && find . -type f | sort | sed 's/^\.\/[0-9a-f-]*\//      <id>\//')
  rm -rf "${folder:?}/Documentos/Reuniões"
}

{
  echo "Timbro (PID $pid) com --fake-session, macOS $(sw_vers -productVersion)"
  echo "Origem escolhida no modo falso: Firefox. Modelo de vozes falso, sem rede."
  echo
  echo "== A · modelo não baixado: a sessão não falha =="
  tool click-icon; sleep 0.8
  dump A-0-painel;           echo "painel aberto:      $(summary A-0-painel)"
  record 4
  dump A-1-salvo;            echo "salvo:              $(summary A-1-salvo)"
  echo "   etapas vistas: $seen_steps"
  keep_markdown A-1-salvo
  tool session dismiss; sleep 1

  echo
  echo "== B · Baixar (ação explícita), depois gravar =="
  tool session install-model
  wait_model installed;      echo "depois de Baixar:   modelo=$(field poll "d['voices']['model']")"
  dump B-0-painel;           echo "painel:             $(summary B-0-painel)"
  record 4
  dump B-1-salvo;            echo "salvo:              $(summary B-1-salvo)"
  echo "   etapas vistas: $seen_steps"
  keep_markdown B-1-salvo
  tool session dismiss; sleep 1

  echo
  echo "== C · chamada individual: uma voz e o nome informado =="
  tool session diarization-one-voice
  tool session set-name:Bernardo; sleep 0.3
  dump C-0-painel;           echo "painel:             $(summary C-0-painel)"
  record 4
  dump C-1-salvo;            echo "salvo:              $(summary C-1-salvo)"
  keep_markdown C-1-salvo
  tool session dismiss; sleep 1
  dump C-2-fechado;          echo "depois de fechar:   $(summary C-2-fechado)"
  tool session diarization-two-voices

  echo
  echo "== D · só o microfone =="
  record 3 start-mic-only
  dump D-1-salvo;            echo "salvo:              $(summary D-1-salvo)"
  echo "   etapas vistas: $seen_steps"
  keep_markdown D-1-salvo
  tool session dismiss; sleep 1
} | tee "$out/saida.txt"
rm -f "$out/poll.json"
