#!/bin/bash
# Verifica o ticket 37 (**ouvido como**) no app de verdade (build Debug, `--fake-session`): sem
# microfone, sem som, sem permissão do macOS, sem rede e sem tocar nas preferências, nas pastas nem
# no Keychain de quem usa a máquina. Os motores são os falsos, que dizem "Bom dia" nas duas faixas;
# o resto é o código real: Configurações, preferências, `Session`, `DocumentBuilder`, `TermAliases`,
# o Markdown, o `documento.json`, o `manifesto.json` e a revisão.
#
# Roda numa cópia isolada do Timbro (`docs/evidencias/19/isolar.sh`, com um prefixo de depuração
# só deste roteiro): os comandos daqui não chegam ao Timbro de quem usa a máquina.
#
#   A  a lista com **ouvido como**: o .md e o documento saem com o termo, a transcrição bruta guarda o
#      que o motor devolveu, e mudar a lista durante a gravação não muda essa reunião
#   B  a **Revisar falantes** mostra as trocas e quantas foram; **Transcrever de novo** (ticket 43)
#      passa o texto novo pelas mesmas grafias
#   C  ao motor (Parakeet Ultra falso) só vão os termos, nunca as grafias
#   D  `kill -9` gravando: a recuperação troca com as grafias do começo
#   E  sem grafias na lista, o texto fica como o motor ouviu
#   F  a seção **Transcrição**: o aviso de uma grafia que não troca nada (outro termo, ou uma palavra
#      comum do dicionário do Mac), para o VoiceOver também
#   G  o log do app não leva os termos, as grafias nem o texto
#
# Com `TIMBRO_CLICK_THROUGH=1`, os cliques de quem usa o Mac atravessam a cópia. A cópia aparece no
# Dock como **Timbro TESTE**: encerrá-la aborta a verificação. Só encerra os processos que ele mesmo
# iniciou, pelo PID, e apaga as pastas, as preferências e a cópia do app que usou.
#
#   docs/evidencias/37/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT37"
suite="com.kauanbarateli.timbro.t37-verificacao"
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

source "$here/../19/isolar.sh"
isolated_prefix="timbro.t37vf." # mesmo comprimento de "timbro.debug."

[[ -x "$built/Contents/MacOS/Timbro" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out" "$work/estados"
app="$(isolate_app "$built/Contents/MacOS/Timbro" "$work" "$name")" \
  && plutil -replace CFBundleName -string "Timbro TESTE" "$work/$name.app/Contents/Info.plist" \
  && plutil -replace CFBundleDisplayName -string "Timbro TESTE" "$work/$name.app/Contents/Info.plist" \
  && codesign --force --sign - "$work/$name.app" >/dev/null 2>&1 \
  && build_tool "$here/../01/timbro-debug.swift" "$work/gancho" \
  || { echo "Não consegui montar a cópia isolada do Timbro." >&2; exit 1; }
defaults delete "$suite" 2>/dev/null || true

tool() { "$work/gancho" "$@"; }
setting() { tool settings "$@"; sleep 0.4; }
launch() { # launch [manter os modelos falsos: 1]
  TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_CLICK_THROUGH=1 \
    TIMBRO_FAKE_PARAKEET_KEEP="${1:-}" "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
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
alive() {
  [[ -z "$pid" ]] || kill -0 "$pid" 2>/dev/null && return 0
  echo "  ABORTADO: a cópia de teste foi encerrada por fora (pelo Dock, por exemplo). Rode de novo."
  exit 4
}
dump() { alive; tool dump-state "$work/estados/$1.json"; sleep 0.4; }
arvore="$here/../19/arvore.py"
a11y() {
  rm -f "$work/arvore.json"
  tool dump-accessibility "$work/arvore.json"
  for _ in $(seq 1 40); do
    python3 -c "import json; json.load(open('$work/arvore.json'))" 2>/dev/null && return 0
    sleep 0.1
  done
  return 1
}
field() { python3 -c "import json; d=json.load(open('$work/estados/$1.json')); print($2)"; }
check() { # check <descrição> <estado> <expressão python sobre d>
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
documents="$fake/Documentos/Reuniões"
markdown() { find "$documents" -name '*.md' 2>/dev/null | head -1; }
clear_documents() { rm -rf "${documents:?}"; }
session_folder() { ls -dt "$fake"/Sessoes/*/ 2>/dev/null | head -1 | sed 's:/$::'; }
requests() { find "$fake" -name 'pedidos-ao-motor.jsonl' 2>/dev/null | head -1; }
record() { # uma gravação curta com as duas fontes, até o arquivo salvo
  tool session start
  wait_state recording 20
  sleep 2
  tool session stop
  wait_state saved 40
}
close_session() { tool session dismiss; sleep 1.5; clear_documents; }

old_list=$'Bondia (ouvido como Bom dia)\nQuixaba'
new_list=$'Orbitrack (ouvido como Bom dia)'

main() {
  echo "Cópia isolada do Timbro com --fake-session, macOS $(sw_vers -productVersion)"
  echo

  launch
  tool session install-model; sleep 1.5
  tool settings tab transcricao; sleep 1

  echo "== A · o termo no lugar da grafia, com a lista do começo =="
  setting terms "$old_list"
  dump A1-lista
  check "a lista guarda a grafia, e ao motor vão só os termos" A1-lista \
    "d['settings']['stored']['vocabulary']==['Bondia','Quixaba'] and d['settings']['stored']['heardAs']==['Bondia: Bom dia']"
  tool session start
  wait_state recording 20
  setting terms "$new_list"
  sleep 1.5
  tool session stop
  wait_state saved 40
  folder="$(session_folder)"
  file="$(markdown)"
  cp "$file" "$out/A-com-trocas.md"
  check_file "o .md sai com Bondia nas duas faixas, sem Bom dia nem Orbitrack" \
    "[[ \$(grep -c 'Bondia' '$file') -eq 2 ]] && ! grep -qi 'bom dia\|Orbitrack' '$file'"
  check_file "o documento.json guarda as duas trocas" \
    "python3 -c \"import json; d=json.load(open('$folder/documento.json')); r=[x for u in d['utterances'] for x in u.get('replacements',[])]; assert [x['heard'] for x in r]==['Bom dia']*2 and {x['term'] for x in r}=={'Bondia'}\""
  check_file "a transcricao-bruta.json guarda o que o motor devolveu" \
    "grep -q 'Bom dia' '$folder/transcricao-bruta.json' && ! grep -q 'Bondia' '$folder/transcricao-bruta.json'"
  check_file "o manifesto congelou a lista do começo" "grep -q 'ouvido como Bom dia' '$folder/manifesto.json' && ! grep -q 'Orbitrack' '$folder/manifesto.json'"

  echo
  echo "== B · a revisão mostra as trocas =="
  tool session review; sleep 1.5
  dump B1-revisao
  check "o rodapé conta as duas trocas" B1-revisao "d['review'].get('replacementsNote')=='2 trocas pelos termos preferidos'"
  check "e cada fala trocada diz o que mudou" B1-revisao "d['review'].get('replacements')==['Bom dia → Bondia']*2"
  tool a11y snapshot "review:$out/revisao-com-trocas.png"; sleep 1.5
  check_file "a janela é desenhada" "[[ -s '$out/revisao-com-trocas.png' ]]"
  a11y
  python3 "$arvore" tree "$work/arvore.json" review > "$out/acessibilidade-revisao.txt" 2>&1
  check_file "o VoiceOver ouve a troca, sem a seta" \
    "grep -q 'Bom dia trocado por Bondia' '$work/arvore.json'"
  echo
  echo "== B · transcrever de novo pela Apple, de dentro da revisão =="
  rm -f "$folder/transcricao-bruta.json"
  tool session retranscribe:apple
  wait_until "d['session'].get('retranscription',{}).get('status')=='finished'" 60
  file="$(markdown)"
  check_file "o motor ouviu de novo" "grep -q 'Bom dia' '$folder/transcricao-bruta.json'"
  check_file "o .md novo continua com Bondia, sem Bom dia" "grep -q 'Bondia' '$file' && ! grep -qi 'bom dia\|Orbitrack' '$file'"
  check_file "e o documento novo guarda as duas trocas" \
    "python3 -c \"import json; d=json.load(open('$folder/documento.json')); r=[x for u in d['utterances'] for x in u.get('replacements',[])]; assert [x['heard'] for x in r]==['Bom dia']*2\""
  close_session

  echo
  echo "== C · ao motor, só os termos =="
  tool session parakeet-model-present; sleep 1
  tool settings tab transcricao; sleep 0.5
  setting engine parakeet
  setting terms "$old_list"
  record
  file="$(markdown)"
  check_file "o Parakeet Ultra recebe os termos, sem as grafias" \
    "python3 -c \"import json; e=[json.loads(l) for l in open('$(requests)')]; p=[x for x in e if x['engine']=='parakeet']; assert p and all(x['vocabulary']==['Bondia','Quixaba'] for x in p)\""
  check_file "e o .md sai trocado também com ele" "grep -q 'Bondia' '$file' && ! grep -qi 'bom dia' '$file'"
  cp "$(requests)" "$out/C-pedidos-ao-motor.jsonl"
  setting engine apple
  close_session

  echo
  echo "== D · kill -9 gravando: a recuperação usa as grafias do começo =="
  setting terms "$old_list"
  tool session start
  wait_state recording 20
  sleep 3
  folder="$(session_folder)"
  kill -9 "$pid"; wait "$pid" 2>/dev/null; pid=""
  launch 1
  tool session install-model; sleep 1
  tool settings tab transcricao; sleep 0.5
  setting terms "$new_list"
  dump D1-interrompida
  check "o app reaberto oferece processar o que foi gravado" D1-interrompida "d['session']['state']=='interrupted'"
  tool session recover
  wait_state saved 60
  file="$(markdown)"
  check_file "o .md recuperado traz Bondia, não Orbitrack" "grep -q 'Bondia' '$file' && ! grep -qi 'Orbitrack\|bom dia' '$file'"
  cp "$file" "$out/D-recuperada.md"
  close_session

  echo
  echo "== E · sem grafias, o texto fica como o motor ouviu =="
  setting terms $'Bondia\nQuixaba'
  record
  folder="$(session_folder)"
  file="$(markdown)"
  check_file "o .md traz Bom dia" "grep -q 'Bom dia' '$file' && ! grep -q 'Bondia' '$file'"
  check_file "e o documento.json sai sem o campo das trocas" "! grep -q '\"replacements\"' '$folder/documento.json'"
  close_session

  echo
  echo "== F · a seção Transcrição =="
  setting terms $'Auralink (ouvido como Or Link, Aura Link)\nQuixaba (ouvido como Quicha Ba, Auralink)'
  dump F1-aviso
  check "uma grafia que é outro termo avisa" F1-aviso \
    "d['settings']['model']['termsWarning']=='“Auralink” é o termo Auralink, que fica como está.'"
  check "a nota diz quem usa a lista" F1-aviso \
    "'O motor da Apple não usa esta lista' in d['settings']['model']['termsNote']"
  setting terms $'Caracará (ouvido como cara)'
  dump F2-comum
  check "uma palavra comum avisa que não troca nada" F2-comum \
    "d['settings']['model']['termsWarning']=='“cara” é uma palavra comum e não troca nada.'"
  setting terms $'Auralink (ouvido como Or Link, Aura Link)\nQuixaba (ouvido como Quicha Ba, Auralink)'
  dump F3-aviso
  tool settings snapshot-tall "$out/transcricao-na-copia.png"; sleep 1.5
  check_file "a janela é desenhada sem aparecer" "[[ -s '$out/transcricao-na-copia.png' ]]"
  a11y
  python3 "$arvore" tree "$work/arvore.json" settings > "$out/acessibilidade-transcricao.txt" 2>&1
  check_file "o VoiceOver lê o campo dos termos" \
    "grep -q 'Nomes e termos preferidos' '$out/acessibilidade-transcricao.txt'"
  check_file "e o aviso" "grep -q 'é o termo Auralink' '$out/acessibilidade-transcricao.txt'"
  quit_app

  echo
  echo "== G · os logs não levam o texto =="
  sleep 2
  local ids
  ids="$(printf ' OR processID == %s' "${pids[@]}")"
  /usr/bin/log show --last 20m --info --debug --style compact \
    --predicate "subsystem == \"com.kauanbarateli.timbro\" AND (${ids# OR })" > "$work/log.txt" 2>/dev/null
  check_file "o log do app tem linhas" "[[ -s '$work/log.txt' ]]"
  check_file "e nenhuma leva termo, grafia ou fala" \
    "! grep -Eqi 'Bondia|Quixaba|Orbitrack|Auralink|Quicha|Caracará|orçamento|bom dia' '$work/log.txt'"

  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main > "$out/resultado.txt" 2>&1
status=$?
# As árvores trazem caminhos da pasta de teste: troca a pasta pessoal e as temporárias.
python3 "$arvore" scrub "$out"/*.txt "$out"/*.jsonl >/dev/null 2>&1
cat "$out/resultado.txt"
exit $status
