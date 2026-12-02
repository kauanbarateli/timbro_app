#!/bin/bash
# Verifica **Abrir ao iniciar sessão** e o tema da janela de Configurações no app de verdade (build
# Debug, `--fake-session --preferences-suite`): o registrador é o falso, nada chega ao macOS, e as
# preferências ficam num conjunto só desta verificação. O resto é o código real: `Preferences`,
# `LoginItemSetting`, a janela e as cores dela.
#
#   A  primeiro uso: o interruptor nasce ligado e o app registra uma vez
#   B  desligado no interruptor: remove o registro; fechar e abrir o app não registra de novo
#   C  tirado "em Ajustes do Sistema": o app respeita, mostra desligado e não registra de novo
#   D  bloqueado e recusado pelo macOS: os avisos, **Abrir Ajustes do Mac** e a volta ao normal
#   E  tema: a janela segue a aparência do macOS; forçada para claro e escuro, muda junto
#   F  acessibilidade: a aba Geral, as cinco abas e o interruptor com nome e valor
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas e as preferências que
# usou. Para com outro Timbro aberto: as notificações de depuração chegam a todos.
#
#   docs/evidencias/18/verificar-inicio-e-tema.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
app="$root/build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro"
out="$here/inicio-e-tema"
tree="$here/../19/arvore.py"
work="$(mktemp -d)"
suite="com.kauanbarateli.timbro.t18-inicio"
pid=""
failures=0
exec 3>&2 # o terminal de verdade, para o aviso de aborto aparecer apesar do redirecionamento

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

# O `ps -o comm=` evita confundir este script, que traz o caminho do app no texto, com um Timbro.
foreign() {
  local other
  for other in $(pgrep -f "Timbro.app/Contents/MacOS/Timbro"); do
    [[ "$other" != "$pid" && "$(ps -o comm= -p "$other" 2>/dev/null)" == *"Timbro.app/Contents/MacOS/Timbro" ]] && return 0
  done
  return 1
}
if foreign; then
  echo "Já existe um Timbro aberto. Feche-o antes, para ele não receber os comandos de teste." >&2
  exit 1
fi

[[ -x "$app" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out/janela-real"
swiftc "$here/../01/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null
defaults delete "$suite" 2>/dev/null || true

tool() {
  if foreign; then
    echo "  ABORTADO  apareceu outro Timbro aberto; rode de novo quando ele fechar." | tee /dev/fd/3
    exit 3
  fi
  "$work/timbro-debug" "$@"
}
launch() {
  TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  sleep 2.5
}
quit_app() {
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
  sleep 1
}
scrub() { # troca o diretório pessoal por ~, para a evidência não levar o nome da conta
  [[ -f "$1" ]] && python3 - "$1" <<'PY'
import os, sys
home = os.environ["HOME"]
text = open(sys.argv[1]).read()
open(sys.argv[1], "w").write(text.replace(home.replace("/", "\\/"), "~").replace(home, "~"))
PY
}
forget_front() { # o app que estava na frente no Mac não importa aqui, e não vai para a evidência
  python3 - "$1" <<'PY2'
import json, sys
state = json.load(open(sys.argv[1]))
state.pop("frontmostApp", None)
json.dump(state, open(sys.argv[1], "w"), ensure_ascii=False, indent=2, sort_keys=True)
PY2
}
dump() { tool dump-state "$out/$1.json"; sleep 0.5; scrub "$out/$1.json"; forget_front "$out/$1.json"; }
settings() { tool settings "$@"; sleep 0.4; }
field() { python3 -c "import json; d=json.load(open('$out/$1.json')); print($2)"; }
check() { # check <descrição> <arquivo de estado> <expressão python sobre d que deve ser verdadeira>
  if [[ "$(field "$2" "bool($3)" 2>&1)" == "True" ]]; then
    echo "  ok      $1"
  else
    echo "  FALHOU  $1"
    failures=$((failures + 1))
  fi
}
check_file() { # check_file <descrição> <comando de teste>
  if eval "$2" >/dev/null 2>&1; then echo "  ok      $1"; else echo "  FALHOU  $1"; failures=$((failures + 1)); fi
}
login="d['settings']['loginItem']"
stored="d['settings']['stored']"

main() {
  echo "Timbro com --fake-session e --preferences-suite, macOS $(sw_vers -productVersion)"
  real_before="$(defaults read com.kauanbarateli.timbro general.openAtLogin 2>/dev/null || echo ausente)"
  echo

  echo "== A · primeiro uso =="
  launch
  dump A-primeiro-uso
  check "o registrador é o falso" A-primeiro-uso "$login['registrar']=='falso' and $login['canChange']"
  check "o interruptor nasce ligado, sem aviso" A-primeiro-uso "$login['isOn'] and $login['notice']==''"
  check "registrou uma vez" A-primeiro-uso "$login['calls']==['register'] and $login['status']=='enabled'"
  check "as preferências guardam a escolha" A-primeiro-uso "$stored['openAtLogin'] and $stored['openAtLoginApplied']"

  echo
  echo "== B · desligar e reabrir =="
  settings open geral; sleep 0.5
  settings open-at-login off
  dump B1-desligado
  check "a janela está na aba Geral" B1-desligado "d['settings']['isOpen'] and d['settings']['tab']=='general'"
  check "desligado: removeu o registro" B1-desligado "not $login['isOn'] and $login['calls'][-1]=='unregister' and not $stored['openAtLogin']"
  settings snapshot "$out/janela-real/geral-desligado.png"
  quit_app
  launch
  dump B2-reaberto
  check "reaberto: continua desligado e não registrou de novo" B2-reaberto "not $login['isOn'] and $login['calls']==[] and not $stored['openAtLogin']"
  settings open geral; sleep 0.5
  settings open-at-login on
  dump B3-religado
  check "religado: registrou" B3-religado "$login['isOn'] and $login['calls']==['register'] and $stored['openAtLogin']"

  echo
  echo "== C · tirado em Ajustes do Sistema =="
  settings login-item removed
  dump C1-tirado
  check "o app respeita e mostra desligado" C1-tirado "not $login['isOn'] and not $stored['openAtLogin'] and $login['calls']==['register']"
  quit_app
  launch
  dump C2-reaberto
  check "reaberto: não registra por conta própria" C2-reaberto "not $login['isOn'] and $login['calls']==[]"

  echo
  echo "== D · bloqueado e recusado =="
  settings open geral; sleep 0.5
  settings open-at-login on
  settings login-item approval
  dump D1-bloqueado
  check "bloqueado: ligado, com o aviso" D1-bloqueado "$login['isOn'] and $login['notice']=='requiresApproval'"
  settings snapshot "$out/janela-real/geral-bloqueado.png"
  settings login-item-settings
  dump D2-abriu-ajustes
  check "Abrir Ajustes do Mac chega ao registrador" D2-abriu-ajustes "$login['calls'][-1]=='openSystemSettings'"
  settings login-item allow
  dump D3-liberado
  check "liberado: o aviso some" D3-liberado "$login['isOn'] and $login['notice']==''"
  settings open-at-login off
  settings login-item fail
  settings open-at-login on
  dump D4-recusado
  check "recusado: volta a desligado e diz por quê" D4-recusado "not $login['isOn'] and $login['notice'].startswith('failed:') and not $stored['openAtLogin']"
  settings snapshot "$out/janela-real/geral-recusado.png"
  settings open-at-login on
  dump D5-de-novo
  check "tentar de novo funciona e limpa o aviso" D5-de-novo "$login['isOn'] and $login['notice']==''"

  echo
  echo "== E · tema =="
  system="$([[ "$(defaults read -g AppleInterfaceStyle 2>/dev/null)" == "Dark" ]] && echo escuro || echo claro)"
  dump E0-sistema
  check "sem forçar, a janela segue o macOS (agora $system)" E0-sistema "d['settings']['theme']=={'window':'$system','forced':False}"
  for theme in claro escuro; do
    settings appearance "$theme"; sleep 0.4
    dump "E1-$theme"
    check "forçada para $theme, a janela muda sem reabrir" "E1-$theme" "d['settings']['theme']=={'window':'$theme','forced':True}"
    for tab in geral aparencia arquivos integracoes instrucoes; do
      settings open "$tab"; sleep 0.5
      settings snapshot "$out/janela-real/$theme-$tab.png"
    done
  done
  settings appearance sistema
  dump E2-de-volta
  check "de volta ao sistema" E2-de-volta "d['settings']['theme']=={'window':'$system','forced':False}"

  echo
  echo "== F · acessibilidade =="
  settings open geral; sleep 1.2
  tool dump-accessibility "$out/F-acessibilidade.json"; sleep 0.8
  scrub "$out/F-acessibilidade.json"
  python3 "$tree" controls "$out/F-acessibilidade.json" settings > "$out/F-controles.txt"
  check_file "as cinco abas são botões com nome, Geral selecionada" \
    "grep -q 'Geral \\[selecionado' '$out/F-controles.txt' && python3 '$tree' settings-tabs '$out/F-acessibilidade.json' | grep -qx True"
  check_file "o interruptor tem o nome Abrir ao iniciar sessão" "grep -q 'Abrir ao iniciar sessão' '$out/F-controles.txt'"
  settings close
  quit_app

  echo
  real_after="$(defaults read com.kauanbarateli.timbro general.openAtLogin 2>/dev/null || echo ausente)"
  check_file "as preferências de verdade não foram tocadas (general.openAtLogin: $real_after)" \
    "[[ '$real_before' == '$real_after' ]]"

  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
mkdir -p "$out"
main > "$out/resultado.txt" 2>&1
status=$?
cat "$out/resultado.txt"
exit "$status"
