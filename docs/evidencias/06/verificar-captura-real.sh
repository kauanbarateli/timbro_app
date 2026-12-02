#!/bin/bash
# Verifica, no app de verdade (sem --fake-session) e com o ScreenCaptureKit, que a faixa remota
# pega o Firefox que toca, mesmo com outro Firefox aberto (o do dia a dia) e mesmo quando o que toca
# abre DEPOIS de a gravação começar. É a investigação de 02/12 (README, "Captura real em 02/12").
#
# O Firefox de teste é um perfil descartável (`--no-remote --profile`), com uma página que repete
# uma voz sintética (`say`, Eddy). Mesmo bundle ID do Firefox de verdade, outro processo. O nível da
# faixa remota vem do `dump-state` (`session.levels.remote`, RMS de 0 a 1) a cada ~1 s: nenhum áudio
# é guardado (Manter áudio fica desligado e a pasta da sessão some ao dispensar).
#
#   A  o Firefox de teste abre 3 s DEPOIS de a gravação começar (o filtro já foi montado)
#   B  o Firefox de teste já está aberto e tocando quando a gravação começa
#
# Precisa que o Timbro.app já tenha Microfone e Gravação de Tela (o roteiro não aceita diálogo
# nenhum: se o macOS pedir, ele para e conta). Sem argumento usa o build Debug deste worktree; com um
# caminho de `Timbro` como argumento verifica aquele build, e então o resultado é só informativo
# (serve para ver a falha no build antigo).
#
# Só encerra os processos que ele mesmo iniciou, pelo PID e pelo perfil temporário. Não toca no
# Firefox de quem está usando a máquina, e recusa rodar se já houver um Timbro aberto.
#
#   docs/evidencias/06/verificar-captura-real.sh [caminho/para/Timbro]
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
informative=0
if [[ $# -ge 1 ]]; then app="$1"; informative=1
else app="$root/build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro"; fi
firefox="/Applications/Firefox.app/Contents/MacOS/firefox"
work="$(mktemp -d)"
suite="com.kauanbarateli.timbro.t06-captura-real"
out="$here/captura-real"
pid=""
failures=0

mine_firefox() { ps -axo pid,args | grep -F -- "--no-remote --profile $work/ff" | grep -v grep | awk '{print $1}'; }
stop_firefox() { local p; for p in $(mine_firefox); do kill "$p" 2>/dev/null || true; done; }
cleanup() {
  [[ -n "$pid" ]] && { kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; }
  stop_firefox
  defaults delete "$suite" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

timbro_open() {
  local p
  for p in $(pgrep -f "Timbro.app/Contents/MacOS/Timbro"); do
    [[ "$(ps -o comm= -p "$p")" == *"Timbro.app/Contents/MacOS/Timbro" ]] && return 0
  done
  return 1
}
if timbro_open; then
  echo "Já existe um Timbro aberto. Feche-o antes, para ele não receber os comandos de teste." >&2
  exit 1
fi
[[ -x "$app" ]] || { echo "Não achei o Timbro em $app (rode make build)." >&2; exit 1; }
[[ -x "$firefox" ]] || { echo "Não achei o Firefox em /Applications." >&2; exit 1; }

mkdir -p "$out" "$work/ff" "$work/Destino"
swiftc "$here/../01/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null
tool() { "$work/timbro-debug" "$@"; }
defaults delete "$suite" 2>/dev/null || true

# A voz sintética em laço e as preferências do perfil de teste.
say -v "Eddy (Português (Brasil))" -o "$work/voz.aiff" \
  "Bom dia. Esta é uma voz sintética para a prova de captura. Estamos conferindo se o som do navegador chega à faixa remota. Repetindo: bom dia, esta é uma voz sintética, e o som do navegador chega à faixa remota." >/dev/null 2>&1
afconvert -f WAVE -d LEI16@44100 -c 1 "$work/voz.aiff" "$work/voz.wav"
cat > "$work/tocar.html" <<'HTML'
<!doctype html><meta charset="utf-8"><title>Reunião de teste do agente</title>
<audio id="a" src="voz.wav" loop></audio>
<script>document.getElementById('a').play()</script>
HTML
cat > "$work/ff/user.js" <<'JS'
user_pref("media.autoplay.default", 0);
user_pref("media.autoplay.blocking_policy", 0);
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.aboutwelcome.enabled", false);
user_pref("datareporting.policy.dataSubmissionEnabled", false);
user_pref("toolkit.telemetry.reportingpolicy.firstRun", false);
JS

open_test_firefox() {
  "$firefox" --no-remote --profile "$work/ff" "file://$work/tocar.html" >/dev/null 2>&1 &
  disown  # sem o aviso "Terminated" do shell quando o roteiro o encerra
}
launch_timbro() {
  "$app" -capture.method screenCaptureKit --preferences-suite "$suite" >"$work/timbro.log" 2>&1 &
  pid=$!
  sleep 4
}
quit_timbro() {
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
  sleep 1
}
field() { python3 -c "import json; d=json.load(open('$work/s.json')); print($1)"; }
snapshot() { tool dump-state "$work/s.json"; sleep 0.6; }
wait_for_end() {
  local kind
  for _ in $(seq 1 90); do
    snapshot
    kind="$(field "d['session']['state']")"
    case "$kind" in saved|failed|exportPending|needsPermission) echo "$kind"; return 0 ;; esac
    sleep 2
  done
  echo "$kind"
}
sessions_count() { ls "$HOME/Library/Application Support/Timbro/Sessoes" 2>/dev/null | wc -l | tr -d ' '; }

# measure <rótulo> <segundos>: amostra o nível da faixa remota; devolve "pico n_com_som n_amostras"
measure() {
  local label="$1" seconds="$2" series="" peak=0 loud=0 n=0 level
  local end=$((SECONDS + seconds))
  while [[ $SECONDS -lt $end ]]; do
    snapshot
    level="$(field "round(d['session']['levels']['remote'], 4)")"
    series+="$level "
    n=$((n + 1))
    if python3 -c "import sys; sys.exit(0 if $level >= 0.002 else 1)"; then loud=$((loud + 1)); fi
    peak="$(python3 -c "print(max($peak, $level))")"
  done
  echo "  [$label] níveis da faixa remota (RMS 0-1, ~1 por s): $series" >&2
  echo "$peak $loud $n"
}

run_scenario() { # run_scenario <A|B>
  local name="$1" before after result peak loud n kind
  before="$(sessions_count)"
  launch_timbro
  tool settings set-destination "$work/Destino"
  tool settings keep-audio off
  tool session choose-firefox
  sleep 1
  if [[ "$name" == B ]]; then
    open_test_firefox
    sleep 8
  fi
  tool session start
  sleep 2
  snapshot
  local state
  state="$(field "d['session']['state']")"
  if [[ "$state" != recording ]]; then
    echo "  FALHOU  a gravação não começou (estado: $state; faltam: $(field "d['session'].get('missingPermissions', [])"))"
    failures=$((failures + 1))
    tool session dismiss; sleep 1
    quit_timbro
    return
  fi
  if [[ "$name" == A ]]; then
    sleep 3
    open_test_firefox
    sleep 5  # a página abre e começa a tocar
  fi
  result="$(measure "$name" 12)"
  read -r peak loud n <<<"$result"
  echo "  [$name] pico $peak; amostras com som (>= 0,002): $loud de $n"
  tool session stop
  kind="$(wait_for_end)"
  echo "  [$name] a sessão terminou em: $kind"
  tool session dismiss
  sleep 2
  stop_firefox
  quit_timbro
  after="$(sessions_count)"
  if [[ "$informative" == 1 ]]; then
    echo "  info    cenário $name no build informado: $loud de $n amostras com som"
  elif [[ "$loud" -ge $((n / 2)) ]]; then
    echo "  ok      cenário $name: a faixa remota tem o som do Firefox de teste ($loud de $n amostras)"
  else
    echo "  FALHOU  cenário $name: a faixa remota ficou muda ($loud de $n amostras com som)"
    failures=$((failures + 1))
  fi
  if [[ "$after" != "$before" ]]; then
    echo "  AVISO   a pasta de sessões tinha $before itens e agora tem $after: apague a sobra à mão"
  fi
}

main() {
  echo "Timbro real com ScreenCaptureKit, macOS $(sw_vers -productVersion)"
  echo "Firefox em execução antes do teste (processos principais): $(ps -axo args | grep -c '^/Applications/Firefox.app/Contents/MacOS/firefox ')"
  echo
  echo "== A · o Firefox de teste abre depois de a gravação começar =="
  run_scenario A
  echo
  echo "== B · o Firefox de teste já estava aberto e tocando =="
  run_scenario B
  echo
  if [[ "$informative" == 1 ]]; then echo "Fim (informativo)."
  elif [[ $failures -eq 0 ]]; then echo "Tudo certo."
  else echo "$failures verificação(ões) falharam."; fi
  [[ "$informative" == 1 || $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria os processos.
result_file="$out/resultado.txt"
[[ "$informative" == 1 ]] && result_file="$out/resultado-build-informado.txt"
main > "$result_file" 2>&1
status=$?
cat "$result_file"
exit "$status"
