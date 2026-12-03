# Os navegadores onde a ponte do Timbro se registra (especificação, 8.7), para os scripts de
# instalação, que fazem `source` deste arquivo. A regra é a do app (BridgeInstaller): o Firefox
# sempre; o Chrome e o Chromium, quando estão no Mac ou já têm a ponte do Timbro.
#
# Só para testar: TIMBRO_APPLICATIONS_DIR troca /Applications, e HOME troca a pasta pessoal.

HOST_NOME="com.kauanbarateli.timbro"
GECKO_ID="timbro@kauanbarateli"
# O ID da extensão no Chrome e no Chromium, fixado pela `key` de Extension/manifests/chrome.json.
CHROME_ID="iheikmjgdpnljaikoanlfnlngmmhdglk"
CHROME_ORIGEM="chrome-extension://$CHROME_ID/"
NAVEGADORES="firefox chrome chromium"

nome_do() { case "$1" in firefox) echo Firefox ;; chrome) echo Chrome ;; chromium) echo Chromium ;; esac; }
dados_do() { case "$1" in firefox) echo Mozilla ;; chrome) echo "Google/Chrome" ;; chromium) echo Chromium ;; esac; }
app_do() { case "$1" in firefox) echo Firefox.app ;; chrome) echo "Google Chrome.app" ;; chromium) echo Chromium.app ;; esac; }
# Um arquivo que o navegador cria em Application Support quando é aberto.
marca_do() {
  case "$1" in
    firefox) echo "Firefox/profiles.ini" ;;
    chrome) echo "Google/Chrome/Local State" ;;
    chromium) echo "Chromium/Local State" ;;
  esac
}

manifesto_do() { echo "$HOME/Library/Application Support/$(dados_do "$1")/NativeMessagingHosts/$HOST_NOME.json"; }

campo_do_manifesto() { /usr/bin/plutil -extract "$2" raw -o - "$1" 2>/dev/null || true; }

navegador_no_mac() {
  [ -d "${TIMBRO_APPLICATIONS_DIR:-/Applications}/$(app_do "$1")" ] \
    || [ -d "$HOME/Applications/$(app_do "$1")" ] \
    || [ -e "$HOME/Library/Application Support/$(marca_do "$1")" ]
}

navegador_alvo() {
  [ "$1" = firefox ] || navegador_no_mac "$1" \
    || [ "$(campo_do_manifesto "$(manifesto_do "$1")" description)" = "Ponte do Timbro" ]
}

# grava_manifesto <navegador> <caminho da ponte>: por um arquivo temporário, trocado de uma vez.
grava_manifesto() {
  local manifesto permitido
  manifesto="$(manifesto_do "$1")"
  case "$1" in
    firefox) permitido="\"allowed_extensions\": [\"$GECKO_ID\"]" ;;
    *) permitido="\"allowed_origins\": [\"$CHROME_ORIGEM\"]" ;;
  esac
  mkdir -p "$(dirname "$manifesto")"
  cat > "$manifesto.novo" <<JSON
{
  "name": "$HOST_NOME",
  "description": "Ponte do Timbro",
  "path": "$2",
  "type": "stdio",
  $permitido
}
JSON
  mv -f "$manifesto.novo" "$manifesto"
}
