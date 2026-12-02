#!/usr/bin/env bash
# Remove o manifesto do host de prova. Não apaga ~/TimbroProvas: os dados das provas continuam lá.
set -euo pipefail
ARQUIVO="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.spike.json"
if [ -f "$ARQUIVO" ]; then
  rm "$ARQUIVO"
  echo "Removido: $ARQUIVO"
else
  echo "Nada a remover: $ARQUIVO não existe."
fi
PASTA="$HOME/Library/Application Support/Timbro/spike"
if [ -d "$PASTA" ]; then
  rm -r "$PASTA"
  rmdir "$HOME/Library/Application Support/Timbro" 2>/dev/null || true
  echo "Removido: $PASTA"
fi
