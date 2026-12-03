#!/usr/bin/env bash
# Empacota o Timbro para a página de download (tickets 25 e 20, D20):
#
#   App/Scripts/release.sh <Timbro.app compilado em Release> <pasta de saída>   (make release chama)
#
# Escreve na pasta de saída (site/downloads), sempre com os mesmos nomes:
#   Timbro.zip          o app, sem símbolos de depuração e com assinatura ad hoc
#   Timbro-Firefox.xpi  a cópia do XPI assinado pela AMO (make ext-sign), se ele existir
#   Timbro-Chrome.zip   a extensão do Chrome e do Chromium, para carregar sem compactação
#   versao.json         versão, macOS mínimo, data e, de cada arquivo, tamanho e SHA-256
#
# Antes de publicar, confere a assinatura do app que sai do próprio zip e procura nele o team ID, o
# e-mail e o nome do certificado desta máquina, e os caminhos da sua pasta (release-tool.py). Se
# qualquer conferência falha, a pasta de saída fica como estava. Não assina a extensão, não cria
# chave e não usa o certificado de ninguém.
#
# Só para testar (test-release.sh): TIMBRO_RELEASE_EXTENSION_DIR troca build/extension.
set -euo pipefail

ORIGEM="${1:-}"
SAIDA="${2:-}"
[ -n "$ORIGEM" ] && [ -d "$ORIGEM" ] && [ -n "$SAIDA" ] || {
  echo "uso: $0 <Timbro.app compilado em Release> <pasta de saída>  (make release compila e chama)" >&2
  exit 2
}

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RAIZ="$(cd "$AQUI/../.." && pwd)"
NOME_ZIP="Timbro.zip"
NOME_XPI="Timbro-Firefox.xpi"
NOME_CHROME="Timbro-Chrome.zip"
ID_DO_APP="com.kauanbarateli.timbro"
EXTENSAO="${TIMBRO_RELEASE_EXTENSION_DIR:-$RAIZ/build/extension}"
MANIFESTO_DA_EXTENSAO="$RAIZ/Extension/manifests/firefox.json"
MANIFESTO_DO_CHROME="$RAIZ/Extension/manifests/chrome.json"

erro() { echo "erro: $1" >&2; exit 1; }
ferramenta() { /usr/bin/python3 -I "$AQUI/release-tool.py" "$@"; }

PALCO="$(mktemp -d "${TMPDIR:-/tmp}/timbro-release.XXXXXX")"
trap 'rm -rf "$PALCO"' EXIT

# --- o que vai ser empacotado ------------------------------------------------------------------
INFO="$ORIGEM/Contents/Info.plist"
[ -f "$INFO" ] || erro "$ORIGEM não parece um .app (falta Contents/Info.plist)"
[ "$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$INFO" 2>/dev/null)" = "$ID_DO_APP" ] \
  || erro "$ORIGEM não é o Timbro (CFBundleIdentifier diferente de $ID_DO_APP)"
for executavel in MacOS/Timbro Helpers/timbro-bridge Helpers/timbro-mcp; do
  [ -x "$ORIGEM/Contents/$executavel" ] || erro "falta $executavel em $ORIGEM"
done

APP="$PALCO/Timbro.app"
/usr/bin/ditto --norsrc --noextattr --noqtn --noacl "$ORIGEM" "$APP"

# --- sem símbolos de depuração e com assinatura ad hoc -------------------------------------------
# Os símbolos guardam o caminho completo de cada fonte e objeto, com o nome da pasta de quem compila.
for executavel in MacOS/Timbro Helpers/timbro-bridge Helpers/timbro-mcp; do
  xcrun strip -S -x "$APP/Contents/$executavel" 2>"$PALCO/strip.log" \
    || { cat "$PALCO/strip.log" >&2; erro "o strip falhou em $executavel"; }
done

# De dentro para fora, e sem os direitos de depuração que o Xcode põe numa assinatura local.
assina() { # assina <o que> <identificador>
  /usr/bin/codesign --force --sign - --timestamp=none --identifier "$2" "$1" 2>"$PALCO/codesign.log" \
    || { cat "$PALCO/codesign.log" >&2; erro "a assinatura ad hoc falhou"; }
}
assina "$APP/Contents/Helpers/timbro-bridge" "$ID_DO_APP.bridge"
assina "$APP/Contents/Helpers/timbro-mcp" "$ID_DO_APP.mcp"
assina "$APP" "$ID_DO_APP"

confere_assinatura() { # confere_assinatura <Timbro.app>
  /usr/bin/codesign --verify --deep --strict "$1" 2>/dev/null \
    || erro "a assinatura do app não confere"
  local item detalhe
  for item in "$1" "$1/Contents/Helpers/timbro-bridge" "$1/Contents/Helpers/timbro-mcp"; do
    detalhe="$(/usr/bin/codesign -dvv "$item" 2>&1)"
    grep -qx "Signature=adhoc" <<<"$detalhe" || erro "$(basename "$item") não está com assinatura ad hoc"
    grep -qx "TeamIdentifier=not set" <<<"$detalhe" || erro "$(basename "$item") leva um TeamIdentifier"
    ! grep -q "^Authority=" <<<"$detalhe" || erro "$(basename "$item") leva o nome de um certificado"
  done
}

# --- o zip, conferido como quem baixa o recebe ---------------------------------------------------
/usr/bin/ditto -c -k --keepParent --norsrc --noextattr --noqtn --noacl "$APP" "$PALCO/$NOME_ZIP"
mkdir "$PALCO/baixado"
/usr/bin/ditto -x -k "$PALCO/$NOME_ZIP" "$PALCO/baixado"
confere_assinatura "$PALCO/baixado/Timbro.app"

# --- o XPI assinado, se existe -------------------------------------------------------------------
VERSAO_DA_EXTENSAO="$(/usr/bin/plutil -extract version raw -o - "$MANIFESTO_DA_EXTENSAO")"
ASSINADO="$EXTENSAO/timbro-$VERSAO_DA_EXTENSAO-assinada.xpi"
XPI=""
NOTA_DO_XPI=""
DESCARTA_XPI=0
if [ -f "$ASSINADO" ]; then
  problema="$(ferramenta check-xpi "$ASSINADO" "$MANIFESTO_DA_EXTENSAO")" \
    || erro "$ASSINADO $problema. Rode make ext-sign de novo (é do Kauan)."
  XPI="$PALCO/$NOME_XPI"
  cp "$ASSINADO" "$XPI"
elif [ -f "$SAIDA/$NOME_XPI" ]; then
  # Um `make clean` apaga o build/extension, e a AMO não assina a mesma versão duas vezes.
  if problema="$(ferramenta check-xpi "$SAIDA/$NOME_XPI" "$MANIFESTO_DA_EXTENSAO")"; then
    XPI="$PALCO/$NOME_XPI"
    cp "$SAIDA/$NOME_XPI" "$XPI"
    NOTA_DO_XPI="Mantido o XPI assinado que já estava em $SAIDA."
  else
    DESCARTA_XPI=1
    NOTA_DO_XPI="Apagado o $NOME_XPI antigo de $SAIDA: $problema."
  fi
fi

# --- o zip do Chrome e do Chromium ---------------------------------------------------------------
VERSAO_DO_CHROME="$(/usr/bin/plutil -extract version raw -o - "$MANIFESTO_DO_CHROME")"
PACOTE_DO_CHROME="$EXTENSAO/timbro-$VERSAO_DO_CHROME-chrome.zip"
[ -f "$PACOTE_DO_CHROME" ] || erro "falta $PACOTE_DO_CHROME. Rode make ext-package (o make release já roda)."
problema="$(ferramenta check-chrome "$PACOTE_DO_CHROME" "$MANIFESTO_DO_CHROME")" \
  || erro "$PACOTE_DO_CHROME $problema. Rode make ext-package."
CHROME="$PALCO/$NOME_CHROME"
cp "$PACOTE_DO_CHROME" "$CHROME"

# --- nada pessoal no que vai ser publicado -------------------------------------------------------
ferramenta check-personal "$RAIZ" "$PALCO/baixado" "$PALCO/$NOME_ZIP" "$CHROME" ${XPI:+"$XPI"}

# --- publicar ------------------------------------------------------------------------------------
ferramenta versao "$PALCO/versao.json" "$PALCO/baixado/Timbro.app/Contents/Info.plist" \
  "$PALCO/$NOME_ZIP" "$CHROME" ${XPI:+"$XPI"}
mkdir -p "$SAIDA"
# Cada arquivo entra de uma vez, por uma cópia ao lado, e o versao.json por último.
publica() { # publica <arquivo no palco>
  local nome
  nome="$(basename "$1")"
  cp "$1" "$SAIDA/.$nome.novo"
  chmod 644 "$SAIDA/.$nome.novo"
  mv -f "$SAIDA/.$nome.novo" "$SAIDA/$nome"
}
publica "$PALCO/$NOME_ZIP"
publica "$CHROME"
if [ -n "$XPI" ]; then publica "$XPI"; fi
if [ "$DESCARTA_XPI" = 1 ]; then rm -f "$SAIDA/$NOME_XPI"; fi
publica "$PALCO/versao.json"

# --- o que saiu ----------------------------------------------------------------------------------
echo
echo "Assinatura do app dentro do zip (codesign -dvv):"
/usr/bin/codesign -dvv "$PALCO/baixado/Timbro.app" 2>&1 \
  | grep -E "^(Identifier|Format|CodeDirectory|Signature|TeamIdentifier|Authority)" | sed 's/^/  /'
echo
echo "Publicado em $SAIDA:"
for arquivo in "$NOME_ZIP" "$NOME_CHROME" ${XPI:+"$NOME_XPI"} versao.json; do
  printf '  %-20s %10s bytes\n' "$arquivo" "$(/usr/bin/stat -f %z "$SAIDA/$arquivo")"
done
sed 's/^/  /' "$SAIDA/versao.json"
if [ -n "$NOTA_DO_XPI" ]; then echo; echo "$NOTA_DO_XPI"; fi
if [ -z "$XPI" ]; then
  echo
  echo "FALTA A EXTENSÃO DO FIREFOX: não há XPI assinado da versão $VERSAO_DA_EXTENSAO, e o versao.json saiu com"
  echo "\"extensao\": null. É do Kauan: com AMO_JWT_ISSUER e AMO_JWT_SECRET no ambiente, rode"
  echo "  make ext-sign"
  echo "  make release"
fi
