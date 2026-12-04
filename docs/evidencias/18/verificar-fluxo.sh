#!/bin/bash
# Verifica o ticket 18 no app de verdade (build Debug, `--fake-session`), sem permissão do macOS e
# sem tocar nas preferências do Kauan: as preferências vão para um `UserDefaults(suiteName:)` só
# desta verificação (`--preferences-suite`), e a ponte serve num socket só dela. O resto é o código
# real: janela de Configurações, `Preferences`, `Session`, manifesto, Markdown e exportador. A
# transcrição é a combinada do modo falso, e ela registra o idioma e o vocabulário que a sessão lhe
# pediu em `pedidos-ao-motor.jsonl`.
#
#   A  as preferências persistem: muda tudo pela janela, grava as quatro abas da janela de verdade,
#      fecha o app e abre de novo
#   B  uma gravação com Manter áudio ligado: as instruções mudam no meio da gravação e a sessão
#      continua com as do início (manifesto, Markdown, pedido ao motor); o arquivo vai para a
#      pasta escolhida e a pasta da sessão fica
#   C  a gravação seguinte lê tudo de novo: instruções novas, outra pasta, Manter áudio desligado
#      (a pasta da sessão some ao dispensar)
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas e as preferências que
# usou. Não roda os botões da ponte (instalar, testar, remover): esses trocam o host instalado, e
# `docs/evidencias/18/README.md` conta como foram verificados.
#
#   docs/evidencias/18/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
app="$root/build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro"
out="$here/fluxo-com-falsos"
work="$(mktemp -d)"
suite="com.kauanbarateli.timbro.t18-verificacao"
pid=""
failures=0

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

# Um Timbro de verdade aberto também receberia os comandos (as notificações são para todos).
if pgrep -f "Timbro.app/Contents/MacOS/Timbro" >/dev/null; then
  echo "Já existe um Timbro aberto. Feche-o antes, para ele não receber os comandos de teste." >&2
  exit 1
fi

[[ -x "$app" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out/janela-real"
swiftc "$here/../01/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null
defaults delete "$suite" 2>/dev/null || true

tool() { "$work/timbro-debug" "$@"; }
launch() {
  TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  sleep 2.5
}
quit_app() {
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
  sleep 1
}
dump() { tool dump-state "$out/$1.json"; sleep 0.5; }
field() { python3 -c "import json; d=json.load(open('$out/$1.json')); print($2)"; }
check() { # check <descrição> <arquivo de estado> <expressão python sobre d que deve ser verdadeira>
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
wait_for() { # wait_for <estado> [segundos]
  local target="$1" limit="${2:-40}" kind
  for _ in $(seq 1 $((limit * 4))); do
    dump poll
    kind="$(field poll "d['session']['state']")"
    [[ "$kind" == "$target" ]] && { rm -f "$out/poll.json"; return 0; }
  done
  echo "   (o estado $target não chegou em $limit s; parou em $kind)"
  rm -f "$out/poll.json"
  return 1
}

main() {
  echo "Timbro com --fake-session e --preferences-suite, macOS $(sw_vers -productVersion)"
  echo

  echo "== A · as preferências persistem =="
  launch
  dump A0-inicial
  check "sem nada guardado: pasta padrão, Manter áudio desligado, nome vazio, com horário" A0-inicial \
    "d['settings']['stored']['destinationFolder']=='' and d['settings']['stored']['keepAudio']==False and d['settings']['stored']['ownName']=='' and d['settings']['stored']['timestamps']==True"
  tool settings open arquivos; sleep 0.8
  dump A0b-aberta
  check "abrir Ajustes mostra a janela, na seção Arquivos" A0b-aberta "d['settings']['isOpen'] and d['settings']['section']=='files'"
  tool settings set-destination "$work/Destino"
  tool settings keep-audio on
  tool settings own-name "Kauan"
  tool settings terms $'Bernardo Almeida\nTimbro'
  tool settings timestamps off
  sleep 0.6
  dump A1-mudado
  check "a janela está aberta na seção Arquivos" A1-mudado "d['settings']['isOpen'] and d['settings']['section']=='files'"
  check "o que o UserDefaults guardou" A1-mudado \
    "d['settings']['stored']['destinationFolder']=='$work/Destino' and d['settings']['stored']['keepAudio']==True and d['settings']['stored']['ownName']=='Kauan' and d['settings']['stored']['terms']==['Bernardo Almeida','Timbro'] and d['settings']['stored']['timestamps']==False"
  for tab in icone transcricao arquivos organizacao integracoes; do
    tool settings open "$tab"; sleep 0.7
    tool settings snapshot "$out/janela-real/$tab.png"; sleep 0.5
  done
  check_file "as cinco seções da janela de verdade foram desenhadas" \
    "[[ -s '$out/janela-real/icone.png' && -s '$out/janela-real/transcricao.png' && -s '$out/janela-real/arquivos.png' && -s '$out/janela-real/organizacao.png' && -s '$out/janela-real/integracoes.png' ]]"
  quit_app
  launch
  dump A2-reaberto
  check "depois de fechar e abrir o app, a janela mostra o que foi guardado" A2-reaberto \
    "d['settings']['model']['destinationFolder']=='$work/Destino' and d['settings']['model']['keepAudio']==True and d['settings']['model']['ownName']=='Kauan' and d['settings']['model']['termsText']=='Bernardo Almeida\nTimbro' and d['settings']['model']['timestamps']==False"

  echo
  echo "== B · instruções congeladas, pasta escolhida, Manter áudio ligado =="
  work_folder="$(field A2-reaberto "d['fakeWorkFolder']")"
  touch "$work/marker"; sleep 1
  tool session start; sleep 3.5
  tool settings own-name "Outro"
  tool settings timestamps on
  tool settings terms "Termo novo"
  sleep 0.6
  tool session stop
  wait_for saved 40
  dump B1-salvo
  md1="$(find "$work/Destino" -name '*.md' -newer "$work/marker" | head -1)"
  manifest1="$(find "$work_folder/Sessoes" -name manifesto.json -newer "$work/marker" | head -1)"
  folder1="$(dirname "$manifest1")"
  cp "$md1" "$out/sessao1.md"
  cp "$manifest1" "$out/sessao1-manifesto.json"
  check_file "o arquivo foi para a pasta escolhida" "[[ -n '$md1' && '$md1' == '$work/Destino/'* ]]"
  check_file "o Markdown usa o nome e o formato do início (Kauan, sem horário)" \
    "grep -q '^\\*\\*Kauan\\*\\* ' '$md1' && ! grep -q 'Outro' '$md1' && ! grep -Eq '^\\*\\*[0-9:]{8} · ' '$md1'"
  check_file "o manifesto guarda as instruções do início" \
    "python3 -c \"import json; i=json.load(open('$manifest1'))['instructions']; assert i['ownName']=='Kauan' and i['terms']==['Bernardo Almeida','Timbro'] and i['format']['timestamps']==False and i['language']=='pt-BR'\""
  check_file "o motor recebeu o idioma e o vocabulário do início" \
    "python3 -c \"import json; rows=[json.loads(l) for l in open('$work_folder/pedidos-ao-motor.jsonl')]; assert rows and all(r['vocabulary']==['Bernardo Almeida','Timbro'] and r['language']=='pt-BR' for r in rows)\""
  tool session dismiss; sleep 1.5
  check_file "com Manter áudio ligado, a pasta da sessão fica depois de dispensar" "[[ -d '$folder1' ]]"

  echo
  echo "== C · a gravação seguinte lê tudo de novo =="
  tool settings keep-audio off
  tool settings set-destination "$work/Destino2"
  sleep 0.5
  touch "$work/marker2"; sleep 1
  tool session start; sleep 3.5
  tool session stop
  wait_for saved 40
  dump C1-salvo
  md2="$(find "$work/Destino2" -name '*.md' -newer "$work/marker2" | head -1)"
  manifest2="$(find "$work_folder/Sessoes" -name manifesto.json -newer "$work/marker2" | head -1)"
  folder2="$(dirname "$manifest2")"
  cp "$md2" "$out/sessao2.md"
  cp "$manifest2" "$out/sessao2-manifesto.json"
  cp "$work_folder/pedidos-ao-motor.jsonl" "$out/pedidos-ao-motor.jsonl"
  check_file "o arquivo foi para a outra pasta" "[[ -n '$md2' && '$md2' == '$work/Destino2/'* ]]"
  check_file "o Markdown usa o nome e o formato novos (Outro, com horário)" \
    "grep -Eq '^\\*\\*[0-9:]{8} · Outro\\*\\* ' '$md2' && ! grep -q 'Kauan' '$md2'"
  check_file "o manifesto guarda as instruções novas" \
    "python3 -c \"import json; i=json.load(open('$manifest2'))['instructions']; assert i['ownName']=='Outro' and i['terms']==['Termo novo'] and i['format']['timestamps']==True\""
  check_file "o motor recebeu o vocabulário novo" \
    "python3 -c \"import json; rows=[json.loads(l) for l in open('$work_folder/pedidos-ao-motor.jsonl')]; assert rows[-1]['vocabulary']==['Termo novo']\""
  tool session dismiss; sleep 1.5
  check_file "com Manter áudio desligado, a pasta da sessão some ao dispensar" "[[ ! -e '$folder2' ]]"

  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main > "$out/resultado.txt" 2>&1
status=$?
cat "$out/resultado.txt"
exit "$status"
