#!/usr/bin/env bash
# Gravação real com o motor pedido (apple|parakeet), sem fontes falsas: a faixa sintética de 3 vozes
# da prova A2 (~/TimbroProvas/A2/sintetico/3vozes.caf, 77 s) toca num Firefox de perfil descartável
# e entra pela captura de verdade (ScreenCaptureKit). Depois mede o WER do texto contra 3vozes.txt
# com o `score` de spikes/engines.
#
# Precisa: Timbro.app (build Debug) com Microfone e Gravação de Tela; para o Parakeet, o modelo em
# ~/Library/Application Support/Timbro/Modelos/parakeet-tdt-0.6b-v3 (README, "Para você usar o
# Parakeet agora"). Preferências descartáveis (--preferences-suite), destino e perfil do Firefox numa
# pasta temporária, Manter áudio desligado: a pasta da sessão some ao dispensar. Recusa rodar com
# outro Timbro aberto e só encerra o que abriu.
#
#   docs/evidencias/23/gravar-real.sh parakeet
#   docs/evidencias/23/gravar-real.sh apple
set -uo pipefail
ENGINE="${1:?passe apple ou parakeet}"
here="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$here/../../.." && pwd)"
APP="$ROOT/build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro"
TRACK="$HOME/TimbroProvas/A2/sintetico/3vozes.caf"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
suite="com.kauanbarateli.timbro.t23-gravacao-real"
W="$(mktemp -d)"

for p in $(pgrep -f "Timbro.app/Contents/MacOS/Timbro"); do
  [[ "$(ps -o comm= -p "$p")" == *"Timbro.app/Contents/MacOS/Timbro" ]] && { echo "Já há um Timbro aberto (pid $p)." >&2; exit 1; }
done
[[ -x "$APP" ]] || { echo "Não achei o Timbro em $APP (rode make build)." >&2; exit 1; }
[[ -f "$TRACK" ]] || { echo "Não achei $TRACK (faixas da prova A2)." >&2; exit 1; }

swiftc "$ROOT/docs/evidencias/01/timbro-debug.swift" -o "$W/timbro-debug" 2>/dev/null
DBG() { "$W/timbro-debug" "$@" >/dev/null 2>&1; }
field() { python3 -c "import json; d=json.load(open('$W/estado.json')); print($1)"; }
snap() { DBG dump-state "$W/estado.json"; sleep 0.5; }

afconvert -f WAVE -d LEI16@44100 -c 1 "$TRACK" "$W/3vozes.wav"
cat > "$W/tocar.html" <<'HTML'
<!doctype html><meta charset="utf-8"><title>Reunião de teste do agente</title>
<audio id="a" src="3vozes.wav"></audio>
<script>setTimeout(()=>document.getElementById('a').play(),5000)</script>
HTML
mkdir -p "$W/ff" "$W/reunioes"
cat > "$W/ff/user.js" <<'JS'
user_pref("media.autoplay.default", 0);
user_pref("media.autoplay.blocking_policy", 0);
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.aboutwelcome.enabled", false);
user_pref("datareporting.policy.dataSubmissionEnabled", false);
user_pref("toolkit.telemetry.reportingpolicy.firstRun", false);
JS

defaults delete "$suite" 2>/dev/null || true
"$APP" -capture.method screenCaptureKit --preferences-suite "$suite" > "$W/timbro.log" 2>&1 &
TPID=$!
mine_ff() { ps -axo pid,args | grep -F -- "--no-remote --profile $W/ff" | grep -v grep | awk '{print $1}'; }
cleanup() {
  kill "$TPID" 2>/dev/null; wait "$TPID" 2>/dev/null
  for f in $(mine_ff); do kill "$f" 2>/dev/null; done
  defaults delete "$suite" 2>/dev/null || true
  rm -rf "$W"
}
trap cleanup EXIT
sleep 4
DBG settings open transcricao; sleep 0.8
DBG settings parakeet-refresh; sleep 0.5
DBG settings engine "$ENGINE"; sleep 0.5
snap
echo "motor na janela: $(field "d['settings']['model']['engine']") | modelo do Parakeet: $(field "d['settings']['model']['parakeetModel']")"
[[ "$(field "d['settings']['model']['engine']")" == "$ENGINE" ]] || { echo "O motor $ENGINE não foi aceito." >&2; exit 1; }
DBG settings close; sleep 0.5
DBG settings set-destination "$W/reunioes"
DBG settings keep-audio off
DBG session choose-firefox
sleep 1
DBG session start
sleep 2
snap
echo "início: $(field "d['session']['state']") | faltam: $(field "d['session'].get('missingPermissions', [])")"
"/Applications/Firefox.app/Contents/MacOS/firefox" --no-remote --profile "$W/ff" "file://$W/tocar.html" > /dev/null 2>&1 &
disown
loud=0; n=0; end=$((SECONDS + 92))
while [[ $SECONDS -lt $end ]]; do
  snap
  lv="$(field "round(d['session']['levels']['remote'], 4)")"
  n=$((n + 1))
  python3 -c "import sys; sys.exit(0 if $lv >= 0.002 else 1)" && loud=$((loud + 1))
  sleep 1.5
done
echo "amostras da faixa remota com som: $loud de $n"
DBG session stop
t0=$SECONDS
for _ in $(seq 1 120); do
  sleep 2; snap
  st="$(field "d['session']['state']")"
  case "$st" in saved|failed|exportPending|needsPermission) break ;; esac
done
echo "fim: $st, $((SECONDS - t0)) s depois de encerrar | aviso do motor: '$(field "d.get('voices', {}).get('engineNote', '')")'"
M="$(ls -td "$HOME/Library/Application Support/Timbro/Sessoes"/*/ 2>/dev/null | head -1)"
[[ -n "$M" ]] && python3 -c "import json; m=json.load(open('${M}manifesto.json')); print('manifesto: motor', m.get('instructions', {}).get('engine'), '| método', m.get('captureMethod'))"
md="$(ls "$W/reunioes"/*.md 2>/dev/null | head -1)"
if [[ -n "$md" ]]; then
  cp "$md" "$here/gravacao-real/$ENGINE.md"
  python3 - "$md" "$W/run.json" "$ENGINE" "$TRACK" <<'PY'
import sys, json, re
md, out, engine, track = sys.argv[1:]
parts = re.findall(r"^\*\*\d\d:\d\d:\d\d · (.+?)\*\* (.*)$", open(md).read(), re.M)
text = " ".join(t for who, t in parts if who != "Você")
json.dump({"engine": "timbro-app", "model": f"{engine}-captura-real", "audio": track, "audioSeconds": 77.23,
           "loadSeconds": 0, "transcribeSeconds": 0, "peakFootprintMB": 0, "peakResidentMB": 0,
           "modelSizeMB": 0, "text": text}, open(out, "w"), ensure_ascii=False)
PY
  scorer="$ROOT/spikes/engines/.build/debug/timbro-engines"
  [[ -x "$scorer" ]] || scorer="$ROOT/spikes/engines/.build/release/timbro-engines"
  if [[ -x "$scorer" ]]; then
    "$scorer" score "$W/run.json" --roteiro "$ROOT/spikes/engines/fixtures/roteiro.json"
  else
    echo "Sem o timbro-engines compilado: o WER fica de fora (swift build --package-path spikes/engines)."
  fi
fi
DBG session dismiss
sleep 2
