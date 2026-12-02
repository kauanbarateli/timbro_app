#!/usr/bin/env bash
# Desfaz App/Scripts/install-app.sh (make uninstall): remove o Timbro.app de /Applications e o
# registro da ponte que apontava para ele. Só apaga o que é do Timbro:
#
# - o app, se o CFBundleIdentifier dele é com.kauanbarateli.timbro;
# - o manifesto, se o path dele é o executável de dentro desse app. Um manifesto de outra origem,
#   ou o de desenvolvimento (`make install-host`, que se desfaz com `make uninstall-host`), fica.
#
# Nunca toca nas sessões do app (~/Library/Application Support/Timbro/Sessoes), nas preferências
# nem nos arquivos Markdown das reuniões. Recusa apagar com o Timbro aberto.
#
# Só para testar (test-install-scripts.sh): TIMBRO_APPLICATIONS_DIR troca /Applications, e HOME
# troca a pasta pessoal.
set -euo pipefail

NOME="com.kauanbarateli.timbro"
ID_DO_APP="com.kauanbarateli.timbro"
APLICATIVOS="${TIMBRO_APPLICATIONS_DIR:-/Applications}"
DESTINO="$APLICATIVOS/Timbro.app"
PONTE="$DESTINO/Contents/Helpers/timbro-bridge"
MANIFESTO="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts/$NOME.json"

if [ -d "$DESTINO" ]; then
  if [ "$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$DESTINO/Contents/Info.plist" 2>/dev/null || true)" != "$ID_DO_APP" ]; then
    echo "erro: $DESTINO não é o Timbro (CFBundleIdentifier diferente de $ID_DO_APP). Não vou apagar." >&2
    exit 1
  fi
  if /usr/bin/pgrep -f "$DESTINO/Contents/MacOS/Timbro" > /dev/null 2>&1; then
    echo "erro: o Timbro está aberto em $DESTINO. Feche-o (⌘Q) e rode de novo." >&2
    exit 1
  fi
fi

if [ -f "$MANIFESTO" ]; then
  if [ "$(/usr/bin/plutil -extract path raw -o - "$MANIFESTO" 2>/dev/null || true)" = "$PONTE" ]; then
    rm "$MANIFESTO"
    echo "Removido: $MANIFESTO"
  else
    echo "Mantido: $MANIFESTO não aponta para $PONTE (a ponte de desenvolvimento se remove com make uninstall-host)."
  fi
else
  echo "Nada a remover: $MANIFESTO não existe."
fi

if [ -d "$DESTINO" ]; then
  rm -r "$DESTINO"
  echo "Removido: $DESTINO"
else
  echo "Nada a remover: $DESTINO não existe."
fi
echo "As sessões, as preferências e os arquivos das reuniões ficaram onde estavam."
