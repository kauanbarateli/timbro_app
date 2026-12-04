#!/bin/bash
# Verifica o ticket 23 (motor Parakeet selecionável) no app de verdade (build Debug,
# `--fake-session`), sem permissão do macOS, sem rede e sem tocar nas preferências do Kauan: as
# preferências vão para um `UserDefaults(suiteName:)` só desta verificação (`--preferences-suite`),
# a ponte serve num socket só dela e a pasta de trabalho do modo falso é fixa (`TIMBRO_FAKE_FOLDER`)
# para o `kill -9` do cenário E reencontrar a gravação. O resto é o código real: janela de
# Configurações, `SettingsModel`, `Session`, manifesto, Markdown e exportador. O Parakeet e o seu
# modelo são falsos (`DebugFakes.swift`): o download são oito passos de 250 ms, e o transcritor
# falso escreve palavras diferentes das da Apple e registra o motor em `pedidos-ao-motor.jsonl`.
#
#   A  a escolha na janela: o Parakeet não é escolhível sem o modelo; Baixar falha, tenta de novo e
#      conclui, com progresso; só então a escolha vale (e fica guardada)
#   B  o motor congela ao iniciar: Parakeet escolhido, trocado para Apple no meio da gravação, e a
#      sessão fica com o Parakeet (manifesto, Markdown, pedido ao motor)
#   C  o contrário: Apple ao iniciar, Parakeet escolhido no meio, e a sessão fica com a Apple
#   D  o modelo some com o Parakeet escolhido: a janela avisa, a sessão transcreve pela Apple,
#      avisa no painel de arquivo salvo e não falha
#   E  `kill -9` com o Parakeet congelado e a Apple escolhida ao reabrir: a recuperação usa o
#      motor do manifesto
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas e as preferências que
# usou. Se houver outro Timbro aberto, espera (até 30 min) em vez de mandar comandos para ele.
#
#   docs/evidencias/23/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
app="$root/build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro"
out="$here/fluxo-com-falsos"
work="$(mktemp -d)"
fake="$work/fake"
suite="com.kauanbarateli.timbro.t23-verificacao"
pid=""
failures=0

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

# Um Timbro de verdade aberto também receberia os comandos (as notificações são para todos). Só
# conta o executável do Timbro, não um shell cuja linha de comando cita o caminho.
busy() {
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
wait_free || exit 1

# Outro Timbro que apareça no meio da verificação (de outra sessão, por exemplo) também recebe os
# comandos e responde ao `dump-state` no mesmo arquivo: o resultado deixa de valer. Em vez de acusar
# falhas que não são do ticket, a verificação termina como inconclusiva.
contaminated=0
foreign_timbro() {
  pgrep -f "Timbro.app/Contents/MacOS/Timbro" | while read -r p; do
    [[ "$p" == "$pid" ]] && continue
    case "$(ps -o comm= -p "$p" 2>/dev/null)" in
      */Timbro.app/Contents/MacOS/Timbro) echo "$p" ;;
    esac
  done
}

[[ -x "$app" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out/janela-real"
swiftc "$here/../01/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null
defaults delete "$suite" 2>/dev/null || true

tool() { "$work/timbro-debug" "$@"; }
launch() {
  wait_free
  TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" \
    "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  sleep 2.5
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
}
dump() {
  if [[ -n "$(foreign_timbro)" ]]; then contaminated=1; fi
  rm -f "$out/$1.json"; tool dump-state "$out/$1.json"; sleep 0.5
}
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
  local target="$1" limit="${2:-40}" kind=""
  for _ in $(seq 1 $((limit * 4))); do
    dump poll
    kind="$(field poll "d['session']['state']" 2>/dev/null)"
    [[ "$kind" == "$target" ]] && { rm -f "$out/poll.json"; return 0; }
  done
  echo "   (o estado $target não chegou em $limit s; parou em $kind)"
  rm -f "$out/poll.json"
  return 1
}
wait_model() { # wait_model <prefixo do estado do modelo> [segundos]
  local prefix="$1" limit="${2:-15}" state=""
  for _ in $(seq 1 $((limit * 4))); do
    dump poll
    state="$(field poll "d['settings']['model']['parakeetModel']" 2>/dev/null)"
    [[ "$state" == "$prefix"* ]] && { rm -f "$out/poll.json"; return 0; }
  done
  echo "   (o modelo não chegou a '$prefix' em $limit s; parou em '$state')"
  rm -f "$out/poll.json"
  return 1
}
engine_rows() { # engine_rows <motor>: quantas linhas do log do motor são deste motor
  python3 -c "
import json
rows=[json.loads(l) for l in open('$fake/pedidos-ao-motor.jsonl')]
print(sum(1 for r in rows if r['engine']=='$1'))"
}
newest_md() { # newest_md <marcador>
  find "$fake/Documentos" -name '*.md' -newer "$1" | head -1
}
newest_manifest() { # newest_manifest <marcador>
  find "$fake/Sessoes" -name manifesto.json -newer "$1" | head -1
}

main() {
  echo "Timbro com --fake-session e --preferences-suite, macOS $(sw_vers -productVersion)"
  echo

  echo "== A · a escolha na janela =="
  launch
  tool settings open transcricao; sleep 0.8
  dump A0-inicial
  check "o padrão é a Apple, e o Parakeet não é escolhível sem o modelo" A0-inicial \
    "d['settings']['model']['engine']=='apple' and d['settings']['model']['canChooseParakeet']==False and d['settings']['model']['parakeetModel']=='missing' and d['settings']['stored']['engine']=='apple'"
  tool settings engine parakeet; sleep 0.5
  dump A1-recusado
  check "pedir o Parakeet sem o modelo é recusado, e nada é guardado" A1-recusado \
    "d['settings']['model']['engine']=='apple' and d['settings']['stored']['engine']=='apple'"
  tool settings snapshot-tall "$out/janela-real/A1-sem-modelo.png"; sleep 0.5

  tool session parakeet-download-fail
  tool settings parakeet-install
  wait_model failed 15
  dump A2-falha
  check "o download falho vira mensagem e deixa tentar de novo" A2-falha \
    "d['settings']['model']['parakeetModel'].startswith('failed:O download falhou') and d['settings']['model']['canChooseParakeet']==False"
  tool settings snapshot-tall "$out/janela-real/A2-falha.png"; sleep 0.5

  tool session parakeet-download-ok
  tool settings parakeet-install
  sleep 0.9
  dump A3-baixando
  check "baixando: o progresso é real e o Parakeet ainda não é escolhível" A3-baixando \
    "d['settings']['model']['parakeetModel'].startswith('installing:') and d['settings']['model']['canChooseParakeet']==False"
  tool settings snapshot-tall "$out/janela-real/A3-baixando.png"; sleep 0.3
  wait_model installed 15
  dump A4-baixado
  check "depois do download, o Parakeet é escolhível, mas a Apple segue em uso" A4-baixado \
    "d['settings']['model']['canChooseParakeet']==True and d['settings']['model']['engine']=='apple'"
  tool settings engine parakeet; sleep 0.5
  dump A5-escolhido
  check "escolher o Parakeet vale na hora e fica guardado" A5-escolhido \
    "d['settings']['model']['engine']=='parakeet' and d['settings']['stored']['engine']=='parakeet' and d['settings']['model']['engineFallsBackToApple']==False"
  tool settings snapshot-tall "$out/janela-real/A5-parakeet-escolhido.png"; sleep 0.5
  quit_app
  launch
  dump A6-reaberto
  check "reaberto, o app encontra o Parakeet escolhido (e o modelo falso de volta ao começo)" A6-reaberto \
    "d['settings']['model']['engine']=='parakeet' and d['settings']['model']['parakeetModel']=='missing' and d['settings']['model']['engineFallsBackToApple']==True"

  echo
  echo "== B · o Parakeet congela ao iniciar =="
  tool session parakeet-model-present
  dump B0-modelo
  check "com o modelo de volta, não há mais aviso na janela" B0-modelo \
    "d['settings']['model']['parakeetModel']=='installed' and d['settings']['model']['engineFallsBackToApple']==False"
  touch "$work/marker-b"; sleep 1
  tool session start; sleep 3.5
  tool settings engine apple
  sleep 0.5
  tool session stop
  wait_for saved 40
  dump B1-salvo
  md="$(newest_md "$work/marker-b")"
  manifest="$(newest_manifest "$work/marker-b")"
  cp "$md" "$out/B-sessao-parakeet.md"
  cp "$manifest" "$out/B-sessao-parakeet-manifesto.json"
  check_file "o manifesto guarda o Parakeet, escolhido ao iniciar" \
    "python3 -c \"import json; assert json.load(open('$manifest'))['instructions']['engine']=='parakeet'\""
  check_file "o Markdown é o do Parakeet, mesmo com a Apple escolhida no meio" \
    "grep -q 'Bom dia a todos' '$md' && ! grep -q 'Bom dia, vamos começar' '$md'"
  check "nenhum aviso de motor no painel de arquivo salvo" B1-salvo "d['voices']['engineNote']==''"
  check_file "o pedido ao motor foi do Parakeet, e a Apple não foi chamada" \
    "[[ \"\$(engine_rows parakeet)\" == 2 && \"\$(engine_rows apple)\" == 0 ]]"
  tool session dismiss; sleep 1.5

  echo
  echo "== C · a Apple congela ao iniciar =="
  dump C0-antes
  check "a janela já está com a Apple (trocada no cenário B)" C0-antes "d['settings']['model']['engine']=='apple'"
  touch "$work/marker-c"; sleep 1
  tool session start; sleep 3.5
  tool settings engine parakeet
  sleep 0.5
  tool session stop
  wait_for saved 40
  dump C1-salvo
  md="$(newest_md "$work/marker-c")"
  manifest="$(newest_manifest "$work/marker-c")"
  cp "$md" "$out/C-sessao-apple.md"
  cp "$manifest" "$out/C-sessao-apple-manifesto.json"
  check_file "o manifesto guarda a Apple" \
    "python3 -c \"import json; assert json.load(open('$manifest'))['instructions']['engine']=='apple'\""
  check_file "o Markdown é o da Apple, mesmo com o Parakeet escolhido no meio" \
    "grep -q 'Bom dia, vamos começar' '$md' && ! grep -q 'Bom dia a todos' '$md'"
  check_file "o pedido ao motor foi da Apple: nenhuma linha nova do Parakeet" \
    "[[ \"\$(engine_rows parakeet)\" == 2 && \"\$(engine_rows apple)\" == 2 ]]"
  tool session dismiss; sleep 1.5

  echo
  echo "== D · o modelo some com o Parakeet escolhido =="
  tool session parakeet-model-missing; sleep 0.5
  tool settings open transcricao; sleep 0.6
  dump D0-sumiu
  check "a janela avisa: Parakeet escolhido, modelo ausente, a Apple vai transcrever" D0-sumiu \
    "d['settings']['model']['engine']=='parakeet' and d['settings']['model']['engineFallsBackToApple']==True and d['settings']['model']['parakeetModel']=='missing'"
  tool settings snapshot-tall "$out/janela-real/D0-modelo-sumiu.png"; sleep 0.5
  touch "$work/marker-d"; sleep 1
  tool session start; sleep 3.5
  tool session stop
  wait_for saved 60
  dump D1-salvo
  md="$(newest_md "$work/marker-d")"
  manifest="$(newest_manifest "$work/marker-d")"
  cp "$md" "$out/D-sessao-sem-modelo.md"
  cp "$manifest" "$out/D-sessao-sem-modelo-manifesto.json"
  check "a sessão não falhou: salvou" D1-salvo "d['session']['state']=='saved'"
  check "o painel de arquivo salvo avisa que o texto saiu pela Apple" D1-salvo \
    "'Parakeet' in d['voices']['engineNote'] and 'Apple' in d['voices']['engineNote'] and d['voices']['engineNote'] in d['voices']['savedNote']"
  check_file "o Markdown é o da Apple" "grep -q 'Bom dia, vamos começar' '$md'"
  check_file "o manifesto continua com o Parakeet: foi a escolha, e o modelo pode voltar" \
    "python3 -c \"import json; assert json.load(open('$manifest'))['instructions']['engine']=='parakeet'\""
  tool a11y snapshot "controls:$out/janela-real/D1-painel-arquivo-salvo.png"; sleep 0.5
  tool session dismiss; sleep 1.5
  quit_app

  echo
  echo "== E · kill -9 com o Parakeet congelado, Apple escolhida ao reabrir =="
  launch
  tool settings engine apple   # a Apple vale em Configurações; o Parakeet vai ser o do manifesto
  tool session parakeet-model-present
  tool settings engine parakeet
  touch "$work/marker-e"; sleep 1
  tool session start; sleep 6
  tool settings engine apple
  sleep 0.5
  echo ">> kill -9 (PID $pid)"
  crash
  launch
  tool session parakeet-model-present
  dump E0-reaberto
  check "reaberto com a Apple escolhida em Configurações" E0-reaberto "d['settings']['model']['engine']=='apple'"
  wait_for interrupted 20
  tool session recover
  wait_for saved 60
  dump E1-recuperada
  md="$(newest_md "$work/marker-e")"
  manifest="$(newest_manifest "$work/marker-e")"
  cp "$md" "$out/E-sessao-recuperada.md"
  cp "$manifest" "$out/E-sessao-recuperada-manifesto.json"
  check "a recuperação salvou" E1-recuperada "d['session']['state']=='saved'"
  check_file "o Markdown recuperado é o do Parakeet, o motor do manifesto" \
    "grep -q 'Bom dia a todos' '$md' && ! grep -q 'Bom dia, vamos começar' '$md'"
  check_file "o manifesto guarda o Parakeet" \
    "python3 -c \"import json; assert json.load(open('$manifest'))['instructions']['engine']=='parakeet'\""
  tool session dismiss; sleep 1.5
  cp "$fake/pedidos-ao-motor.jsonl" "$out/pedidos-ao-motor.jsonl"

  echo
  if [[ $contaminated -eq 1 ]]; then
    echo "INCONCLUSIVO: outro Timbro abriu durante a verificação e recebeu os comandos. Rode de novo."
    return 2
  fi
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main > "$out/resultado.txt" 2>&1
status=$?
cat "$out/resultado.txt"
exit "$status"
