#!/bin/bash
# Exercita **Remover**, **Testar** e **Instalar ponte** da janela de Configurações no app de verdade
# e no host instalado desta máquina: ele apaga o manifesto e a cópia do `timbro-bridge` e os
# instala de novo, pelos mesmos botões. No fim o host fica instalado e funcionando (o script confere
# o manifesto e a cópia). Depois, rode o e2e da ponte (`node App/Scripts/e2e/run-ponte.mjs`).
#
# O app roda com `--fake-session`, num socket só dele (TIMBRO_BRIDGE_SOCKET, que o instalador e o
# **Testar** também respeitam) e com preferências à parte. Só encerra o processo que iniciou.
#
#   docs/evidencias/18/verificar-ponte.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
bundle="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
app="$bundle/Contents/MacOS/Timbro"
out="$here/ponte-real"
work="$(mktemp -d)"
suite="com.kauanbarateli.timbro.t18-ponte"
manifest="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.json"
copy="$HOME/Library/Application Support/Timbro/bin/timbro-bridge"
pid=""
failures=0

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

if pgrep -f "Timbro.app/Contents/MacOS/Timbro" >/dev/null; then
  echo "Já existe um Timbro aberto. Feche-o antes, para ele não receber os comandos de teste." >&2
  exit 1
fi
[[ -x "$app" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out"
swiftc "$here/../01/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null
defaults delete "$suite" 2>/dev/null || true

tool() { "$work/timbro-debug" "$@"; }
dump() { tool dump-state "$out/$1.json"; sleep 0.6; }
field() { python3 -c "import json; d=json.load(open('$out/$1.json')); print($2)"; }
check() { # check <descrição> <estado> <expressão python sobre d>
  if [[ "$(field "$2" "bool($3)" 2>&1)" == "True" ]]; then
    echo "  ok      $1"
  else
    echo "  FALHOU  $1"
    failures=$((failures + 1))
  fi
}
check_file() {
  if eval "$2" >/dev/null 2>&1; then echo "  ok      $1"; else echo "  FALHOU  $1"; failures=$((failures + 1)); fi
}
S="d['settings']['integrations']"

main() {
  echo "Timbro (build Debug), macOS $(sw_vers -productVersion)"
  echo "Manifesto: ${manifest/#$HOME/~}"
  echo "Cópia:     ${copy/#$HOME/~}"
  echo
  echo "== antes =="
  if [[ -f "$manifest" ]]; then
    echo "  manifesto de antes: $(python3 -c "import json; m=json.load(open('$manifest')); print(m['description'], '→', m['path'].replace('$HOME','~'))")"
  else
    echo "  sem manifesto"
  fi

  TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  sleep 2.5
  tool settings open integracoes; sleep 0.8
  dump 0-aberta
  check "a janela abre na seção Integrações e lê o disco" 0-aberta "d['settings']['section']=='integrations' and d['settings']['isOpen']"

  echo
  echo "== Remover =="
  tool settings bridge-remove; sleep 0.8
  dump 1-removida
  check "o estado vira Não instalada" 1-removida "$S['status']=='Não instalada'"
  check "a mensagem diz que a ponte foi removida" 1-removida "'removida' in $S['message'] and not $S['messageIsError']"
  check_file "o manifesto e a cópia do executável saíram do disco" "[[ ! -e '$manifest' && ! -e '$copy' ]]"
  check "Remover fica desligado, sem nada para remover" 1-removida "not $S['canRemove']"
  tool settings snapshot "$out/1-sem-ponte.png"; sleep 0.6

  echo
  echo "== Testar sem ponte =="
  tool settings bridge-test; sleep 1.2
  dump 2-testada-sem-ponte
  check "o manifesto reprova" 2-testada-sem-ponte "[c for c in $S['checks'] if c['name']=='Manifesto'][0]['passed']==False"
  check "o executável reprova" 2-testada-sem-ponte "[c for c in $S['checks'] if c['name']=='Executável'][0]['passed']==False"
  check "o socket do app responde" 2-testada-sem-ponte "[c for c in $S['checks'] if c['name']=='Socket'][0]['passed']==True"

  echo
  echo "== Instalar ponte =="
  tool settings bridge-install; sleep 1
  dump 3-instalada
  check "o estado vira Instalada" 3-instalada "$S['status']=='Instalada' and not $S['messageIsError']"
  check_file "o manifesto é do Timbro, aponta para a cópia e aceita a extensão" \
    "python3 -c \"import json; m=json.load(open('$manifest')); assert m['name']=='com.kauanbarateli.timbro' and m['description']=='Ponte do Timbro' and m['path']=='$copy' and m['type']=='stdio' and m['allowed_extensions']==['timbro@kauanbarateli']\""
  check_file "a cópia é igual ao timbro-bridge do app e executável" \
    "cmp -s '$bundle/Contents/Helpers/timbro-bridge' '$copy' && [[ -x '$copy' ]]"
  check_file "a cópia não está em Mesa, Documentos ou Downloads" "[[ '$copy' != '$HOME/Desktop/'* && '$copy' != '$HOME/Documents/'* && '$copy' != '$HOME/Downloads/'* ]]"

  echo
  echo "== Testar com a ponte instalada =="
  tool settings bridge-test; sleep 1.2
  dump 4-testada
  check "as três verificações passam" 4-testada "len($S['checks'])==3 and all(c['passed'] for c in $S['checks'])"
  tool settings snapshot "$out/4-instalada-e-testada.png"; sleep 0.6

  echo
  echo "== Instalar de novo (repetir não quebra) =="
  tool settings bridge-install; sleep 1
  dump 5-reinstalada
  check "continua Instalada" 5-reinstalada "$S['status']=='Instalada' and not $S['messageIsError']"
  check_file "a cópia continua igual e sem arquivo temporário" \
    "cmp -s '$bundle/Contents/Helpers/timbro-bridge' '$copy' && [[ ! -e '$copy.novo' ]]"

  echo
  echo "== depois =="
  echo "  host instalado: $(python3 -c "import json; m=json.load(open('$manifest')); print(m['description'], '→', m['path'].replace('$HOME','~'))")"
  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main > "$out/resultado.txt" 2>&1
status=$?
cat "$out/resultado.txt"
exit "$status"
