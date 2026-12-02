#!/usr/bin/env bash
# Desfaz App/Scripts/install-host.sh. Só remove o que ele criou: o manifesto cujo path é o
# executável de ~/Library/Application Support/Timbro/bin e esse executável. Nunca toca num
# manifesto de outra origem (a ponte de verdade, em /Applications), nem nas sessões do app.
set -euo pipefail

NOME="com.kauanbarateli.timbro"
SUPORTE="$HOME/Library/Application Support/Timbro"
PASTA="$SUPORTE/bin"
BINARIO="$PASTA/timbro-bridge"
MANIFESTO="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts/$NOME.json"

if [ -f "$MANIFESTO" ]; then
  if [ "$(/usr/bin/plutil -extract path raw -o - "$MANIFESTO" 2>/dev/null)" = "$BINARIO" ]; then
    rm "$MANIFESTO"
    echo "Removido: $MANIFESTO"
  else
    echo "Mantido: $MANIFESTO não é do make install-host (provavelmente a ponte de verdade)."
  fi
else
  echo "Nada a remover: $MANIFESTO não existe."
fi

if [ -f "$BINARIO" ]; then
  rm "$BINARIO"
  echo "Removido: $BINARIO"
fi
rmdir "$PASTA" 2>/dev/null || true
rmdir "$SUPORTE" 2>/dev/null || true
