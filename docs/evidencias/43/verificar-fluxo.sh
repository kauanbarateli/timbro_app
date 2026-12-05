#!/bin/bash
# Verifica o ticket 43 (Transcrever de novo com outro motor) no app de verdade (build Debug,
# `--fake-session`), com os motores, o separador de vozes, o Claude e a AssemblyAI falsos: sem
# microfone, sem som, sem permissão do macOS, sem rede, sem chave de verdade e sem tocar no Keychain,
# nas preferências, nas pastas ou nas sessões de quem usa a máquina. O resto é o código real:
# `Session`, gravadores, religação das vozes, exportador, recuperação, painel e revisão.
#
# Roda numa cópia isolada do Timbro (outro nome de executável, outro identificador e outro prefixo
# de depuração): os comandos daqui não chegam ao Timbro de quem usa a máquina, nem os dele chegam à
# cópia. Ela aparece no Dock como **Timbro TESTE**, e os cliques de quem usa o Mac atravessam a
# cópia.
#
#   A  onde a ação aparece e quais motores: Apple; com o modelo, o Parakeet; a nuvem só confirmada
#   B  os nomes dados na revisão passam para o texto do Parakeet, pela janela de revisão
#   C  **Cancelar** volta ao arquivo salvo
#   D  a nuvem que não responde: nada muda, e o painel diz o motivo
#   E  a nuvem que responde: a próxima versão, com os mesmos nomes
#   F  a Apple ouve de novo
#   G  sem o áudio no disco, a ação some
#   H  `kill -9` no meio: **Continuar** termina
#   I  `kill -9` no meio: **Manter a anterior** volta ao arquivo salvo sem apagar nada
#   J  `kill -9` com o pedido na nuvem: **Continuar** consulta o mesmo pedido, sem subir de novo
#   K  com a organização ligada, o Claude organiza o texto novo
#   K2 numa reunião organizada, `kill -9` no meio e **Manter a anterior**: o arquivo organizado fica
#      como estava
#   L  nem o log, nem o dump-state, nem os arquivos levam a chave ou o texto
#   M  as capturas do painel e da revisão
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou.
#
#   docs/evidencias/43/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
shots="$here/telas"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT43"
prefix="timbro.t43vf." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t43-verificacao"
key="chave-de-teste-t43"
pid=""
pids=()
failures=0
fake="$work/falso"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  # A cópia sai do LaunchServices antes de sumir: o Mac mostra um Timbro só.
  "$lsregister" -u "$work/$name.app" >/dev/null 2>&1 || true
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
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t43vf" \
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
rm -rf "$out" "$shots"
mkdir -p "$out" "$shots" "$work/estados"
isolate || { echo "Não consegui montar a cópia isolada do Timbro." >&2; exit 1; }
app="$work/$name.app/Contents/MacOS/$name"
defaults delete "$suite" 2>/dev/null || true

tool() { "$work/gancho" "$@"; }
launch() { # launch [modo da nuvem]; KEEP=1 guarda os modelos falsos; CLAUDE=ok liga o Claude falso
  env ${KEEP:+TIMBRO_FAKE_PARAKEET_KEEP=1} ${CLAUDE:+TIMBRO_FAKE_CLAUDE="$CLAUDE"} \
    TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" \
    TIMBRO_FAKE_CLOUD="${1:-ok}" TIMBRO_FAKE_CLOUD_KEY="$key" TIMBRO_CLICK_THROUGH=1 \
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
now() { # now <expressão sobre d, o estado de agora>
  dump now >/dev/null
  field now "$1" 2>/dev/null
}
wait_for() { # wait_for <expressão> <valor> [segundos]
  for _ in $(seq 1 $((${3:-40} * 2))); do
    [[ "$(now "$1")" == "$2" ]] && return 0
    sleep 0.1
  done
  echo "   (não chegou: $1 == $2; está em $(now "$1"))"
  return 1
}
wait_state() { wait_for "d['session']['state']" "$1" "${2:-40}"; }
wait_version() { # wait_version <n> [segundos]: o arquivo salvo na tela é a versão n
  wait_for "str(d['session']['state']) + ' ' + str(d['session']['savedVersion'])" "saved $1" "${2:-60}"
}
check() { # check <descrição> <comando de teste>
  if eval "$2" >/dev/null 2>&1; then echo "  ok      $1"; else echo "  FALHOU  $1"; failures=$((failures + 1)); fi
}
fresh() { # zera a pasta falsa e as preferências entre cenários
  rm -rf "${fake:?}"
  defaults delete "$suite" 2>/dev/null || true
}
folder() { ls -dt "$fake"/Sessoes/*/ 2>/dev/null | head -1 | sed 's:/$::'; }
md() { ls -t "$fake"/Documentos/Reuniões/*.md 2>/dev/null | head -1; }
hash_md() { shasum "$(md)" | cut -d' ' -f1; }
requests="$fake/pedidos-a-nuvem.jsonl"
asked() { # asked <expressão python sobre r, a lista de pedidos>
  python3 -c "
import json, os
r = [json.loads(l) for l in open('$requests')] if os.path.exists('$requests') else []
print($1)"
}
count() { # count <MÉTODO> <caminho, ou prefixo terminado em /> [a partir do pedido n]
  asked "sum(1 for x in r[${3:-0}:] if x['method'] == '$1' and (x['path'] == '$2' or ('$2'.endswith('/') and x['path'].startswith('$2'))))"
}
engines="$fake/pedidos-ao-motor.jsonl"
heard() { # heard [a partir da linha n]: "motor modelo faixa" de cada pedido ao motor local
  python3 -c "
import json, os
r = [json.loads(l) for l in open('$engines')] if os.path.exists('$engines') else []
print(';'.join(' '.join(str(x.get(k) or '-') for k in ('engine', 'model', 'track')) for x in r[${1:-0}:]))"
}
lines() { [[ -f "$engines" ]] && wc -l <"$engines" | tr -d ' ' || echo 0; }
manifest() { # manifest <expressão sobre m>
  python3 -c "import json; m=json.load(open('$(folder)/manifesto.json')); print($1)"
}
record() { # record <segundos>: grava, para e espera salvar
  tool session start
  wait_state recording 20
  sleep "$1"
  tool session stop
  wait_state saved 60
}
options() { now "' '.join(o['choice'] for o in d['session']['retranscription']['options'])"; }
note() { now "d['session']['retranscription']['note']"; }
press() { tool a11y press "$1"; sleep 0.8; }
shot() { tool a11y snapshot "$1:$shots/$2.png"; sleep 0.3; }
name_speakers() { # nomeia Ana e Bruno na revisão e salva
  tool session review
  wait_state reviewing 20
  tool session review-name:Ana
  tool session review-confirm
  tool session review-next
  tool session review-name:Bruno
  tool session review-confirm
  tool session review-save
}

main() {
  echo "Cópia isolada do Timbro com --fake-session e os motores falsos, macOS $(sw_vers -productVersion)"
  echo "Carga da máquina:$(uptime | sed 's/.*load averages*:/ /')"
  echo

  echo "== A · onde a ação aparece e quais motores =="
  fresh
  launch ok
  check "salva" "record 12"
  check "o painel salvo oferece Transcrever de novo" \
    "[[ \$(now \"(d['controls']['screen'], d['controls']['offersRetranscription'])\") == \"('saved', True)\" ]]"
  check "sem o modelo do Parakeet e com a nuvem desligada, só a Apple" "[[ \"\$(options)\" == apple ]]"
  tool session parakeet-model-present
  check "com o modelo no disco, o Parakeet entra" "[[ \"\$(options)\" == 'apple parakeet' ]]"
  check "com o nome do modelo" \
    "[[ \"\$(now \"d['session']['retranscription']['options'][1]['name']\")\" == 'Parakeet Ultra' ]]"
  defaults write "$suite" processing.cloudTranscription -bool true
  check "nuvem ligada sem o aviso confirmado não é oferecida" "[[ \"\$(options)\" == 'apple parakeet' ]]"
  defaults write "$suite" processing.cloudPrivacyConfirmed -bool true
  check "confirmada e com a chave guardada, a nuvem entra" "[[ \"\$(options)\" == 'apple parakeet cloud' ]]"
  now "'\\n'.join(o['label'] for o in d['session']['retranscription']['options'])" >"$out/A-rotulos.txt"
  cat "$out/A-rotulos.txt" | sed 's/^/     /'
  local before_lines
  before_lines="$(lines)"
  press "controls:Transcrever de novo…"
  check "o botão do painel abre a escolha do motor" \
    "[[ \$(now \"d['controls']['screen']\") == retranscriptionChoice ]]"
  check "com um botão por motor" "[[ \$(now \"len(d['controls']['retranscriptionChoices'])\") == 3 ]]"
  tool dump-accessibility "$work/estados/arvore-escolha.json"
  sleep 0.5
  cp "$work/estados/arvore-escolha.json" "$out/A-arvore-escolha.json"
  shot controls A-escolha-do-motor
  press "controls:Voltar"
  check "Voltar volta ao arquivo salvo" "[[ \$(now \"d['controls']['screen']\") == saved ]]"
  check "abrir a escolha não chama motor nem serviço" \
    "[[ \$(lines) == $before_lines && ! -e '$requests' ]]"
  shot controls A-salvo

  echo
  echo "== B · os nomes dados na revisão passam para o Parakeet, pela janela de revisão =="
  name_speakers
  check "revisão salva na versão 2" "wait_version 2"
  check "o texto da Apple está com os nomes" "grep -q '· Ana\\*\\*' \"\$(md)\" && grep -q '· Bruno\\*\\*' \"\$(md)\""
  tool session review
  wait_state reviewing 20
  press "review:Transcrever de novo…"
  check "a revisão abre a escolha do motor" "[[ \$(now \"d['review']['isChoosingEngine']\") == True ]]"
  shot review B-escolha-na-revisao
  before_lines="$(lines)"
  press "review:$(now "d['session']['retranscription']['options'][1]['label']")"
  check "a nova transcrição começa e o painel mostra o andamento" "wait_state processing 10"
  check "com o motor e o título" \
    "[[ \$(now \"(d['session']['retranscription']['status'], d['session']['retranscription']['engine'])\") == \"('running', 'Parakeet Ultra')\" ]]"
  check "o painel está aberto no andamento" \
    "[[ \$(now \"(d['controls']['isOpen'], d['controls']['screen'])\") == \"(True, 'preparing')\" ]]"
  shot controls B-transcrevendo-de-novo
  tool dump-accessibility "$work/estados/arvore-andamento.json"
  sleep 0.5
  cp "$work/estados/arvore-andamento.json" "$out/B-arvore-andamento.json"
  check "termina na versão 3" "wait_version 3"
  check "o painel diz com qual motor" \
    "[[ \"\$(note)\" == 'Transcrito de novo com o Parakeet Ultra.' ]]"
  check "o Parakeet ouviu as duas faixas, pelo caminho por arquivo" \
    "[[ \"\$(heard $before_lines)\" == 'parakeet ultra microfone.caf;parakeet ultra remota.caf' ]]"
  check "o texto é o do Parakeet" "grep -q 'Bom dia, pessoal' \"\$(md)\" && grep -q 'sexta-feira' \"\$(md)\""
  check "os nomes dados continuam" "grep -q '· Ana\\*\\*' \"\$(md)\" && grep -q '· Bruno\\*\\*' \"\$(md)\""
  check "o arquivo volta a não revisado, na versão 3" \
    "grep -q 'versao: 3' \"\$(md)\" && grep -q 'revisado: false' \"\$(md)\""
  check "o motor congelado na gravação continua a Apple, e o pedido sai do manifesto" \
    "[[ \$(manifest \"(m['instructions']['engine'], 'retranscription' in m, m['state'])\") == \"('apple', False, 'saved')\" ]]"
  cp "$(md)" "$out/B-reuniao.md"
  shot controls B-salvo-com-o-parakeet
  dump b
  python3 -c "import json; d=json.load(open('$work/estados/b.json')); print(json.dumps(d['session']['retranscription'], indent=2, ensure_ascii=False, sort_keys=True))" >"$out/B-dump-state.json"
  now "'\\n'.join(a['text'] for a in d['announcements'][-4:])" >"$out/B-anuncios.txt"
  check "o VoiceOver ouve o começo e o fim" \
    "grep -q 'transcrevendo de novo' '$out/B-anuncios.txt' && grep -qi 'transcrito de novo com o Parakeet Ultra' '$out/B-anuncios.txt'"

  echo
  echo "== C · Cancelar =="
  local sum
  sum="$(hash_md)"
  tool session retranscribe:parakeet
  check "começa" "wait_state processing 10"
  sleep 0.8
  press "controls:Cancelar a nova transcrição"
  check "volta ao arquivo salvo" "wait_version 3 10"
  sleep 7 # o motor falso ainda terminaria; nada dele pode ser gravado
  check "o arquivo não muda" "[[ \$(hash_md) == $sum ]]"
  check "sem nota, sem pedido no manifesto" \
    "[[ -z \"\$(note)\" && \$(manifest \"'retranscription' in m\") == False ]]"
  check "e dá para pedir outra vez" "[[ \"\$(options)\" == 'apple parakeet cloud' ]]"

  echo
  echo "== D · a nuvem não responde: nada muda =="
  tool session cloud-limit
  before_lines="$(lines)"
  tool session retranscribe:cloud
  check "termina com a falha dita" "wait_for \"d['session']['retranscription']['status']\" finished 40"
  echo "     painel: $(note)"
  check "o motivo está no painel" \
    "[[ \"\$(note)\" == 'Não transcrevi de novo na nuvem: A AssemblyAI limitou os pedidos.'*'A anterior continua salva.' ]]"
  check "é uma falha" "[[ \$(now \"d['session']['retranscription']['failed']\") == True ]]"
  check "o arquivo não muda e a versão fica" "[[ \$(hash_md) == $sum ]] && wait_version 3 5"
  check "o motor local não assumiu às escondidas" "[[ \$(lines) == $before_lines ]]"
  shot controls D-nuvem-nao-respondeu

  echo
  echo "== E · a nuvem responde =="
  tool session cloud-ok
  local before
  before="$(asked 'len(r)')"
  before_lines="$(lines)"
  tool session retranscribe:cloud
  check "termina na versão 4" "wait_version 4"
  check "o texto veio da nuvem, com os mesmos nomes" \
    "grep -q 'Nuvem:' \"\$(md)\" && grep -q '· Ana\\*\\*' \"\$(md)\" && grep -q '· Bruno\\*\\*' \"\$(md)\""
  check "o painel diz que foi na nuvem" "[[ \"\$(note)\" == 'Transcrito de novo na nuvem.' ]]"
  check "dois envios" "[[ \$(count POST /v2/upload $before) == 2 ]]"
  check "o motor local não foi usado" "[[ \$(lines) == $before_lines ]]"
  check "as transcrições são apagadas no serviço" \
    "wait_for \"d['cloud']['fake']['kept']\" 0 20 && [[ \$(count DELETE /v2/transcript/ $before) == 2 ]]"
  asked "'\\n'.join(f\"{x['method']} {x['path']} {x['status']}\" for x in r[$before:])" >"$out/E-pedidos.txt"

  echo
  echo "== F · a Apple ouve de novo =="
  before_lines="$(lines)"
  tool session retranscribe:apple
  check "termina na versão 5" "wait_version 5"
  check "o painel diz que foi a Apple" "[[ \"\$(note)\" == 'Transcrito de novo com a Apple.' ]]"
  check "a Apple ouviu as duas faixas" "[[ \"\$(heard $before_lines)\" == *'microfone.caf'*'remota.caf'* ]]"
  check "com os mesmos nomes" "grep -q '· Ana\\*\\*' \"\$(md)\" && grep -q '· Bruno\\*\\*' \"\$(md)\""

  echo
  echo "== G · sem o áudio no disco, a ação some =="
  rm "$(folder)/remota.caf"
  check "nenhum motor é oferecido" "[[ -z \"\$(options)\" ]]"
  tool session retranscribe-choose
  sleep 0.8
  check "o painel salvo perde o link" \
    "[[ \$(now \"(d['controls']['screen'], d['controls']['offersRetranscription'])\") == \"('saved', False)\" ]]"
  before_lines="$(lines)"
  tool session retranscribe:apple
  sleep 1.5
  check "e o pedido é ignorado" "wait_version 5 5 && [[ \$(lines) == $before_lines ]]"
  tool session review
  wait_state reviewing 20
  check "a revisão também não oferece" "[[ \$(now \"len(d['review']['retranscriptionChoices'])\") == 0 ]]"
  quit_app

  echo
  echo "== H · kill -9 no meio, e Continuar =="
  fresh
  launch ok
  tool session parakeet-model-present
  check "salva" "record 12"
  name_speakers
  check "revisão salva" "wait_version 2"
  sum="$(hash_md)"
  tool session retranscribe:parakeet
  check "começa" "wait_state processing 10"
  sleep 1
  check "o manifesto guarda o pedido" \
    "[[ \$(manifest \"(m['state'], m['retranscription']['choice'])\") == \"('processing', 'parakeet')\" ]]"
  echo ">> kill -9 (PID $pid)"
  crash
  KEEP=1 launch ok
  check "ao reabrir, a transcrição interrompida é oferecida" "wait_state interrupted 20"
  check "o painel abre com as duas escolhas" \
    "[[ \$(now \"(d['controls']['isOpen'], d['controls']['screen'])\") == \"(True, 'interrupted')\" ]]"
  now "d['session']['recovery']['message']" >"$out/H-mensagem.txt"
  sed 's/^/     /' "$out/H-mensagem.txt"
  check "a mensagem diz o que aconteceu" \
    "grep -q 'enquanto transcrevia de novo (Parakeet Ultra)' '$out/H-mensagem.txt' && grep -q 'A transcrição anterior continua salva.' '$out/H-mensagem.txt'"
  check "nada mudou no arquivo" "[[ \$(hash_md) == $sum ]]"
  shot controls H-transcricao-interrompida
  press "controls:Continuar"
  check "Continuar termina na versão 3" "wait_version 3"
  check "com o texto do Parakeet e os nomes" \
    "grep -q 'Bom dia, pessoal' \"\$(md)\" && grep -q '· Ana\\*\\*' \"\$(md)\" && grep -q '· Bruno\\*\\*' \"\$(md)\""

  echo
  echo "== I · kill -9 no meio, e Manter a anterior =="
  sum="$(hash_md)"
  tool session retranscribe:apple
  check "a Apple termina na versão 4" "wait_version 4"
  sum="$(hash_md)"
  tool session retranscribe:parakeet
  check "começa" "wait_state processing 10"
  sleep 1
  echo ">> kill -9 (PID $pid)"
  crash
  KEEP=1 launch ok
  check "ao reabrir, a transcrição interrompida é oferecida" "wait_state interrupted 20"
  local sessions
  sessions="$(folder)"
  press "controls:Manter a anterior"
  check "volta ao arquivo salvo, na mesma versão" "wait_version 4 15"
  check "o arquivo não muda" "[[ \$(hash_md) == $sum ]]"
  check "nada é apagado" "[[ -d '$sessions' && -f '$sessions/remota.caf' && -f '$sessions/microfone.caf' ]]"
  check "o manifesto volta a salvo, sem pedido" \
    "[[ \$(manifest \"(m['state'], 'retranscription' in m)\") == \"('saved', False)\" ]]"
  check "e dá para pedir outra vez" "[[ \"\$(options)\" == 'apple parakeet' ]]"
  quit_app

  echo
  echo "== J · kill -9 com o pedido na nuvem, e Continuar =="
  fresh
  launch slow
  check "salva, com a nuvem desligada" "record 12"
  defaults write "$suite" processing.cloudTranscription -bool true
  defaults write "$suite" processing.cloudPrivacyConfirmed -bool true
  tool session retranscribe:cloud
  check "os dois pedidos chegam ao serviço" \
    "for _ in \$(seq 1 60); do [[ \$(count POST /v2/transcript) -ge 2 ]] && break; sleep 0.5; done; [[ \$(count POST /v2/transcript) == 2 ]]"
  sleep 1.5
  check "o painel está na nuvem" \
    "[[ \$(now \"(d['session']['state'], d['session']['step'])\") == \"('processing', 'transcribingInCloud')\" ]]"
  shot controls J-na-nuvem
  echo ">> kill -9 (PID $pid)"
  crash
  before="$(asked 'len(r)')"
  launch ok
  check "ao reabrir, a transcrição interrompida é oferecida" "wait_state interrupted 20"
  tool session recover
  check "Continuar termina" "wait_version 2"
  check "sem envio nem pedido novo" \
    "[[ \$(count POST /v2/upload $before) == 0 && \$(count POST /v2/transcript $before) == 0 ]]"
  check "o arquivo veio da nuvem" "grep -q 'Nuvem:' \"\$(md)\""
  check "os pedidos são apagados" "wait_for \"d['cloud']['fake']['kept']\" 0 20"
  asked "'\\n'.join(f\"{x['method']} {x['path']} {x['status']}\" for x in r[$before:])" >"$out/J-pedidos-depois-da-queda.txt"
  quit_app

  echo
  echo "== K · com a organização ligada, o Claude organiza o texto novo =="
  fresh
  defaults write "$suite" files.organizeWithClaude -bool true
  CLAUDE=ok launch ok
  tool session parakeet-model-present
  check "salva e organizada" "record 12 && wait_for \"d['organization']['status']\" organized 40"
  local calls
  calls="$(now "d['organization']['claude']['calls']")"
  tool session retranscribe:parakeet
  check "a nova transcrição termina" "wait_for \"d['session']['retranscription']['status']\" finished 60"
  check "e é organizada de novo" "wait_for \"d['organization']['status']\" organized 40"
  check "com uma chamada nova ao Claude" "[[ \$(now \"d['organization']['claude']['calls']\") -gt $calls ]]"
  check "o arquivo organizado é o do texto novo" \
    "grep -q 'Resumo inventado' \"\$(md)\" && grep -q 'Bom dia, pessoal' \"\$(md)\" && ! grep -q 'Entendido. Vou revisar o orçamento até sexta\\.' \"\$(md)\""
  cp "$(md)" "$out/K-organizada.md"
  quit_app

  echo
  echo "== K2 · numa reunião organizada, kill -9 no meio e Manter a anterior =="
  fresh
  defaults write "$suite" files.organizeWithClaude -bool true
  CLAUDE=ok launch ok
  tool session parakeet-model-present
  check "salva e organizada" "record 12 && wait_for \"d['organization']['status']\" organized 40"
  cp "$(md)" "$work/organizada.md"
  cp "$(folder)/documento.json" "$work/organizada.json"
  tool session retranscribe:parakeet
  check "começa" "wait_state processing 10"
  sleep 1
  echo ">> kill -9 (PID $pid)"
  crash
  KEEP=1 CLAUDE=ok launch ok
  check "ao reabrir, a transcrição interrompida é oferecida" "wait_state interrupted 20"
  press "controls:Manter a anterior"
  check "volta ao arquivo salvo, na versão organizada" "wait_version 2 15"
  sleep 3 # uma regravação ou uma chamada atrasada apareceria agora
  check "o arquivo organizado fica byte a byte como estava" "cmp -s \"\$(md)\" '$work/organizada.md'"
  check "é o único na pasta de destino" "[[ \$(ls \"$fake\"/Documentos/Reuniões/*.md | wc -l) -eq 1 ]]"
  check "o documento também" "cmp -s \"\$(folder)/documento.json\" '$work/organizada.json'"
  check "o painel continua dizendo que o Claude organizou, sem chamá-lo outra vez" \
    "[[ \$(now \"(d['organization']['status'], d['organization']['claude']['calls'], d['voices']['savedNote'])\") == \"('organized', 0, 'Organizada pelo Claude.')\" ]]"
  shot controls K2-manter-a-anterior
  quit_app

  echo
  echo "== L · nem o log, nem o dump-state, nem os arquivos levam a chave ou o texto =="
  sleep 2
  # Pelo PID: o log unificado dá à cópia o nome do binário de origem.
  local ids
  ids="$(printf ' OR processID == %s' "${pids[@]}")"
  /usr/bin/log show --last 30m --info --debug --style compact \
    --predicate "subsystem == \"com.kauanbarateli.timbro\" AND (${ids# OR })" >"$work/log.txt" 2>/dev/null
  grep -E 'Transcrever de novo|transcrição de novo|retranscri' "$work/log.txt" \
    | sed -E 's/^[0-9-]+ [0-9:.]+ +[A-Za-z]+ +[A-Za-z0-9]+\[[0-9a-f:]+\] //' | sed -E 's/[0-9]+([.,][0-9]+)? (s|KB)/N \2/g' \
    | sort | uniq -c >"$out/L-log.txt"
  cat "$out/L-log.txt"
  check "o log registra a nova transcrição" "grep -q 'Transcrever de novo' '$out/L-log.txt'"
  check "nenhuma linha leva a chave" "! grep -q '$key' '$work/log.txt'"
  # "Nuvem: " é o começo das linhas de metadados da nuvem; o texto do serviço falso segue em
  # minúscula.
  check "nenhuma linha leva o texto das falas nem os nomes" \
    "! grep -Eq 'Bom dia|orçamento|sexta|Nuvem: (bom|preciso|vou|entendido)|Resumo inventado|· Ana|Bruno' '$work/log.txt'"
  check "nenhum dump-state leva a chave" "! grep -rq '$key' '$work/estados'"
  check "todo controle da escolha e do andamento tem rótulo" \
    "python3 '$here/../19/arvore.py' unlabeled '$out/A-arvore-escolha.json' controls && python3 '$here/../19/arvore.py' unlabeled '$out/B-arvore-andamento.json' controls"
  check "nenhum arquivo nem preferência leva a chave" \
    "! grep -rq '$key' '$fake' && ! defaults read '$suite' 2>/dev/null | grep -q '$key'"

  echo
  echo "== M · capturas =="
  mkdir -p "$work/render/painel" "$work/render/revisao"
  env TIMBRO_FAKE_FOLDER="$work/falso-render" TIMBRO_BRIDGE_SOCKET="$work/render.sock" \
    "$app" --fake-session --preferences-suite "$suite" --render-states "$work/render/painel" >/dev/null 2>&1
  env TIMBRO_FAKE_FOLDER="$work/falso-render" TIMBRO_BRIDGE_SOCKET="$work/render.sock" \
    "$app" --fake-session --preferences-suite "$suite" --render-review "$work/render/revisao" >/dev/null 2>&1
  find "$work/render/painel" -name '27*.png' -exec cp {} "$shots/" \;
  find "$work/render/revisao" -name '*transcrever-de-novo*.png' -exec cp {} "$shots/" \;
  ls "$shots" | sed 's/^/     /'
  check "as telas do painel saem do --render-states" "[[ \$(ls '$shots'/27*.png | wc -l) -ge 9 ]]"
  check "a da revisão sai do --render-review" "ls '$shots'/*transcrever-de-novo.png"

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
