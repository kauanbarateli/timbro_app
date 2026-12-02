#!/usr/bin/env bash
# Registra o host nativo de prova no Firefox, só para o seu usuário. Sem sudo.
# O manifesto aceita apenas a extensão de prova (timbro-spike@kauanbarateli), nunca a extensão real.
set -euo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NOME="com.kauanbarateli.timbro.spike"
GECKO_ID="timbro-spike@kauanbarateli"
DESTINO="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts"
COMPILADO="$AQUI/host/.build/release/timbro-spike-host"
# O Firefox é quem inicia o host. Se o binário ficar em Desktop, Documentos ou Downloads, o macOS (TCC) segura o
# processo no dyld esperando uma permissão que ninguém vê, e a ponte fica em "Conectando…" para sempre.
# Por isso o host é copiado para uma pasta sem proteção.
PASTA_DO_HOST="$HOME/Library/Application Support/Timbro/spike"
BINARIO="$PASTA_DO_HOST/timbro-spike-host"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

echo "Compilando o host…"
swift build -c release --package-path "$AQUI/host" 2>&1 | tail -1
[ -x "$COMPILADO" ] || { echo "erro: $COMPILADO não existe" >&2; exit 1; }
mkdir -p "$PASTA_DO_HOST"
cp -f "$COMPILADO" "$BINARIO"

mkdir -p "$DESTINO" "$HOME/TimbroProvas/B"
cat > "$DESTINO/$NOME.json" <<JSON
{
  "name": "$NOME",
  "description": "Host de prova do Timbro (Prova B)",
  "path": "$BINARIO",
  "type": "stdio",
  "allowed_extensions": ["$GECKO_ID"]
}
JSON

echo "Host registrado em: $DESTINO/$NOME.json"
echo "Binário:            $BINARIO"
echo "Extensão permitida: $GECKO_ID"
echo "Dados em:           $HOME/TimbroProvas/B"
