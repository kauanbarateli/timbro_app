#!/bin/bash
# Ticket 25: o Timbro aberto do zero, como em quem acabou de instalar. O app de verdade (build
# Debug, sem `--fake-session`) com:
# - pasta pessoal descartável (`HOME` e `CFFIXED_USER_HOME`, que é o que o Foundation lê), com um
#   Claude Desktop e um `claude` de mentira dentro dela;
# - preferências num conjunto novo (`--preferences-suite`), que também troca o item de início e o
#   conector pelos descartáveis;
# - socket próprio, nenhum som e nenhuma janela trazida para a frente (`settings tab`);
# - cópia isolada (outro executável, outro identificador e outro prefixo de depuração), para não
#   cruzar notificações com um Timbro aberto.
# Nada do que é de quem usa o Mac é lido para a tela nem alterado: o fim confere que o manifesto da
# ponte e as preferências do Timbro de verdade ficaram como estavam.
#
#   A  aberto de uma pasta Downloads: destino Documentos/Reuniões, organização desligada,
#      Integrações com **Instalar ponte** e o conector, e o aviso para mover para Aplicativos
#   B  a escolha guardada vale ao reabrir
#   C  aberto de uma cópia isolada pelo macOS (um caminho com `AppTranslocation`, imitado): o aviso,
#      **Instalar ponte** desligado e recusado
#   D  o app que está no `site/downloads/Timbro.zip` abre do zero (é Release, sem ganchos: só se
#      confere que fica aberto, atende a ponte no socket do teste e não registra nada sozinho)
#
# Precisa do `make build` de agora e, para D, do `make release`.
#
#   docs/evidencias/25/verificar-do-zero.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/do-zero"
work="$(cd "$(mktemp -d /tmp/timbro-t25.XXXXXX)" && pwd -P)"
home="$work/home"
name="TimbroT25"
bundle_id="com.kauanbarateli.timbro.t25z"
prefix="timbro.t25zr." # mesmo comprimento de "timbro.debug."
suite="com.kauanbarateli.timbro.t25-do-zero-$$"
release_zip="$root/site/downloads/Timbro.zip"
release_id="com.kauanbarateli.timbro.t25r" # o Release não aceita --preferences-suite
real_home="$(python3 -I -c 'import os, pwd; print(pwd.getpwuid(os.getuid()).pw_dir)')"
pid=""
failures=0

stop_app() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; pid=""; fi
}
cleanup() {
  stop_app
  for domain in "$suite" "$bundle_id" "$release_id"; do
    defaults delete "$domain" >/dev/null 2>&1 || true
    rm -f "$real_home/Library/Preferences/$domain.plist"
  done
  rm -rf "$work"
}
trap cleanup EXIT

# O que existe de verdade, para conferir no fim que nada mudou. Só o resumo, nunca o conteúdo.
real_state() {
  cksum <"$real_home/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.json" \
    2>/dev/null || echo "sem manifesto"
  defaults export com.kauanbarateli.timbro - 2>/dev/null | cksum
  ls -d "$real_home/Library/Application Support/Timbro/Conector" 2>/dev/null || echo "sem conector"
}

swap_prefix() { # swap_prefix <origem> <destino>
  python3 -I - "$1" "$2" "$prefix" <<'PY'
import sys
data = open(sys.argv[1], "rb").read()
old, new = b"timbro.debug.", sys.argv[3].encode()
if old not in data or len(old) != len(new):
    sys.exit(f"não consegui trocar o prefixo de depuração em {sys.argv[1]}")
open(sys.argv[2], "wb").write(data.replace(old, new))
PY
}

# install_copy <pasta>: a cópia isolada do app dentro da pasta; escreve o executável dela.
install_copy() {
  mkdir -p "$1" && ditto "$built" "$1/$name.app" || return 1
  local copy="$1/$name.app"
  mv "$copy/Contents/MacOS/Timbro" "$copy/Contents/MacOS/$name" || return 1
  plutil -replace CFBundleExecutable -string "$name" "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleIdentifier -string "$bundle_id" "$copy/Contents/Info.plist" || return 1
  swap_prefix "$copy/Contents/MacOS/$name" "$copy/Contents/MacOS/$name" || return 1
  codesign --force --sign - "$copy" >/dev/null 2>&1 || return 1
  echo "$copy/Contents/MacOS/$name"
}

start_app() { # start_app <executável> [argumentos]
  env -i HOME="$home" CFFIXED_USER_HOME="$home" USER="$USER" TMPDIR="${TMPDIR:-/tmp}" \
    PATH=/usr/bin:/bin:/usr/sbin:/sbin SHELL=/bin/sh \
    TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_CONNECTOR_HOME="$home" \
    "$@" >>"$work/app.log" 2>&1 &
  pid=$!
  sleep 3
  kill -0 "$pid" 2>/dev/null || { echo "  FALHOU  o app não ficou aberto"; cat "$work/app.log"; exit 1; }
}

tool() { "$work/gancho" "$@"; }
dump() { # dump <nome>: o estado inteiro fica na pasta de trabalho; a evidência leva só o que importa.
  rm -f "$work/estados/$1.json"
  tool dump-state "$work/estados/$1.json"
  for _ in $(seq 1 20); do [[ -s "$work/estados/$1.json" ]] && break; sleep 0.25; done
  python3 -I - "$work/estados/$1.json" "$out/$1.json" "$work" <<'PY'
import json, sys
source, target, work = sys.argv[1:4]
settings = json.load(open(source))["settings"]
model, integrations = settings["model"], settings["integrations"]
claude = integrations["claude"]
keep = lambda d, keys: {key: d[key] for key in keys if key in d}
kept = {
    "tab": settings["tab"],
    "model": keep(model, ["destinationFolder", "effectiveDestination", "destinationLabel",
                          "organizeWithClaude", "claudeCode", "keepAudio", "ownName", "termsText"]),
    "stored": keep(settings["stored"], ["destinationFolder", "organizeWithClaude", "ownName", "terms"]),
    "integrations": keep(integrations, ["status", "statusDetail", "message", "messageIsError",
                                        "canInstall", "canRemove", "placeAdvice", "checks"]),
    "claude": keep(claude, ["throwaway", "harness", "desktop", "code", "canInstallDesktop",
                            "canInstallCode", "canRemove"]),
}
# O app escreve /tmp onde o shell resolve /private/tmp.
text = json.dumps(kept, ensure_ascii=False, indent=2, sort_keys=True)
for form in (work, work[len("/private"):]):
    text = text.replace(form, "$TRABALHO")
open(target, "w").write(text + "\n")
PY
}
check() { # check <descrição> <estado> <expressão python sobre m, s, i e c>
  if [[ "$(python3 -I -c "
import json
from os.path import realpath as real
from unicodedata import normalize
nfc = lambda text: normalize('NFC', text)  # o macOS devolve caminhos com os acentos separados
d = json.load(open('$work/estados/$2.json'))['settings']
m, s, i, c = d['model'], d['stored'], d['integrations'], d['integrations']['claude']
home = '$home'
print(bool($3))" 2>&1)" == "True" ]]; then
    echo "  ok      $1"
  else
    echo "  FALHOU  $1"
    failures=$((failures + 1))
  fi
}
check_command() { # check_command <descrição> <comando>
  if eval "$2" >/dev/null 2>&1; then echo "  ok      $1"; else echo "  FALHOU  $1"; failures=$((failures + 1)); fi
}
tab() { # tab <aba>: escolhe a aba sem mostrar a janela e relê o estado.
  tool settings tab "$1"
  sleep 0.5
  tool settings claude-refresh
  sleep 1
}
shot() { # shot <arquivo>: a aba atual inteira.
  tool settings snapshot-tall "$out/telas/$1.png"
  sleep 1
}

[[ -x "$built/Contents/MacOS/Timbro" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out/telas" "$work/estados" "$home/Applications/Claude.app" "$home/.local/bin"
cat >"$home/.local/bin/claude" <<'SH'
#!/bin/sh
[ "$1 $2" = "auth status" ] && echo '{"loggedIn": false}'
exit 0
SH
chmod 755 "$home/.local/bin/claude"
swap_prefix "$here/../01/timbro-debug.swift" "$work/gancho.swift" || exit 1
swiftc "$work/gancho.swift" -o "$work/gancho" 2>/dev/null || exit 1
from_downloads="$(install_copy "$home/Downloads")" || exit 1
isolated="$(install_copy "$work/AppTranslocation/6F1A2B3C-0000-4000-8000-000000000000/d")" || exit 1
real_state >"$work/real-antes.txt"
manifest="$home/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.json"

main() {
  echo "Timbro (build Debug), macOS $(sw_vers -productVersion); pasta pessoal e preferências descartáveis"
  echo
  echo "== A. do zero, aberto de Downloads =="
  # Um manifesto de outra origem na pasta descartável: se o app o enxerga, ele lê essa pasta, e não a
  # de quem usa o Mac. Só então os botões da ponte são acionados.
  mkdir -p "$(dirname "$manifest")"
  echo '{"name":"com.kauanbarateli.timbro","description":"Marca do teste","path":"/usr/bin/true","type":"stdio","allowed_extensions":["teste@exemplo"]}' \
    >"$manifest"
  start_app "$from_downloads" --preferences-suite "$suite"
  tab integracoes
  dump 0-marca
  check "o app lê a ponte na pasta pessoal descartável" 0-marca "'Marca do teste' in i['statusDetail']"
  if [[ $failures -ne 0 ]]; then echo "Abortado: não mexo na ponte sem essa prova."; return 1; fi
  rm "$manifest"
  rm -rf "$home/Library/Application Support/Mozilla"

  tab integracoes
  dump 1-do-zero
  check "destino padrão: Documentos/Reuniões da pasta pessoal, sem nada guardado" 1-do-zero \
    "m['destinationFolder']=='' and s['destinationFolder']=='' and nfc(real(m['effectiveDestination']))==nfc(real(home+'/Documents/Reuniões')) and nfc(m['destinationLabel'])=='Documentos / Reuniões'"
  check "Organizar com o Claude desligado" 1-do-zero "not m['organizeWithClaude'] and not s['organizeWithClaude']"
  check_command "e a preferência não foi gravada" "! defaults read '$suite' files.organizeWithClaude"
  check "sem nome nem termos de ninguém" 1-do-zero "m['ownName']=='' and m['termsText']=='' and s['ownName']=='' and not s['terms']"
  check_command "nenhum caminho da pasta pessoal de quem usa o Mac no estado" \
    "! grep -qF '$real_home' '$work/estados/1-do-zero.json'"
  check "Integrações: ponte não instalada, com Instalar ponte ligado" 1-do-zero \
    "i['statusDetail']=='notInstalled' and i['canInstall'] and not i['canRemove']"
  check "Integrações: o conector para o Claude, com os dois botões ligados" 1-do-zero \
    "c['throwaway'] and c['harness']=='Não instalado' and c['canInstallDesktop'] and c['canInstallCode']"
  check "fora de Aplicativos: diz para mover antes de instalar a ponte" 1-do-zero \
    "i['placeAdvice'].startswith('Antes de instalar a ponte, mova o Timbro para Aplicativos')"
  shot 1-integracoes-de-downloads
  tab arquivos
  shot 1-arquivos-do-zero
  tab organizacao
  shot 1-organizacao-do-zero

  tool settings bridge-install
  sleep 1
  dump 2-ponte-instalada
  check "Instalar ponte funciona fora de Aplicativos, na pasta descartável" 2-ponte-instalada \
    "i['canRemove'] and not i['messageIsError']"
  check_command "o manifesto aponta para a cópia na pasta descartável" \
    "python3 -I -c \"import json, os; assert os.path.realpath(json.load(open('$manifest'))['path'])=='$home/Library/Application Support/Timbro/bin/timbro-bridge'\""
  tool settings bridge-remove
  sleep 1
  dump 3-ponte-removida
  check "Remover volta a não instalada" 3-ponte-removida "i['statusDetail']=='notInstalled'"

  echo
  echo "== B. a escolha guardada continua valendo =="
  tool settings organize on
  sleep 1
  check_command "ligada, fica guardada no conjunto de preferências do teste" \
    "[[ \"\$(defaults read '$suite' files.organizeWithClaude)\" == 1 ]]"
  stop_app
  start_app "$from_downloads" --preferences-suite "$suite"
  tab organizacao
  dump 4-reaberto-ligado
  check "ligada pela pessoa, continua ligada ao reabrir" 4-reaberto-ligado \
    "m['organizeWithClaude'] and s['organizeWithClaude']"
  tool settings organize off
  sleep 1
  stop_app
  start_app "$from_downloads" --preferences-suite "$suite"
  tab organizacao
  dump 5-reaberto-desligado
  check "e desligada continua desligada" 5-reaberto-desligado \
    "not m['organizeWithClaude'] and not s['organizeWithClaude']"
  stop_app

  echo
  echo "== C. aberto de uma cópia isolada pelo macOS =="
  start_app "$isolated" --preferences-suite "$suite"
  tab integracoes
  dump 6-copia-isolada
  check "o aviso diz que o macOS isolou a cópia e para mover para Aplicativos" 6-copia-isolada \
    "i['placeAdvice'].startswith('O macOS abriu o Timbro numa cópia isolada') and 'Aplicativos' in i['placeAdvice']"
  check "Instalar ponte desligado" 6-copia-isolada "not i['canInstall']"
  tool settings bridge-install
  sleep 1
  dump 7-recusada
  check "e a instalação é recusada, com o motivo" 7-recusada \
    "i['messageIsError'] and 'Aplicativos' in i['message'] and i['statusDetail']=='notInstalled'"
  check_command "nenhum manifesto nem cópia da ponte nasceu" \
    "[[ ! -e '$manifest' && ! -e '$home/Library/Application Support/Timbro/bin/timbro-bridge' ]]"
  shot 6-integracoes-copia-isolada
  stop_app

  echo
  echo "== D. o app que está no Timbro.zip =="
  check_command "o zip existe (make release)" "[[ -f '$release_zip' ]]"
  local shipped="$home/Downloads/zip/Timbro.app"
  mkdir -p "$home/Downloads/zip" && ditto -x -k "$release_zip" "$home/Downloads/zip"
  check_command "a assinatura do app que sai do zip confere" "codesign --verify --deep --strict '$shipped'"
  # Outro identificador, para as preferências serem novas; o executável é o do zip.
  plutil -replace CFBundleIdentifier -string "$release_id" "$shipped/Contents/Info.plist"
  codesign --force --sign - "$shipped" >/dev/null 2>&1
  rm -f "$work/ponte.sock"
  start_app "$shipped/Contents/MacOS/Timbro"
  sleep 3
  check_command "continua aberto depois de 6 s" "kill -0 $pid"
  check_command "atende a ponte no socket do teste" "[[ -S '$work/ponte.sock' ]]"
  check_command "não registra nada no Firefox sozinho" "[[ ! -e '$manifest' ]]"
  stop_app

  echo
  echo "== o que é de quem usa o Mac ficou como estava =="
  real_state >"$work/real-depois.txt"
  check_command "manifesto da ponte, preferências e conector de verdade sem mudança" \
    "cmp -s '$work/real-antes.txt' '$work/real-depois.txt'"

  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main >"$work/resultado.txt" 2>&1
status=$?
sed "s|$work|\$TRABALHO|g; s|${work#/private}|\$TRABALHO|g; s|$real_home|\$HOME|g" "$work/resultado.txt" >"$out/resultado.txt"
cat "$out/resultado.txt"
exit "$status"
