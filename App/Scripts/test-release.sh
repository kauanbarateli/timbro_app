#!/usr/bin/env bash
# Testa o `make release` (tickets 25 e 20, D20). Fica fora do `make test` porque compila em Release.
#
#   1. Roda o `make release` numa pasta de saída descartável, sem XPI assinado, e confere a
#      estrutura do zip, a assinatura ad hoc do app que sai dele, os campos e o SHA-256 do
#      versao.json, o zip do Chrome e que a saída não escreve o team ID nem o e-mail do certificado.
#   2. Chama o release.sh direto, com o app já compilado, para o XPI assinado (um de mentira), o
#      XPI antigo, o XPI sem assinatura, o zip do Chrome que falta ou é outro e as recusas por dado
#      pessoal.
#
# Não assina a extensão, não cria chave e não toca em site/downloads (o fim do teste confere).
# Precisa do certificado desta máquina, que é com o que o pacote é comparado (`make signing`).
set -uo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RAIZ="$(cd "$AQUI/../.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/timbro-release-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

APP_COMPILADO="$RAIZ/build/release.noindex/DerivedData/Build/Products/Release/Timbro.app"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
MANIFESTO_DA_EXTENSAO="$RAIZ/Extension/manifests/firefox.json"
VERSAO_DA_EXTENSAO="$(/usr/bin/plutil -extract version raw -o - "$MANIFESTO_DA_EXTENSAO")"
MANIFESTO_DO_CHROME="$RAIZ/Extension/manifests/chrome.json"
VERSAO_DO_CHROME="$(/usr/bin/plutil -extract version raw -o - "$MANIFESTO_DO_CHROME")"
PACOTE_DO_CHROME="timbro-$VERSAO_DO_CHROME-chrome.zip"
CASA="$(/usr/bin/python3 -I -c 'import os, pwd; print(pwd.getpwuid(os.getuid()).pw_dir)')"

falhas=0
ok() { echo "  ok    $1"; }
falha() { echo "  FALHA $1"; falhas=$((falhas + 1)); }
espera() { if eval "$2"; then ok "$1"; else falha "$1"; fi; }

# retrato <pasta>: o nome e o SHA-256 de cada arquivo, para saber se algo mudou.
retrato() {
  [ -d "$1" ] || { echo ausente; return; }
  (cd "$1" && find . -type f -exec shasum -a 256 {} + | sort -k2)
}

# confere_versao <saída> <Info.plist do app> <com-extensao|sem-extensao>
confere_versao() {
  /usr/bin/python3 -I -B - "$@" <<'PY' || falhas=$((falhas + 1))
import datetime, hashlib, json, os, plistlib, sys

output, info_path, extension = sys.argv[1:]
with open(info_path, "rb") as file:
    info = plistlib.load(file)
with open(os.path.join(output, "versao.json"), encoding="utf-8") as file:
    data = json.load(file)
wrong = []

def check(name, passed):
    print(("  ok    " if passed else "  FALHA ") + "versao.json: " + name)
    if not passed:
        wrong.append(name)

def entry(name, **extra):
    with open(os.path.join(output, name), "rb") as file:
        raw = file.read()
    return {"arquivo": name, "bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest(), **extra}

check("só os campos do contrato", sorted(data) == ["app", "extensao", "extensaoChrome", "gerado", "macos", "versao"])
check("versao é a do app", data.get("versao") == info["CFBundleShortVersionString"])
check('macos é "26"', data.get("macos") == "26")
check("gerado é a data de hoje", data.get("gerado") == datetime.date.today().isoformat())
check("app com o nome, o tamanho e o SHA-256 do zip", data.get("app") == entry("Timbro.zip"))
check("extensaoChrome com o nome, o tamanho, o SHA-256 do zip e Chrome",
      data.get("extensaoChrome") == entry("Timbro-Chrome.zip", navegador="Chrome"))
if extension == "com-extensao":
    check("extensao com o nome, o tamanho, o SHA-256 do XPI e Firefox",
          data.get("extensao") == entry("Timbro-Firefox.xpi", navegador="Firefox"))
else:
    check("extensao é null", "extensao" in data and data["extensao"] is None)
sys.exit(1 if wrong else 0)
PY
}

antes_do_site="$(retrato "$RAIZ/site/downloads")"

# --- 1. make release, sem XPI assinado -----------------------------------------------------------
echo "make release sem XPI assinado (compila em Release)…"
SAIDA="$TMP/downloads"
LOG="$TMP/make-release.log"
mkdir "$TMP/sem-extensao"
if ! TIMBRO_RELEASE_EXTENSION_DIR="$TMP/sem-extensao" \
  make -C "$RAIZ" --no-print-directory release RELEASE_OUT="$SAIDA" >"$LOG" 2>&1; then
  cat "$LOG"
  echo "FALHA: o make release não terminou" >&2
  exit 1
fi

espera "compila numa pasta que o Spotlight ignora" '[ -d "$APP_COMPILADO" ] && [[ "$APP_COMPILADO" == *.noindex/* ]]'
espera "o app compilado não fica registrado no LaunchServices" \
  '! "$LSREGISTER" -dump 2>/dev/null | sed -nE "s/^path: +(.*) \\(0x[0-9a-f]+\\)$/\\1/p" | grep -qxF -- "$APP_COMPILADO"'
espera "gera Timbro.zip, Timbro-Chrome.zip e versao.json, e nenhum XPI" \
  '[ -f "$SAIDA/Timbro.zip" ] && [ -f "$SAIDA/Timbro-Chrome.zip" ] && [ -f "$SAIDA/versao.json" ] && [ ! -e "$SAIDA/Timbro-Firefox.xpi" ]'
espera "o make release gerou o zip do Chrome antes de publicar" \
  'cmp -s "$TMP/sem-extensao/$PACOTE_DO_CHROME" "$SAIDA/Timbro-Chrome.zip"'
espera "não sobra arquivo temporário na saída" '[ -z "$(find "$SAIDA" -name ".*")" ]'
espera "avisa que falta a extensão e que é preciso o make ext-sign" \
  'grep -q "FALTA A EXTENSÃO" "$LOG" && grep -q "make ext-sign" "$LOG"'

unzip -Z1 "$SAIDA/Timbro.zip" >"$TMP/entradas.txt"
espera "tudo no zip fica dentro de Timbro.app/" '! grep -qv "^Timbro\.app/" "$TMP/entradas.txt"'
espera "o zip não leva metadados do Finder" \
  '! grep -qE "(^|/)(__MACOSX|\._|\.DS_Store)" "$TMP/entradas.txt"'
for item in Info.plist MacOS/Timbro Helpers/timbro-bridge Helpers/timbro-mcp \
  Resources/Timbro.icns _CodeSignature/CodeResources; do
  espera "o zip leva Contents/$item" 'grep -qx "Timbro.app/Contents/$item" "$TMP/entradas.txt"'
done

mkdir "$TMP/baixado"
/usr/bin/ditto -x -k "$SAIDA/Timbro.zip" "$TMP/baixado"
APP="$TMP/baixado/Timbro.app"
espera "a assinatura do app que sai do zip confere" '/usr/bin/codesign --verify --deep --strict "$APP"'
for par in ":com.kauanbarateli.timbro" \
  "/Contents/Helpers/timbro-bridge:com.kauanbarateli.timbro.bridge" \
  "/Contents/Helpers/timbro-mcp:com.kauanbarateli.timbro.mcp"; do
  item="$APP${par%%:*}"
  identificador="${par##*:}"
  nome="$(basename "$item")"
  detalhe="$(/usr/bin/codesign -dvv "$item" 2>&1)"
  espera "$nome: Signature=adhoc" 'grep -qx "Signature=adhoc" <<<"$detalhe"'
  espera "$nome: TeamIdentifier=not set" 'grep -qx "TeamIdentifier=not set" <<<"$detalhe"'
  espera "$nome: sem nome de certificado" '! grep -q "^Authority=" <<<"$detalhe"'
  espera "$nome: identificador $identificador" 'grep -qx "Identifier=$identificador" <<<"$detalhe"'
  direitos="$(/usr/bin/codesign -d --entitlements - --xml "$item" 2>/dev/null)"
  espera "$nome: sem o direito de depuração" '! grep -q "get-task-allow" <<<"$direitos"'
done
espera "o app não leva o caminho da sua pasta pessoal" '! grep -rqaF -- "$CASA" "$APP"'
espera "o app não leva o caminho do repositório" '! grep -rqaF -- "$RAIZ" "$APP"'

mkdir "$TMP/chrome"
/usr/bin/ditto -x -k "$SAIDA/Timbro-Chrome.zip" "$TMP/chrome"
for item in manifest.json background.js content.js popup.js popup.html popup.css icons/timbro-128.png; do
  espera "o zip do Chrome leva $item na raiz" '[ -f "$TMP/chrome/$item" ]'
done
espera "o manifesto dele é o do Chrome, com a key que fixa o ID" \
  '/usr/bin/python3 -I -c "import json,sys; a,b=(json.load(open(p, encoding=\"utf-8\")) for p in sys.argv[1:]); sys.exit(0 if a == b and a[\"key\"] else 1)" "$TMP/chrome/manifest.json" "$MANIFESTO_DO_CHROME"'
espera "o zip do Chrome não leva fonte, teste nem mapa" '[ -z "$(find "$TMP/chrome" -name "*.ts" -o -name "*.map" -o -name "*.pem")" ]'
espera "o zip do Chrome não leva o caminho da sua pasta nem do repositório" \
  '! grep -rqaF -- "$CASA" "$TMP/chrome" && ! grep -rqaF -- "$RAIZ" "$TMP/chrome"'
confere_versao "$SAIDA" "$APP/Contents/Info.plist" sem-extensao

# A saída é comparada com os mesmos valores que o release-tool.py procura, sem escrevê-los.
if /usr/bin/python3 -I -B - "$AQUI/release-tool.py" "$RAIZ" "$LOG" <<'PY'; then
import importlib.util, sys

spec = importlib.util.spec_from_file_location("release_tool", sys.argv[1])
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)
certificate, _ = tool.collect(sys.argv[2])
with open(sys.argv[3], "rb") as file:
    output = file.read().lower()
leaked = any(value.lower().encode("utf-8") in output for value in certificate)
sys.exit(0 if certificate and not leaked else 1)
PY
  ok "a saída não escreve o team ID, o e-mail nem o nome do certificado"
else
  falha "a saída não escreve o team ID, o e-mail nem o nome do certificado"
fi

# --- 2. o release.sh com o app já compilado ------------------------------------------------------
# com_chrome <pasta da extensão>: o zip do Chrome que o make release gerou, para o release.sh achar.
com_chrome() { mkdir -p "$1" && cp "$TMP/sem-extensao/$PACOTE_DO_CHROME" "$1/"; }

# publica <pasta da extensão> <saída>: o log fica em $TMP/publica.log.
publica() {
  TIMBRO_RELEASE_EXTENSION_DIR="$1" "$AQUI/release.sh" "$APP_COMPILADO" "$2" >"$TMP/publica.log" 2>&1
}

# xpi_de_mentira <arquivo> <versão> <assinado|sem-assinatura>: o manifesto da extensão num zip e,
# quando "assinado", um arquivo no lugar da assinatura da AMO.
xpi_de_mentira() {
  /usr/bin/python3 -I -B - "$MANIFESTO_DA_EXTENSAO" "$@" <<'PY'
import json, sys, zipfile

with open(sys.argv[1], encoding="utf-8") as file:
    manifest = json.load(file)
manifest["version"] = sys.argv[3]
with zipfile.ZipFile(sys.argv[2], "w") as xpi:
    xpi.writestr("manifest.json", json.dumps(manifest))
    if sys.argv[4] == "assinado":
        xpi.writestr("META-INF/mozilla.rsa", b"assinatura de mentira, so para o teste")
PY
}

echo
echo "Com um XPI assinado (de mentira):"
SAIDA="$TMP/com-extensao"
com_chrome "$TMP/ext-assinada"
ASSINADO="$TMP/ext-assinada/timbro-$VERSAO_DA_EXTENSAO-assinada.xpi"
xpi_de_mentira "$ASSINADO" "$VERSAO_DA_EXTENSAO" assinado
espera "publica" 'publica "$TMP/ext-assinada" "$SAIDA"'
espera "Timbro-Firefox.xpi é a cópia do XPI assinado" 'cmp -s "$ASSINADO" "$SAIDA/Timbro-Firefox.xpi"'
espera "não avisa que falta a extensão" '! grep -q "FALTA A EXTENSÃO" "$TMP/publica.log"'
confere_versao "$SAIDA" "$APP/Contents/Info.plist" com-extensao

echo
echo "Sem o XPI em build/extension, com um da mesma versão já publicado:"
espera "publica" 'publica "$TMP/sem-extensao" "$SAIDA"'
espera "mantém o XPI publicado" 'cmp -s "$ASSINADO" "$SAIDA/Timbro-Firefox.xpi"'
confere_versao "$SAIDA" "$APP/Contents/Info.plist" com-extensao

echo
echo "Com um XPI publicado de outra versão:"
xpi_de_mentira "$SAIDA/Timbro-Firefox.xpi" 0.0.1 assinado
espera "publica" 'publica "$TMP/sem-extensao" "$SAIDA"'
espera "apaga o XPI antigo e diz" \
  '[ ! -e "$SAIDA/Timbro-Firefox.xpi" ] && grep -q "Apagado o Timbro-Firefox.xpi antigo" "$TMP/publica.log"'
confere_versao "$SAIDA" "$APP/Contents/Info.plist" sem-extensao

# Daqui em diante, tudo é recusado, e a pasta de saída não pode mudar.
publicado="$(retrato "$SAIDA")"
intacta() { [ "$publicado" = "$(retrato "$SAIDA")" ]; }

echo
echo "Com um XPI sem assinatura no lugar do assinado:"
com_chrome "$TMP/ext-sem-assinatura"
xpi_de_mentira "$TMP/ext-sem-assinatura/timbro-$VERSAO_DA_EXTENSAO-assinada.xpi" \
  "$VERSAO_DA_EXTENSAO" sem-assinatura
espera "recusa e diz que não está assinado" \
  '! publica "$TMP/ext-sem-assinatura" "$SAIDA" && grep -q "não está assinado" "$TMP/publica.log"'
espera "a pasta de saída fica como estava" intacta

echo
echo "Sem o zip do Chrome:"
mkdir "$TMP/sem-chrome"
espera "recusa e diz como gerar" \
  '! publica "$TMP/sem-chrome" "$SAIDA" && grep -q "make ext-package" "$TMP/publica.log"'
espera "a pasta de saída fica como estava" intacta

echo
echo "Com um zip do Chrome de outra extensão no lugar:"
mkdir "$TMP/chrome-de-outra"
/usr/bin/python3 -I -B - "$MANIFESTO_DO_CHROME" "$TMP/chrome-de-outra/$PACOTE_DO_CHROME" <<'PY'
import json, sys, zipfile

with open(sys.argv[1], encoding="utf-8") as file:
    manifest = json.load(file)
manifest["key"] = "b3V0cmEga2V5"
with zipfile.ZipFile(sys.argv[2], "w") as package:
    package.writestr("manifest.json", json.dumps(manifest))
PY
espera "recusa e diz por quê" \
  '! publica "$TMP/chrome-de-outra" "$SAIDA" && grep -q "é de outra extensão" "$TMP/publica.log"'
espera "a pasta de saída fica como estava" intacta

echo
echo "Com um team ID que só está no zip do Chrome:"
printf 'DEVELOPMENT_TEAM = minimum_chrome_version\n' >"$TMP/falso-chrome.xcconfig"
espera "recusa e diz onde achou" \
  '! (export TIMBRO_RELEASE_XCCONFIGS="$TMP/falso-chrome.xcconfig" TIMBRO_RELEASE_SECURITY=/usr/bin/false
      publica "$TMP/sem-extensao" "$SAIDA") && grep -q "team ID em Timbro-Chrome.zip" "$TMP/publica.log"'
espera "não escreve o valor" '! grep -qi "minimum_chrome_version" "$TMP/publica.log"'
espera "a pasta de saída fica como estava" intacta

echo
echo "Com um team ID que está no app:"
printf 'DEVELOPMENT_TEAM = NSAudioCaptureUsageDescription\n' >"$TMP/falso.xcconfig"
espera "recusa e diz onde achou" \
  '! (export TIMBRO_RELEASE_XCCONFIGS="$TMP/falso.xcconfig" TIMBRO_RELEASE_SECURITY=/usr/bin/false
      publica "$TMP/sem-extensao" "$SAIDA") && grep -q "team ID em .*Info.plist" "$TMP/publica.log"'
espera "não escreve o valor" '! grep -qi "NSAudioCaptureUsageDescription" "$TMP/publica.log"'
espera "a pasta de saída fica como estava" intacta

echo
echo "Com um e-mail de certificado que está no app:"
cat >"$TMP/security-falso" <<'SH'
#!/bin/sh
[ "$1" = find-identity ] || exit 1
echo '  1) 0000000000000000000000000000000000000000 "Apple Development: timbro@kauanbarateli (FAKE000000)"'
SH
chmod +x "$TMP/security-falso"
espera "recusa e diz onde achou" \
  '! (export TIMBRO_RELEASE_XCCONFIGS="" TIMBRO_RELEASE_SECURITY="$TMP/security-falso"
      publica "$TMP/sem-extensao" "$SAIDA") && grep -q "e-mail do certificado em" "$TMP/publica.log"'
espera "não escreve o valor" '! grep -qi "timbro@kauanbarateli" "$TMP/publica.log"'
espera "a pasta de saída fica como estava" intacta

echo
echo "Sem certificado com que comparar:"
espera "recusa" \
  '! (export TIMBRO_RELEASE_XCCONFIGS="" TIMBRO_RELEASE_SECURITY=/usr/bin/false
      publica "$TMP/sem-extensao" "$SAIDA") && grep -q "RECUSADO: não consegui ler" "$TMP/publica.log"'
espera "a pasta de saída fica como estava" intacta

echo
espera "site/downloads ficou como estava" '[ "$antes_do_site" = "$(retrato "$RAIZ/site/downloads")" ]'

echo
if [ "$falhas" -gt 0 ]; then
  echo "make release: $falhas falha(s)."
  exit 1
fi
echo "make release: tudo certo."
