#!/usr/bin/env bash
# Testa install-app.sh e uninstall-app.sh (make install e make uninstall) num destino descartável:
# TIMBRO_APPLICATIONS_DIR troca /Applications por uma pasta temporária, e HOME por outra. Não toca
# no /Applications nem no HOME de verdade (o fim do teste confere que o manifesto e o app de
# verdade ficaram como estavam). O app copiado é um .app falso, só com o que o script lê.
set -uo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOME_REAL="$HOME"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/timbro-install-test.XXXXXX")"
PID_ABERTO=""
# Encerra o "Timbro aberto" falso (e o sleep dele), que é o único processo que este teste inicia.
fecha_o_falso() {
  if [ -n "$PID_ABERTO" ]; then
    pkill -P "$PID_ABERTO" 2>/dev/null
    kill "$PID_ABERTO" 2>/dev/null
    wait "$PID_ABERTO" 2>/dev/null
    PID_ABERTO=""
  fi
}
cleanup() {
  fecha_o_falso
  chmod -R u+w "$TMP" 2>/dev/null
  rm -rf "$TMP"
}
trap cleanup EXIT

MANIFESTO_REAL="$HOME_REAL/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.json"
manifestos_reais() {
  local pasta
  for pasta in Mozilla Google/Chrome Chromium; do
    cksum 2>/dev/null < "$HOME_REAL/Library/Application Support/$pasta/NativeMessagingHosts/com.kauanbarateli.timbro.json" || echo ausente
  done
}
antes_manifesto_real="$(manifestos_reais)"
antes_app_real="$(stat -f '%m %i' /Applications/Timbro.app 2>/dev/null || echo ausente)"

export HOME="$TMP/home"
export TIMBRO_APPLICATIONS_DIR="$TMP/Aplicativos"
mkdir -p "$HOME" "$TIMBRO_APPLICATIONS_DIR"

DESTINO="$TIMBRO_APPLICATIONS_DIR/Timbro.app"
PONTE="$DESTINO/Contents/Helpers/timbro-bridge"
SUPORTE="$HOME/Library/Application Support/Timbro"
COPIA_DEV="$SUPORTE/bin/timbro-bridge"
MANIFESTO="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.json"
DO_CHROME="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts/com.kauanbarateli.timbro.json"
DO_CHROMIUM="$HOME/Library/Application Support/Chromium/NativeMessagingHosts/com.kauanbarateli.timbro.json"
ORIGEM="$TMP/origem/Timbro.app"

falhas=0
ok() { echo "  ok    $1"; }
falha() { echo "  FALHA $1"; falhas=$((falhas + 1)); }
espera() { if eval "$2"; then ok "$1"; else falha "$1"; fi; }

# novo_app <pasta> [versão] [identificador]: um Timbro.app falso.
novo_app() {
  local pasta="$1" versao="${2:-1}" id="${3:-com.kauanbarateli.timbro}"
  rm -rf "$pasta"
  mkdir -p "$pasta/Contents/MacOS" "$pasta/Contents/Helpers"
  cat > "$pasta/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key>
  <string>$id</string>
</dict>
</plist>
PLIST
  printf '#!/bin/sh\necho ponte %s\n' "$versao" > "$pasta/Contents/Helpers/timbro-bridge"
  chmod +x "$pasta/Contents/Helpers/timbro-bridge"
  printf '#!/bin/sh\nexit 0\n' > "$pasta/Contents/MacOS/Timbro"
  chmod +x "$pasta/Contents/MacOS/Timbro"
}

# manifesto_de_dev: o que `make install-host` grava, apontando para a cópia em bin.
manifesto_de_dev() {
  local falso="$TMP/ponte-dev"
  printf '#!/bin/sh\nexit 0\n' > "$falso"
  chmod +x "$falso"
  "$AQUI/install-host.sh" "$falso" > /dev/null 2>&1
}

limpa_tudo() {
  rm -rf "$DESTINO" "$DESTINO.novo" "$DESTINO.antigo" "$HOME/Library" "$HOME/Applications" \
    "$TIMBRO_APPLICATIONS_DIR/Google Chrome.app" "$TIMBRO_APPLICATIONS_DIR/Chromium.app"
}

echo "install-app em HOME e /Applications vazios"
novo_app "$ORIGEM" 1
"$AQUI/install-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1
codigo=$?
espera "instala sem erro" "[ $codigo -eq 0 ]"
espera "copia o app para a pasta de aplicativos" "[ -f '$DESTINO/Contents/Info.plist' ]"
espera "a cópia tem o executável da ponte, executável" "[ -x '$PONTE' ] && [ \"\$('$PONTE')\" = 'ponte 1' ]"
espera "o manifesto aponta para a ponte de dentro do app" "[ \"\$(plutil -extract path raw -o - '$MANIFESTO')\" = '$PONTE' ]"
espera "o manifesto é JSON válido do host do Timbro" "python3 -c \"import json,sys; m=json.load(open(sys.argv[1])); assert m['name']=='com.kauanbarateli.timbro' and m['type']=='stdio' and m['description']=='Ponte do Timbro' and m['allowed_extensions']==['timbro@kauanbarateli']\" '$MANIFESTO'"
espera "não deixa cópia de desenvolvimento nem pasta bin" "[ ! -e '$COPIA_DEV' ] && [ ! -e '$SUPORTE/bin' ]"
espera "não deixa .novo, .antigo nem manifesto temporário" "[ ! -e '$DESTINO.novo' ] && [ ! -e '$DESTINO.antigo' ] && [ ! -e '$MANIFESTO.novo' ]"
espera "o app de origem fica intacto" "[ -x '$ORIGEM/Contents/Helpers/timbro-bridge' ]"
espera "a saída diz como desfazer" "grep -q 'make uninstall' '$TMP/saida'"

echo "reinstalar com uma versão nova"
novo_app "$ORIGEM" 2
"$AQUI/install-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1
codigo=$?
espera "reinstala por cima do que ele mesmo instalou" "[ $codigo -eq 0 ]"
espera "o app instalado é o novo" "[ \"\$('$PONTE')\" = 'ponte 2' ]"
espera "o manifesto continua apontando para o app" "[ \"\$(plutil -extract path raw -o - '$MANIFESTO')\" = '$PONTE' ]"
espera "sem sobras da troca" "[ ! -e '$DESTINO.novo' ] && [ ! -e '$DESTINO.antigo' ]"

echo "troca o manifesto de desenvolvimento e apaga a cópia sem uso"
limpa_tudo
novo_app "$ORIGEM" 1
manifesto_de_dev
mkdir -p "$SUPORTE/Sessoes/2026-01-01"
echo "reuniao" > "$SUPORTE/Sessoes/2026-01-01/manifesto.json"
espera "(antes) o manifesto aponta para a cópia de desenvolvimento" "[ \"\$(plutil -extract path raw -o - '$MANIFESTO')\" = '$COPIA_DEV' ] && [ -x '$COPIA_DEV' ]"
"$AQUI/install-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1
codigo=$?
espera "instala sem erro" "[ $codigo -eq 0 ]"
espera "o manifesto passa a apontar para o app" "[ \"\$(plutil -extract path raw -o - '$MANIFESTO')\" = '$PONTE' ]"
espera "a cópia de desenvolvimento some" "[ ! -e '$COPIA_DEV' ] && [ ! -e '$SUPORTE/bin' ]"
espera "as sessões ficam onde estavam" "[ -f '$SUPORTE/Sessoes/2026-01-01/manifesto.json' ]"

echo "troca também o manifesto em outro formato (JSONEncoder do app)"
limpa_tudo
novo_app "$ORIGEM" 1
mkdir -p "$SUPORTE/bin" "$(dirname "$MANIFESTO")"
printf '#!/bin/sh\nexit 0\n' > "$COPIA_DEV"
chmod +x "$COPIA_DEV"
cat > "$MANIFESTO" <<JSON
{
  "allowed_extensions" : [
    "timbro@kauanbarateli"
  ],
  "description" : "Ponte do Timbro",
  "name" : "com.kauanbarateli.timbro",
  "path" : "$COPIA_DEV",
  "type" : "stdio"
}
JSON
"$AQUI/install-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1
codigo=$?
espera "troca o manifesto gravado pelo Instalar ponte do app" "[ $codigo -eq 0 ] && [ \"\$(plutil -extract path raw -o - '$MANIFESTO')\" = '$PONTE' ] && [ ! -e '$COPIA_DEV' ]"

echo "substitui o host de TESTE do ticket 12"
limpa_tudo
novo_app "$ORIGEM" 1
mkdir -p "$SUPORTE/ext-test" "$(dirname "$MANIFESTO")"
touch "$SUPORTE/ext-test/timbro-spike-host"
cat > "$MANIFESTO" <<JSON
{ "name": "com.kauanbarateli.timbro", "description": "Timbro: host de TESTE do ticket 12 (o app de verdade não está instalado)", "path": "$SUPORTE/ext-test/timbro-spike-host", "type": "stdio", "allowed_extensions": ["timbro@kauanbarateli"] }
JSON
"$AQUI/install-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1
codigo=$?
espera "troca o manifesto de teste" "[ $codigo -eq 0 ] && [ \"\$(plutil -extract path raw -o - '$MANIFESTO')\" = '$PONTE' ]"
espera "apaga a pasta ext-test que ficou sem uso" "[ ! -e '$SUPORTE/ext-test' ]"

echo "recusa sobrescrever um manifesto de outra origem, sem copiar nada"
limpa_tudo
novo_app "$ORIGEM" 1
mkdir -p "$(dirname "$MANIFESTO")"
cat > "$MANIFESTO" <<JSON
{ "name": "com.kauanbarateli.timbro", "description": "outra coisa", "path": "/opt/outra/ponte", "type": "stdio" }
JSON
antes="$(cksum < "$MANIFESTO")"
"$AQUI/install-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1
codigo=$?
espera "sai com erro" "[ $codigo -ne 0 ]"
espera "explica que não vai sobrescrever" "grep -q 'Não vou sobrescrever' '$TMP/saida'"
espera "o manifesto não mudou" "[ \"\$(cksum < '$MANIFESTO')\" = '$antes' ]"
espera "o app não foi copiado" "[ ! -e '$DESTINO' ] && [ ! -e '$DESTINO.novo' ]"

echo "recusa um app que não é o Timbro"
limpa_tudo
novo_app "$ORIGEM" 1 "com.outra.coisa"
"$AQUI/install-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1
codigo=$?
espera "sai com erro e não copia nada" "[ $codigo -ne 0 ] && [ ! -e '$DESTINO' ] && [ ! -e '$MANIFESTO' ]"
"$AQUI/install-app.sh" "$TMP/nao-existe.app" > "$TMP/saida" 2>&1
codigo=$?
espera "sem um .app de origem, mostra o uso (código 2)" "[ $codigo -eq 2 ] && grep -q 'uso:' '$TMP/saida'"
"$AQUI/install-app.sh" > "$TMP/saida" 2>&1
codigo=$?
espera "sem argumento, mostra o uso (código 2)" "[ $codigo -eq 2 ]"

echo "recusa quando a pasta de aplicativos não aceita escrita"
limpa_tudo
novo_app "$ORIGEM" 1
chmod 555 "$TIMBRO_APPLICATIONS_DIR"
"$AQUI/install-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1
codigo=$?
chmod 755 "$TIMBRO_APPLICATIONS_DIR"
espera "sai com erro antes de copiar e não registra a ponte" "[ $codigo -ne 0 ] && grep -q 'permissão de escrita' '$TMP/saida' && [ ! -e '$MANIFESTO' ]"

echo "recusa instalar com o Timbro aberto"
limpa_tudo
novo_app "$ORIGEM" 1
"$AQUI/install-app.sh" "$ORIGEM" > /dev/null 2>&1
printf '#!/bin/sh\nsleep 120\n' > "$DESTINO/Contents/MacOS/Timbro"
"$DESTINO/Contents/MacOS/Timbro" > /dev/null 2>&1 &
PID_ABERTO=$!
sleep 0.5
novo_app "$ORIGEM" 2
"$AQUI/install-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1
codigo=$?
espera "sai com erro pedindo para fechar o Timbro" "[ $codigo -ne 0 ] && grep -q 'está aberto' '$TMP/saida'"
espera "o app instalado não foi trocado" "[ \"\$('$PONTE')\" = 'ponte 1' ]"
"$AQUI/uninstall-app.sh" > "$TMP/saida" 2>&1
codigo=$?
espera "o uninstall também recusa com o Timbro aberto" "[ $codigo -ne 0 ] && [ -d '$DESTINO' ] && [ -f '$MANIFESTO' ]"
fecha_o_falso

echo "uninstall-app"
limpa_tudo
novo_app "$ORIGEM" 1
"$AQUI/install-app.sh" "$ORIGEM" > /dev/null 2>&1
mkdir -p "$SUPORTE/Sessoes/2026-01-01"
echo "reuniao" > "$SUPORTE/Sessoes/2026-01-01/manifesto.json"
"$AQUI/uninstall-app.sh" > "$TMP/saida" 2>&1
codigo=$?
espera "desinstala sem erro" "[ $codigo -eq 0 ]"
espera "remove o app e o manifesto" "[ ! -e '$DESTINO' ] && [ ! -e '$MANIFESTO' ]"
espera "as sessões ficam onde estavam" "[ -f '$SUPORTE/Sessoes/2026-01-01/manifesto.json' ]"
"$AQUI/uninstall-app.sh" > "$TMP/saida" 2>&1
codigo=$?
espera "desinstalar de novo não é erro" "[ $codigo -eq 0 ] && grep -q 'Nada a remover' '$TMP/saida'"

echo "uninstall-app não toca no manifesto de desenvolvimento nem num app que não é o Timbro"
limpa_tudo
novo_app "$ORIGEM" 1
manifesto_de_dev
novo_app "$DESTINO" 1 "com.outra.coisa"
"$AQUI/uninstall-app.sh" > "$TMP/saida" 2>&1
codigo=$?
espera "recusa apagar um app com outro identificador" "[ $codigo -ne 0 ] && [ -d '$DESTINO' ] && [ -f '$MANIFESTO' ]"
rm -rf "$DESTINO"
"$AQUI/uninstall-app.sh" > "$TMP/saida" 2>&1
codigo=$?
espera "mantém o manifesto que aponta para a cópia de desenvolvimento" "[ $codigo -eq 0 ] && [ \"\$(plutil -extract path raw -o - '$MANIFESTO')\" = '$COPIA_DEV' ] && grep -q 'Mantido' '$TMP/saida'"

echo "com o Chrome e o Chromium no Mac"
limpa_tudo
novo_app "$ORIGEM" 1
mkdir -p "$TIMBRO_APPLICATIONS_DIR/Google Chrome.app" "$TIMBRO_APPLICATIONS_DIR/Chromium.app"
manifesto_de_dev
espera "(antes) o make install-host registrou os três" "[ -f '$MANIFESTO' ] && [ -f '$DO_CHROME' ] && [ -f '$DO_CHROMIUM' ]"
"$AQUI/install-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1
codigo=$?
espera "instala sem erro" "[ $codigo -eq 0 ]"
espera "os três passam a apontar para o app" "[ \"\$(plutil -extract path raw -o - '$MANIFESTO')\" = '$PONTE' ] && [ \"\$(plutil -extract path raw -o - '$DO_CHROME')\" = '$PONTE' ] && [ \"\$(plutil -extract path raw -o - '$DO_CHROMIUM')\" = '$PONTE' ]"
espera "o do Chrome autoriza a origem da extensão" "grep -q '\"allowed_origins\": \[\"chrome-extension://iheikmjgdpnljaikoanlfnlngmmhdglk/\"\]' '$DO_CHROME'"
espera "a cópia de desenvolvimento some" "[ ! -e '$COPIA_DEV' ]"
"$AQUI/uninstall-app.sh" > "$TMP/saida" 2>&1
codigo=$?
espera "o uninstall remove os três" "[ $codigo -eq 0 ] && [ ! -e '$MANIFESTO' ] && [ ! -e '$DO_CHROME' ] && [ ! -e '$DO_CHROMIUM' ] && [ ! -e '$DESTINO' ]"

echo "recusa um manifesto de outra origem no Chrome, sem copiar nada"
limpa_tudo
novo_app "$ORIGEM" 1
mkdir -p "$TIMBRO_APPLICATIONS_DIR/Google Chrome.app" "$(dirname "$DO_CHROME")"
echo '{ "name": "com.kauanbarateli.timbro", "description": "outra coisa", "path": "/opt/outra/ponte", "type": "stdio" }' > "$DO_CHROME"
antes="$(cksum < "$DO_CHROME")"
"$AQUI/install-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1
codigo=$?
espera "sai com erro antes de copiar" "[ $codigo -ne 0 ] && grep -q 'Não vou sobrescrever' '$TMP/saida' && [ ! -e '$DESTINO' ] && [ ! -e '$MANIFESTO' ]"
espera "o manifesto não mudou" "[ \"\$(cksum < '$DO_CHROME')\" = '$antes' ]"

echo "nada tocou no /Applications nem no HOME de verdade"
depois_manifesto_real="$(manifestos_reais)"
depois_app_real="$(stat -f '%m %i' /Applications/Timbro.app 2>/dev/null || echo ausente)"
espera "os manifestos de verdade são os mesmos de antes" "[ '$antes_manifesto_real' = '$depois_manifesto_real' ]"
espera "o /Applications/Timbro.app de verdade é o mesmo de antes" "[ '$antes_app_real' = '$depois_app_real' ]"

echo
if [ "$falhas" -eq 0 ]; then
  echo "install-app: tudo certo"
else
  echo "install-app: $falhas falha(s)"
  exit 1
fi
