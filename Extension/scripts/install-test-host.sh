#!/usr/bin/env bash
# Registra o host de prova da Prova B como se fosse a ponte do Timbro, para testar a extensão real sem o app.
# Só para o seu usuário, sem sudo. Para desfazer: scripts/uninstall-test-host.sh.
#
# - Manifesto: com.kauanbarateli.timbro, o nome que a extensão real abre, aceitando só timbro@kauanbarateli.
# - NÃO mexe no manifesto da Prova B (com.kauanbarateli.timbro.spike).
# - Se já existir um com.kauanbarateli.timbro que não é deste script (a ponte de verdade, do ticket 15), aborta.
# - O binário vai para ~/Library/Application Support/Timbro/ext-test/, fora de Desktop, Documentos e Downloads:
#   o Firefox é quem o inicia, e nessas pastas o macOS segura o processo à espera de uma permissão que ninguém vê.
set -euo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="$(cd "$AQUI/.." && pwd)"
HOST_PKG="$REPO/spikes/meet-signals/host"
COMPILADO="$HOST_PKG/.build/release/timbro-spike-host"

NOME="com.kauanbarateli.timbro"
GECKO_ID="timbro@kauanbarateli"
MANIFESTOS="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts"
MANIFESTO="$MANIFESTOS/$NOME.json"
PASTA="$HOME/Library/Application Support/Timbro/ext-test"
BINARIO="$PASTA/timbro-spike-host"
MARCA="Timbro: host de TESTE do ticket 12"

if [ -e "$MANIFESTO" ] && ! grep -q "$MARCA" "$MANIFESTO"; then
  echo "erro: $MANIFESTO já existe e não é deste script (provavelmente a ponte de verdade)." >&2
  echo "      Não vou sobrescrever. Remova-o à mão se for resto de teste." >&2
  exit 1
fi

if [ ! -x "$COMPILADO" ]; then
  export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
  echo "Compilando o host de prova…"
  swift build -c release --package-path "$HOST_PKG" 2>&1 | tail -1
fi
[ -x "$COMPILADO" ] || { echo "erro: $COMPILADO não existe" >&2; exit 1; }

mkdir -p "$PASTA" "$MANIFESTOS"
cp -f "$COMPILADO" "$BINARIO"

cat > "$MANIFESTO" <<JSON
{
  "name": "$NOME",
  "description": "$MARCA (o app de verdade não está instalado)",
  "path": "$BINARIO",
  "type": "stdio",
  "allowed_extensions": ["$GECKO_ID"]
}
JSON

echo "Manifesto: $MANIFESTO"
echo "Binário:   $BINARIO"
echo "Extensão:  $GECKO_ID"
echo "Os dados do host vão para \$TIMBRO_SPIKE_DIR (padrão ~/TimbroProvas/B)."
echo "Para remover: Extension/scripts/uninstall-test-host.sh"
