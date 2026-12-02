#!/usr/bin/env bash
# Desfaz scripts/install-test-host.sh. Só remove o que ele criou: o manifesto com a marca de teste e a pasta ext-test.
# Nunca toca no manifesto da ponte de verdade, no da Prova B, nem em ~/TimbroProvas.
set -euo pipefail

MANIFESTO="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.json"
PASTA="$HOME/Library/Application Support/Timbro/ext-test"
MARCA="Timbro: host de TESTE do ticket 12"

if [ -f "$MANIFESTO" ]; then
  if grep -q "$MARCA" "$MANIFESTO"; then
    rm "$MANIFESTO"
    echo "Removido: $MANIFESTO"
  else
    echo "Mantido: $MANIFESTO não é do host de teste (provavelmente a ponte de verdade)."
  fi
else
  echo "Nada a remover: $MANIFESTO não existe."
fi

if [ -d "$PASTA" ]; then
  rm -r "$PASTA"
  echo "Removido: $PASTA"
fi
rmdir "$HOME/Library/Application Support/Timbro" 2>/dev/null || true
