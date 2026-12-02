# Para os fluxos do ticket 19, com `source`: roda a verificação numa cópia do Timbro que não ouve os
# outros nem é ouvida por eles. As notificações `com.kauanbarateli.timbro.debug.*` chegam a todo
# build Debug aberto, inclusive o de quem usa a máquina. A cópia ganha outro nome de app e de
# executável (o `pgrep` dos outros fluxos não a vê), outro identificador (preferências próprias) e um
# prefixo de depuração do mesmo tamanho, trocado no binário e nos ganchos.

isolated_prefix="timbro.t19ab." # mesmo comprimento de "timbro.debug."

swap_prefix() { # swap_prefix <origem> <destino>
  python3 - "$1" "$2" "$isolated_prefix" <<'PY'
import sys
data = open(sys.argv[1], "rb").read()
old, new = b"timbro.debug.", sys.argv[3].encode()
if old not in data or len(old) != len(new):
    sys.exit(f"não consegui trocar o prefixo de depuração em {sys.argv[1]}")
open(sys.argv[2], "wb").write(data.replace(old, new))
PY
}

isolate_app() { # isolate_app <executável do Timbro> <pasta> <nome>: escreve o executável da cópia
  local source="${1%/Contents/MacOS/*}" copy="$2/$3.app"
  ditto "$source" "$copy" || return 1
  mv "$copy/Contents/MacOS/Timbro" "$copy/Contents/MacOS/$3" || return 1
  plutil -replace CFBundleExecutable -string "$3" "$copy/Contents/Info.plist" || return 1
  plutil -replace CFBundleIdentifier -string "com.kauanbarateli.timbro.t19ab.$3" \
    "$copy/Contents/Info.plist" || return 1
  swap_prefix "$copy/Contents/MacOS/$3" "$copy/Contents/MacOS/$3" || return 1
  codesign --force --sign - "$copy" >/dev/null 2>&1 || return 1
  echo "$copy/Contents/MacOS/$3"
}

# O painel de teste aberto toma o teclado, e um clique fora o fecha. Então a parte ao vivo só começa
# com o Mac parado e para na primeira tecla ou clique de verdade: o que a pessoa digitasse iria para
# o painel de teste, e o resultado não valeria.
live_since=""
input_age() { # segundos desde a última tecla ou clique vindos do hardware
  python3 - <<'PY'
import ctypes, ctypes.util
age = ctypes.CDLL(ctypes.util.find_library("CoreGraphics")).CGEventSourceSecondsSinceLastEventType
age.restype, age.argtypes = ctypes.c_double, [ctypes.c_int32, ctypes.c_uint32]
print(int(min(age(1, kind) for kind in (1, 3, 10, 25))))  # cliques e tecla
PY
}
deadline=$(($(date +%s) + 2700)) # 45 min para achar as pausas
wait_idle() { # espera 60 s sem teclado nem clique e passa a vigiar
  while [[ "$(input_age)" -lt 60 ]]; do
    if [[ "$(date +%s)" -ge "$deadline" ]]; then
      echo "   ABORTADO: o Mac não ficou parado a tempo."
      exit 5
    fi
    sleep 5
  done
  live_since="$(date +%s)"
}
guard_input() {
  [[ -n "$live_since" ]] || return 0
  if (( $(input_age) < $(date +%s) - live_since )); then
    echo "   ABORTADO: houve tecla ou clique durante a verificação; rode de novo com o Mac parado."
    exit 4
  fi
}

build_tool() { # build_tool <gancho.swift> <saída>: compila o gancho com o prefixo da cópia
  swap_prefix "$1" "$2.swift" || return 1
  swiftc "$2.swift" -o "$2" 2>/dev/null
}
