#!/usr/bin/env bash
# Testa install-host.sh e uninstall-host.sh num HOME descartável. Não toca no seu HOME de verdade.
set -uo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/timbro-host-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home"
# Os navegadores "deste Mac" são os apps de mentira que o teste puser aqui ou em $HOME/Applications.
export TIMBRO_APPLICATIONS_DIR="$TMP/Aplicativos"
mkdir -p "$HOME" "$TIMBRO_APPLICATIONS_DIR"

FALSO="$TMP/timbro-bridge"
printf '#!/bin/sh\nexit 0\n' > "$FALSO"
chmod +x "$FALSO"

SUPORTE="$HOME/Library/Application Support/Timbro"
BINARIO="$SUPORTE/bin/timbro-bridge"
MANIFESTO="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.json"
DO_CHROME="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts/com.kauanbarateli.timbro.json"
DO_CHROMIUM="$HOME/Library/Application Support/Chromium/NativeMessagingHosts/com.kauanbarateli.timbro.json"
ORIGEM_CHROME="chrome-extension://iheikmjgdpnljaikoanlfnlngmmhdglk/"
# do_chrome <manifesto>: é o do Timbro, aponta para a cópia e autoriza só a origem da extensão.
do_chrome() {
  python3 -c "import json,sys; m=json.load(open(sys.argv[1])); assert m['name']=='com.kauanbarateli.timbro' and m['description']=='Ponte do Timbro' and m['path']==sys.argv[2] and m['type']=='stdio' and m['allowed_origins']==[sys.argv[3]] and 'allowed_extensions' not in m" "$1" "$BINARIO" "$ORIGEM_CHROME" 2>/dev/null
}

falhas=0
ok() { echo "  ok    $1"; }
falha() { echo "  FALHA $1"; falhas=$((falhas + 1)); }
espera() { if eval "$2"; then ok "$1"; else falha "$1"; fi; }

echo "install-host em HOME vazio"
"$AQUI/install-host.sh" "$FALSO" > "$TMP/saida" 2>&1
codigo=$?
espera "instala sem erro" "[ $codigo -eq 0 ]"
espera "copia o executável para Application Support/Timbro/bin" "[ -x '$BINARIO' ]"
espera "o executável não está em Desktop, Documentos nem Downloads" "! case '$BINARIO' in */Desktop/*|*/Documents/*|*/Downloads/*) true;; *) false;; esac"
espera "o manifesto aponta para o executável copiado" "grep -q '\"path\": \"$BINARIO\"' '$MANIFESTO'"
espera "o manifesto aceita só a extensão do Timbro" "grep -q '\"allowed_extensions\": \\[\"timbro@kauanbarateli\"\\]' '$MANIFESTO'"
espera "o manifesto é JSON válido" "python3 -c 'import json,sys; json.load(open(sys.argv[1]))' '$MANIFESTO'"
espera "o nome do host é com.kauanbarateli.timbro" "grep -q '\"name\": \"com.kauanbarateli.timbro\"' '$MANIFESTO'"
espera "sem Chrome nem Chromium no Mac, não cria as pastas deles" "[ ! -e '$HOME/Library/Application Support/Google' ] && [ ! -e '$HOME/Library/Application Support/Chromium' ]"

echo "reinstalar"
"$AQUI/install-host.sh" "$FALSO" > "$TMP/saida" 2>&1
codigo=$?
espera "reinstala o que ele mesmo instalou" "[ $codigo -eq 0 ] && [ -f '$MANIFESTO' ]"

echo "reconhece o manifesto que o Instalar ponte do app grava (JSONEncoder, outra formatação)"
cat > "$MANIFESTO" <<JSON
{
  "allowed_extensions" : [
    "timbro@kauanbarateli"
  ],
  "description" : "Ponte do Timbro",
  "name" : "com.kauanbarateli.timbro",
  "path" : "$BINARIO",
  "type" : "stdio"
}
JSON
"$AQUI/install-host.sh" "$FALSO" > "$TMP/saida" 2>&1
codigo=$?
espera "reinstala sobre o manifesto do app" "[ $codigo -eq 0 ] && grep -q '\"path\": \"$BINARIO\"' '$MANIFESTO'"
cat > "$MANIFESTO" <<JSON
{
  "allowed_extensions" : [
    "timbro@kauanbarateli"
  ],
  "description" : "Ponte do Timbro",
  "name" : "com.kauanbarateli.timbro",
  "path" : "$BINARIO",
  "type" : "stdio"
}
JSON
"$AQUI/uninstall-host.sh" > /dev/null 2>&1
espera "uninstall-host remove o manifesto do app" "[ ! -e '$MANIFESTO' ]"
"$AQUI/install-host.sh" "$FALSO" > /dev/null 2>&1

echo "substitui o host de TESTE do ticket 12"
"$AQUI/uninstall-host.sh" > /dev/null 2>&1
mkdir -p "$SUPORTE/ext-test"
touch "$SUPORTE/ext-test/timbro-spike-host"
cat > "$MANIFESTO" <<JSON
{ "name": "com.kauanbarateli.timbro", "description": "Timbro: host de TESTE do ticket 12 (o app de verdade não está instalado)", "path": "$SUPORTE/ext-test/timbro-spike-host", "type": "stdio", "allowed_extensions": ["timbro@kauanbarateli"] }
JSON
"$AQUI/install-host.sh" "$FALSO" > "$TMP/saida" 2>&1
codigo=$?
espera "troca o manifesto de teste" "[ $codigo -eq 0 ] && grep -q '\"path\": \"$BINARIO\"' '$MANIFESTO'"
espera "apaga a pasta ext-test que ficou sem uso" "[ ! -e '$SUPORTE/ext-test' ]"

echo "recusa um manifesto desconhecido"
"$AQUI/uninstall-host.sh" > /dev/null 2>&1
cat > "$MANIFESTO" <<JSON
{ "name": "com.kauanbarateli.timbro", "description": "Ponte do Timbro", "path": "/Applications/Timbro.app/Contents/Helpers/timbro-bridge", "type": "stdio", "allowed_extensions": ["timbro@kauanbarateli"] }
JSON
antes="$(cat "$MANIFESTO")"
"$AQUI/install-host.sh" "$FALSO" > "$TMP/saida" 2>&1
codigo=$?
espera "sai com erro" "[ $codigo -ne 0 ]"
espera "não mexe no manifesto" "[ \"\$(cat '$MANIFESTO')\" = \"\$antes\" ]"
espera "não copia o executável" "[ ! -e '$BINARIO' ]"
espera "diz por que recusou" "grep -q 'Não vou sobrescrever' '$TMP/saida'"

echo "uninstall-host"
"$AQUI/uninstall-host.sh" > "$TMP/saida" 2>&1
espera "mantém o manifesto desconhecido" "[ \"\$(cat '$MANIFESTO')\" = \"\$antes\" ]"
rm "$MANIFESTO"
"$AQUI/install-host.sh" "$FALSO" > /dev/null 2>&1
mkdir -p "$SUPORTE/Sessoes"
touch "$SUPORTE/Sessoes/guardar"
"$AQUI/uninstall-host.sh" > /dev/null 2>&1
espera "remove o manifesto e o executável que instalou" "[ ! -e '$MANIFESTO' ] && [ ! -e '$BINARIO' ]"
espera "não apaga as sessões do app" "[ -f '$SUPORTE/Sessoes/guardar' ]"
"$AQUI/uninstall-host.sh" > /dev/null 2>&1
codigo=$?
espera "rodar de novo não falha" "[ $codigo -eq 0 ]"

echo "com o Chrome e o Chromium no Mac"
limpa() { rm -rf "$HOME" "$TIMBRO_APPLICATIONS_DIR"; mkdir -p "$HOME" "$TIMBRO_APPLICATIONS_DIR"; }
limpa
mkdir -p "$TIMBRO_APPLICATIONS_DIR/Google Chrome.app" "$HOME/Applications/Chromium.app"
"$AQUI/install-host.sh" "$FALSO" > "$TMP/saida" 2>&1
codigo=$?
espera "instala sem erro" "[ $codigo -eq 0 ]"
espera "registra o Firefox como antes" "grep -q '\"allowed_extensions\": \[\"timbro@kauanbarateli\"\]' '$MANIFESTO'"
espera "registra o Chrome com a origem da extensão" "do_chrome '$DO_CHROME'"
espera "registra o Chromium com a origem da extensão" "do_chrome '$DO_CHROMIUM'"
espera "o ID é o do manifesto do Chrome" "python3 -c \"import base64,hashlib,json,sys; d=hashlib.sha256(base64.b64decode(json.load(open(sys.argv[1]))['key'])).hexdigest()[:32]; assert 'chrome-extension://'+''.join(chr(97+int(c,16)) for c in d)+'/'==sys.argv[2]\" '$AQUI/../../Extension/manifests/chrome.json' '$ORIGEM_CHROME'"
espera "não deixa manifesto temporário" "[ ! -e '$DO_CHROME.novo' ] && [ ! -e '$DO_CHROMIUM.novo' ]"
"$AQUI/install-host.sh" "$FALSO" > "$TMP/saida" 2>&1
codigo=$?
espera "reinstala por cima do que instalou" "[ $codigo -eq 0 ]"
"$AQUI/uninstall-host.sh" > "$TMP/saida" 2>&1
espera "uninstall-host remove os três e o executável" "[ ! -e '$MANIFESTO' ] && [ ! -e '$DO_CHROME' ] && [ ! -e '$DO_CHROMIUM' ] && [ ! -e '$BINARIO' ]"

echo "um Chrome já aberto, mesmo sem o app nas pastas de aplicativos"
limpa
mkdir -p "$HOME/Library/Application Support/Google/Chrome"
echo '{}' > "$HOME/Library/Application Support/Google/Chrome/Local State"
"$AQUI/install-host.sh" "$FALSO" > "$TMP/saida" 2>&1
espera "registra o Chrome e não o Chromium" "do_chrome '$DO_CHROME' && [ ! -e '$DO_CHROMIUM' ]"

echo "recusa um manifesto desconhecido no Chrome, sem mexer em nada"
limpa
mkdir -p "$TIMBRO_APPLICATIONS_DIR/Google Chrome.app" "$(dirname "$DO_CHROME")"
echo '{ "name": "com.kauanbarateli.timbro", "description": "outra ponte", "path": "/opt/outra", "type": "stdio" }' > "$DO_CHROME"
antes="$(cat "$DO_CHROME")"
"$AQUI/install-host.sh" "$FALSO" > "$TMP/saida" 2>&1
codigo=$?
espera "sai com erro e diz por quê" "[ $codigo -ne 0 ] && grep -q 'Não vou sobrescrever' '$TMP/saida'"
espera "não mexe no manifesto alheio" "[ \"\$(cat '$DO_CHROME')\" = \"\$antes\" ]"
espera "não copia o executável nem registra o Firefox" "[ ! -e '$BINARIO' ] && [ ! -e '$MANIFESTO' ]"

echo "manifesto desconhecido de um navegador que não está no Mac"
rmdir "$TIMBRO_APPLICATIONS_DIR/Google Chrome.app"
"$AQUI/install-host.sh" "$FALSO" > "$TMP/saida" 2>&1
codigo=$?
espera "instala no Firefox e deixa o outro como está" "[ $codigo -eq 0 ] && [ -f '$MANIFESTO' ] && [ \"\$(cat '$DO_CHROME')\" = \"\$antes\" ]"
"$AQUI/uninstall-host.sh" > "$TMP/saida" 2>&1
espera "uninstall-host também o mantém" "[ \"\$(cat '$DO_CHROME')\" = \"\$antes\" ] && grep -q 'Mantido' '$TMP/saida' && [ ! -e '$MANIFESTO' ]"

echo
if [ "$falhas" -eq 0 ]; then echo "host: tudo certo"; else echo "host: $falhas falha(s)"; exit 1; fi
