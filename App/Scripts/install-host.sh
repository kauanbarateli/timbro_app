#!/usr/bin/env bash
# Registra a ponte do Timbro no Firefox, no Chrome e no Chromium (especificação, 8.7), só para o
# seu usuário e sem sudo.
#
#   App/Scripts/install-host.sh <caminho do timbro-bridge compilado>
#
# - Copia o executável para ~/Library/Application Support/Timbro/bin/. Nunca para Desktop,
#   Documentos ou Downloads: o macOS segura o processo que o Firefox abre nessas pastas.
# - Grava o manifesto com.kauanbarateli.timbro, que aceita só a extensão do Timbro: no Firefox,
#   sempre; no Chrome e no Chromium, quando estão no Mac (veja bridge-hosts.sh).
# - Troca o manifesto do host de TESTE do ticket 12 (e a pasta ext-test dele) e o que este
#   script mesmo instalou antes. Recusa sobrescrever qualquer outro: pode ser a ponte de verdade.
#   Tudo o que pode recusar é conferido antes de copiar qualquer coisa.
# Para desfazer: App/Scripts/uninstall-host.sh.
set -euo pipefail

ORIGEM="${1:-}"
[ -n "$ORIGEM" ] && [ -x "$ORIGEM" ] || {
  echo "uso: $0 <caminho do timbro-bridge compilado>  (make install-host compila e chama)" >&2
  exit 2
}

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$AQUI/bridge-hosts.sh"

SUPORTE="$HOME/Library/Application Support/Timbro"
PASTA="$SUPORTE/bin"
BINARIO="$PASTA/timbro-bridge"
MARCA_TESTE="Timbro: host de TESTE do ticket 12"
TESTE_PASTA="$SUPORTE/ext-test"

substitui_teste=0
alvos=""
for navegador in $NAVEGADORES; do
  navegador_alvo "$navegador" || continue
  manifesto="$(manifesto_do "$navegador")"
  if [ -e "$manifesto" ]; then
    if [ "$navegador" = firefox ] && grep -q "$MARCA_TESTE" "$manifesto"; then
      substitui_teste=1
    elif [ "$(campo_do_manifesto "$manifesto" path)" = "$BINARIO" ]; then
      :  # é deste script ou do Instalar ponte do app (mesmo executável): reinstalar
    else
      echo "erro: $manifesto já existe e não é do host de teste nem deste script" >&2
      echo "      (provavelmente a ponte de verdade, em /Applications). Não vou sobrescrever." >&2
      echo "      Se for resto de teste, remova-o à mão e rode de novo." >&2
      exit 1
    fi
  fi
  alvos="$alvos $navegador"
done

mkdir -p "$PASTA"
# Copia por um arquivo temporário: um timbro-bridge em uso pelo navegador não fica pela metade.
cp -f "$ORIGEM" "$BINARIO.novo"
chmod 755 "$BINARIO.novo"
mv -f "$BINARIO.novo" "$BINARIO"

for navegador in $alvos; do
  grava_manifesto "$navegador" "$BINARIO"
done

if [ "$substitui_teste" = 1 ]; then
  echo "Substituído o manifesto do host de TESTE do ticket 12."
  if [ -d "$TESTE_PASTA" ]; then
    rm -r "$TESTE_PASTA"
    echo "Removido: $TESTE_PASTA"
  fi
fi
for navegador in $alvos; do
  echo "Manifesto:  $(manifesto_do "$navegador") ($(nome_do "$navegador"))"
done
echo "Executável: $BINARIO"
echo "Extensão:   $GECKO_ID no Firefox; $CHROME_ID no Chrome e no Chromium"
echo "Para remover: make uninstall-host"
