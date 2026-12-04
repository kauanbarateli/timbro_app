#!/usr/bin/env bash
# `make status` (ticket 32): o que dá para saber do Timbro sem os ganchos de depuração, que só o
# build Debug tem. Só lê: o app instalado, a assinatura (sem imprimir o team), os processos, as
# sessões (só os estados) e para onde a ponte do navegador aponta.
#
# Só para testar: TIMBRO_APPLICATIONS_DIR, HOME, TIMBRO_CODESIGN e TIMBRO_PS, como no update-app.sh.
set -euo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$AQUI/bridge-hosts.sh"

APLICATIVOS="${TIMBRO_APPLICATIONS_DIR:-/Applications}"
DESTINO="$APLICATIVOS/Timbro.app"
PONTE="$DESTINO/Contents/Helpers/timbro-bridge"
SUPORTE="$HOME/Library/Application Support/Timbro"
COPIA_DEV="$SUPORTE/bin/timbro-bridge"
SOCKET="$SUPORTE/ponte.sock"
CODESIGN="${TIMBRO_CODESIGN:-/usr/bin/codesign}"
XCCONFIG="$AQUI/../Signing.local.xcconfig"

campo_do_app() { /usr/bin/plutil -extract "$1" raw -o - "$DESTINO/Contents/Info.plist" 2>/dev/null || true; }
nome="$(campo_do_app CFBundleExecutable)"
INSTALADO="$DESTINO/Contents/MacOS/${nome:-Timbro}"

if [ -x "$INSTALADO" ]; then
  echo "Instalado:   $DESTINO, versão $(campo_do_app CFBundleShortVersionString), compilado em $(stat -f '%Sm' -t '%d/%m às %Hh%M' "$INSTALADO")"
  team="$("$CODESIGN" -dvv "$DESTINO" 2>&1 | sed -n 's/^TeamIdentifier=//p' | sed 's/^not set$//' | head -n 1 || true)"
  daqui="$(sed -n 's/^DEVELOPMENT_TEAM *= *//p' "$XCCONFIG" 2>/dev/null | head -n 1 || true)"
  if [ -z "$team" ]; then
    echo "Assinatura:  ad hoc (o macOS pede as permissões de novo a cada versão)"
  elif [ -z "$daqui" ]; then
    echo "Assinatura:  com certificado (este checkout não tem App/Signing.local.xcconfig para comparar)"
  elif [ "$team" = "$daqui" ]; then
    echo "Assinatura:  com o mesmo team do make signing deste checkout"
  else
    echo "Assinatura:  com um team diferente do App/Signing.local.xcconfig deste checkout"
  fi
else
  echo "Instalado:   nada em $DESTINO (a primeira instalação é o make install)"
fi

/usr/bin/python3 -I "$AQUI/app-state.py" situacao "$INSTALADO"

for navegador in $NAVEGADORES; do
  manifesto="$(manifesto_do "$navegador")"
  [ -f "$manifesto" ] || continue
  caminho="$(campo_do_manifesto "$manifesto" path)"
  case "$caminho" in
    "$PONTE") destino="o app instalado" ;;
    "$COPIA_DEV") destino="a cópia de desenvolvimento (make install-host)" ;;
    *) destino="$caminho" ;;
  esac
  echo "Ponte:       $(nome_do "$navegador") aponta para $destino"
done

servidores=""
if [ -S "$SOCKET" ]; then
  servidores="$( (/usr/sbin/lsof -U -F pn 2>/dev/null || true) \
    | awk -v s="n$SOCKET" '/^p/ { p = substr($0, 2) } $0 == s { print p }' | sort -u)"
fi
if [ -n "$servidores" ]; then
  for pid in $servidores; do
    echo "Socket:      a ponte está servida pelo PID $pid: $(ps -ww -o comm= -p "$pid" 2>/dev/null || echo '?')"
  done
else
  echo "Socket:      nenhum Timbro está servindo a ponte"
fi
