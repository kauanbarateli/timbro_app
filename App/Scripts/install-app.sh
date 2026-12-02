#!/usr/bin/env bash
# Instala o Timbro de verdade (especificação, 8.7): copia o Timbro.app compilado em Release para
# /Applications e registra a ponte do Firefox apontando para o executável de dentro do app. Só
# para o seu usuário e sem sudo (a pasta /Applications aceita o seu usuário de administrador).
#
#   App/Scripts/install-app.sh <caminho do Timbro.app compilado em Release>   (make install chama)
#
# - Troca o manifesto de desenvolvimento (o de `make install-host`, que aponta para a cópia em
#   ~/Library/Application Support/Timbro/bin) e a cópia fica sem uso: o script a apaga.
# - Troca também o manifesto do host de TESTE do ticket 12 e reinstala por cima do que ele mesmo
#   instalou. Recusa sobrescrever qualquer outro: pode ser uma ponte que não é a do Timbro.
# - Recusa instalar com o Timbro aberto em /Applications: feche-o (⌘Q) e rode de novo.
# - Tudo o que pode recusar é conferido antes de copiar qualquer coisa. Nunca toca nas sessões do
#   app, nas preferências nem no que está na pasta de destino das reuniões.
#
# Para desfazer: App/Scripts/uninstall-app.sh (make uninstall).
#
# Só para testar (test-install-scripts.sh): TIMBRO_APPLICATIONS_DIR troca /Applications, e HOME
# troca a pasta pessoal.
set -euo pipefail

ORIGEM="${1:-}"
[ -n "$ORIGEM" ] && [ -d "$ORIGEM" ] || {
  echo "uso: $0 <caminho do Timbro.app compilado em Release>  (make install compila e chama)" >&2
  exit 2
}
ORIGEM="${ORIGEM%/}"

NOME="com.kauanbarateli.timbro"
ID_DO_APP="com.kauanbarateli.timbro"
GECKO_ID="timbro@kauanbarateli"
APLICATIVOS="${TIMBRO_APPLICATIONS_DIR:-/Applications}"
DESTINO="$APLICATIVOS/Timbro.app"
PONTE="$DESTINO/Contents/Helpers/timbro-bridge"
SUPORTE="$HOME/Library/Application Support/Timbro"
PASTA_DEV="$SUPORTE/bin"
COPIA_DEV="$PASTA_DEV/timbro-bridge"
MANIFESTOS="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts"
MANIFESTO="$MANIFESTOS/$NOME.json"
MARCA_TESTE="Timbro: host de TESTE do ticket 12"
TESTE_PASTA="$SUPORTE/ext-test"

erro() { echo "erro: $1" >&2; exit 1; }

# --- o que vai ser instalado ---------------------------------------------------------------
[ -f "$ORIGEM/Contents/Info.plist" ] || erro "$ORIGEM não parece um .app (falta Contents/Info.plist)"
[ "$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$ORIGEM/Contents/Info.plist" 2>/dev/null)" = "$ID_DO_APP" ] \
  || erro "$ORIGEM não é o Timbro (CFBundleIdentifier diferente de $ID_DO_APP)"
[ -x "$ORIGEM/Contents/Helpers/timbro-bridge" ] \
  || erro "falta o executável da ponte em $ORIGEM/Contents/Helpers/timbro-bridge"
case "$ORIGEM/" in
  "$DESTINO"/*) erro "o app de origem já está em $DESTINO" ;;
esac

# --- o que pode impedir, conferido antes de copiar -------------------------------------------
[ -d "$APLICATIVOS" ] || erro "$APLICATIVOS não existe"
[ -w "$APLICATIVOS" ] || erro "sem permissão de escrita em $APLICATIVOS (o seu usuário precisa ser administrador do Mac)"

if /usr/bin/pgrep -f "$DESTINO/Contents/MacOS/Timbro" > /dev/null 2>&1; then
  erro "o Timbro está aberto em $DESTINO. Feche-o (⌘Q) e rode de novo."
fi

substitui_teste=0
if [ -e "$MANIFESTO" ]; then
  if grep -q "$MARCA_TESTE" "$MANIFESTO"; then
    substitui_teste=1
  else
    atual="$(/usr/bin/plutil -extract path raw -o - "$MANIFESTO" 2>/dev/null || true)"
    if [ "$atual" = "$COPIA_DEV" ] || [ "$atual" = "$PONTE" ]; then
      :  # o manifesto de desenvolvimento ou o de uma instalação anterior: trocar
    else
      echo "erro: $MANIFESTO já existe e não é do host de teste, do make install-host nem de uma" >&2
      echo "      instalação anterior em $APLICATIVOS. Não vou sobrescrever." >&2
      echo "      Se for resto de teste, remova-o à mão e rode de novo." >&2
      exit 1
    fi
  fi
fi

# --- copiar o app (por uma cópia ao lado, trocada de uma vez) ------------------------------
rm -rf "$DESTINO.novo" "$DESTINO.antigo"
/usr/bin/ditto "$ORIGEM" "$DESTINO.novo"
if [ -e "$DESTINO" ]; then
  mv "$DESTINO" "$DESTINO.antigo"
  mv "$DESTINO.novo" "$DESTINO" || { mv "$DESTINO.antigo" "$DESTINO"; erro "não consegui trocar o app"; }
  rm -rf "$DESTINO.antigo"
else
  mv "$DESTINO.novo" "$DESTINO"
fi
[ -x "$PONTE" ] || erro "a cópia em $DESTINO não tem o executável da ponte"

# --- registrar a ponte ---------------------------------------------------------------------
mkdir -p "$MANIFESTOS"
cat > "$MANIFESTO.novo" <<JSON
{
  "name": "$NOME",
  "description": "Ponte do Timbro",
  "path": "$PONTE",
  "type": "stdio",
  "allowed_extensions": ["$GECKO_ID"]
}
JSON
mv -f "$MANIFESTO.novo" "$MANIFESTO"

# --- o que ficou sem uso -------------------------------------------------------------------
if [ "$substitui_teste" = 1 ]; then
  echo "Substituído o manifesto do host de TESTE do ticket 12."
  if [ -d "$TESTE_PASTA" ]; then
    rm -r "$TESTE_PASTA"
    echo "Removido: $TESTE_PASTA"
  fi
fi
if [ -f "$COPIA_DEV" ]; then
  rm "$COPIA_DEV"
  echo "Removida a cópia de desenvolvimento: $COPIA_DEV"
fi
# A pasta bin e a do app só somem se ficaram vazias: nada de apagar sessões.
rmdir "$PASTA_DEV" 2>/dev/null || true
rmdir "$SUPORTE" 2>/dev/null || true

echo "Timbro:     $DESTINO"
echo "Manifesto:  $MANIFESTO"
echo "Ponte:      $PONTE"
echo "Extensão:   $GECKO_ID"
echo "Abra o Timbro de $APLICATIVOS. Com o Firefox já aberto, feche e abra de novo (ou clique em"
echo "Reconectar no popup da extensão) para ele reler o manifesto."
echo "Para desfazer: make uninstall"
