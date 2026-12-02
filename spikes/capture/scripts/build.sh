#!/bin/zsh
# Compila o timbro-spike (release) e monta o TimbroSpike.app assinado com a identidade Apple Development.
#
# O executável solto (.build/release/timbro-spike) roda pelo Terminal, e o macOS pede as permissões
# para o app do terminal. O TimbroSpike.app tem identidade própria (dev.timbro.spike): as permissões
# ficam com ele e valem de qualquer terminal. Rode pelo app com scripts/spike-app.
set -euo pipefail
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
cd "${0:A:h}/.."

swift build -c release

APP=.build/TimbroSpike.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/timbro-spike "$APP/Contents/MacOS/timbro-spike"
cp Sources/TimbroSpike/Info.plist "$APP/Contents/Info.plist"

IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
if [[ -z "${IDENTITY:-}" ]]; then
  echo "aviso: sem identidade Apple Development; assinando ad-hoc (as permissões podem ser pedidas de novo a cada build)" >&2
  IDENTITY="-"
fi
codesign --force --sign "$IDENTITY" --identifier dev.timbro.spike "$APP"
codesign --verify --verbose=1 "$APP" 2>&1 | tail -1
echo "Pronto: $APP"
echo "  Terminal:   .build/release/timbro-spike <comando>"
echo "  App (permissões próprias): scripts/spike-app <comando>"
