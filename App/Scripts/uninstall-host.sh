#!/usr/bin/env bash
# Desfaz App/Scripts/install-host.sh. Só remove o que ele criou: o manifesto cujo path é o
# executável de ~/Library/Application Support/Timbro/bin e esse executável. Nunca toca num
# manifesto de outra origem (a ponte de verdade, em /Applications), nem nas sessões do app.
set -euo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$AQUI/bridge-hosts.sh"

SUPORTE="$HOME/Library/Application Support/Timbro"
PASTA="$SUPORTE/bin"
BINARIO="$PASTA/timbro-bridge"

for navegador in $NAVEGADORES; do
  manifesto="$(manifesto_do "$navegador")"
  if [ -f "$manifesto" ]; then
    if [ "$(campo_do_manifesto "$manifesto" path)" = "$BINARIO" ]; then
      rm "$manifesto"
      echo "Removido: $manifesto"
    else
      echo "Mantido: $manifesto não é do make install-host (provavelmente a ponte de verdade)."
    fi
  elif [ "$navegador" = firefox ]; then
    echo "Nada a remover: $manifesto não existe."
  fi
done

if [ -f "$BINARIO" ]; then
  rm "$BINARIO"
  echo "Removido: $BINARIO"
fi
rmdir "$PASTA" 2>/dev/null || true
rmdir "$SUPORTE" 2>/dev/null || true
