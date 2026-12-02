#!/usr/bin/env bash
# Registra a ponte do Timbro no Firefox (especificação, 8.7), só para o seu usuário e sem sudo.
#
#   App/Scripts/install-host.sh <caminho do timbro-bridge compilado>
#
# - Copia o executável para ~/Library/Application Support/Timbro/bin/. Nunca para Desktop,
#   Documentos ou Downloads: o macOS segura o processo que o Firefox abre nessas pastas.
# - Grava o manifesto com.kauanbarateli.timbro, que aceita só a extensão timbro@kauanbarateli.
# - Troca o manifesto do host de TESTE do ticket 12 (e a pasta ext-test dele) e o que este
#   script mesmo instalou antes. Recusa sobrescrever qualquer outro: pode ser a ponte de verdade.
# Para desfazer: App/Scripts/uninstall-host.sh.
set -euo pipefail

ORIGEM="${1:-}"
[ -n "$ORIGEM" ] && [ -x "$ORIGEM" ] || {
  echo "uso: $0 <caminho do timbro-bridge compilado>  (make install-host compila e chama)" >&2
  exit 2
}

NOME="com.kauanbarateli.timbro"
GECKO_ID="timbro@kauanbarateli"
SUPORTE="$HOME/Library/Application Support/Timbro"
PASTA="$SUPORTE/bin"
BINARIO="$PASTA/timbro-bridge"
MANIFESTOS="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts"
MANIFESTO="$MANIFESTOS/$NOME.json"
MARCA_TESTE="Timbro: host de TESTE do ticket 12"
TESTE_PASTA="$SUPORTE/ext-test"

substitui_teste=0
if [ -e "$MANIFESTO" ]; then
  if grep -q "$MARCA_TESTE" "$MANIFESTO"; then
    substitui_teste=1
  elif [ "$(/usr/bin/plutil -extract path raw -o - "$MANIFESTO" 2>/dev/null)" = "$BINARIO" ]; then
    :  # é deste script ou do Instalar ponte do app (mesmo executável): reinstalar
  else
    echo "erro: $MANIFESTO já existe e não é do host de teste nem deste script" >&2
    echo "      (provavelmente a ponte de verdade, em /Applications). Não vou sobrescrever." >&2
    echo "      Se for resto de teste, remova-o à mão e rode de novo." >&2
    exit 1
  fi
fi

mkdir -p "$PASTA" "$MANIFESTOS"
# Copia por um arquivo temporário: um timbro-bridge em uso pelo Firefox não fica pela metade.
cp -f "$ORIGEM" "$BINARIO.novo"
chmod 755 "$BINARIO.novo"
mv -f "$BINARIO.novo" "$BINARIO"

cat > "$MANIFESTO.novo" <<JSON
{
  "name": "$NOME",
  "description": "Ponte do Timbro",
  "path": "$BINARIO",
  "type": "stdio",
  "allowed_extensions": ["$GECKO_ID"]
}
JSON
mv -f "$MANIFESTO.novo" "$MANIFESTO"

if [ "$substitui_teste" = 1 ]; then
  echo "Substituído o manifesto do host de TESTE do ticket 12."
  if [ -d "$TESTE_PASTA" ]; then
    rm -r "$TESTE_PASTA"
    echo "Removido: $TESTE_PASTA"
  fi
fi
echo "Manifesto:  $MANIFESTO"
echo "Executável: $BINARIO"
echo "Extensão:   $GECKO_ID"
echo "Para remover: make uninstall-host"
