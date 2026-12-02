#!/usr/bin/env bash
# Testa install-host.sh e uninstall-host.sh num HOME descartável. Não toca no seu HOME de verdade.
set -uo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/timbro-host-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home"
mkdir -p "$HOME"

FALSO="$TMP/timbro-bridge"
printf '#!/bin/sh\nexit 0\n' > "$FALSO"
chmod +x "$FALSO"

SUPORTE="$HOME/Library/Application Support/Timbro"
BINARIO="$SUPORTE/bin/timbro-bridge"
MANIFESTO="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.json"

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

echo
if [ "$falhas" -eq 0 ]; then echo "host: tudo certo"; else echo "host: $falhas falha(s)"; exit 1; fi
