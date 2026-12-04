#!/bin/bash
# Monta as imagens "prancha | captura" de cada seção (ticket 35) a partir das capturas já salvas em
# `capturas/` e das pranchas exportadas do repositório. Não abre o app.
#
#   docs/evidencias/35/comparar-pranchas.sh
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
boards="$root/Timbro - Documentação visual/visuais"
out="$here/comparacao"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

swiftc "$here/comparar.swift" -o "$work/comparar"
rm -rf "$out"
mkdir -p "$out"

# As janelas dentro das pranchas: x,y,largura,altura, em pixels do PNG.
b04="$boards/04-aparencia-e-formas-classicas.png|55,267,722,505"
b05="$boards/05-icones-animados.png|824,267,722,505"
b06pasta="$boards/06-arquivos-e-instrucoes.png|55,267,722,490"
b06atualizada="$boards/06-arquivos-e-instrucoes.png|824,267,722,490"
b06editar="$boards/06-arquivos-e-instrucoes.png|55,935,722,511"
b06salvas="$boards/06-arquivos-e-instrucoes.png|824,935,722,511"
b07local="$boards/07-integracoes.png|55,267,722,509"
b07harness="$boards/07-integracoes.png|55,935,722,515"
b07api="$boards/07-integracoes.png|55,1603,722,515"

pair() { # pair <nome> <rótulo da prancha> <prancha|recorte> <rótulo da captura> <captura>
  "$work/comparar" "$out/$1.png" "$2|$3" "$4|$5"
}

for theme in claro escuro; do
  c="$here/capturas/$theme"
  pair "$theme-geral" "Prancha 07 · Integrações, Local" "$b07local" "Geral ($theme)" "$c/00-geral.png"
  pair "$theme-icone" "Prancha 04 · Aparência, Redondo" "$b04" "Ícone ($theme)" "$c/01-icone-round.png"
  pair "$theme-icone-gravando" "Prancha 05 · Orbe, prévia de gravação" "$b05" \
    "Ícone, gravando ($theme)" "$c/01b-icone-orbe-gravando.png"
  pair "$theme-transcricao" "Prancha 06 · Editar orientações" "$b06editar" \
    "Transcrição ($theme)" "$c/02-transcricao.png"
  pair "$theme-arquivos" "Prancha 06 · Pasta de destino" "$b06pasta" "Arquivos ($theme)" "$c/03-arquivos.png"
  pair "$theme-organizacao" "Prancha 06 · Orientações salvas" "$b06salvas" \
    "Organização ($theme)" "$c/04g-organizacao-com-orientacoes.png"
  pair "$theme-organizacao-api" "Prancha 07 · API, conexão verificada" "$b07api" \
    "Organização com a API ($theme)" "$c/04e-organizacao-api-testada.png"
  pair "$theme-integracoes" "Prancha 07 · Harness, conexão verificada" "$b07harness" \
    "Integrações ($theme)" "$c/05b-integracoes-instalada-e-vinculada.png"
  pair "$theme-sobre" "Prancha 06 · Editar orientações" "$b06editar" "Sobre ($theme)" "$c/06-sobre.png"
done
# Essa captura é da janela de verdade, na escala da tela (2×): volta aos 920 pontos da janela.
sips --resampleWidth 920 "$here/fluxo-com-falsos/pasta-atualizada.png" --out "$work/pasta.png" >/dev/null
pair "claro-arquivos-pasta" "Prancha 06 · Pasta atualizada" "$b06atualizada" \
  "Arquivos, pasta trocada (claro)" "$work/pasta.png"
echo "$(ls "$out" | wc -l | tr -d ' ') imagens em $out"
