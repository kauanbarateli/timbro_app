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

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$AQUI/bridge-hosts.sh"

ID_DO_APP="com.kauanbarateli.timbro"
APLICATIVOS="${TIMBRO_APPLICATIONS_DIR:-/Applications}"
DESTINO="$APLICATIVOS/Timbro.app"
PONTE="$DESTINO/Contents/Helpers/timbro-bridge"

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

for navegador in $NAVEGADORES; do
  manifesto="$(manifesto_do "$navegador")"
  if [ -f "$manifesto" ]; then
    if [ "$(campo_do_manifesto "$manifesto" path)" = "$PONTE" ]; then
      rm "$manifesto"
      echo "Removido: $manifesto"
    else
      echo "Mantido: $manifesto não aponta para $PONTE (a ponte de desenvolvimento se remove com make uninstall-host)."
    fi
  elif [ "$navegador" = firefox ]; then
    echo "Nada a remover: $manifesto não existe."
  fi
done

if [ -d "$DESTINO" ]; then
  rm -r "$DESTINO"
  echo "Removido: $DESTINO"
else
  echo "Nada a remover: $DESTINO não existe."
fi
echo "As sessões, as preferências e os arquivos das reuniões ficaram onde estavam."
