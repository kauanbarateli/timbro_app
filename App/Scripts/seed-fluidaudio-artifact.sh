#!/bin/bash
# Semeia o binário NemoTextProcessing, que o FluidAudio declara como dependência, na pasta de
# trabalho do SwiftPM, para ele não tentar baixá-lo. Em algumas redes esse download do SwiftPM trava
# em 0 byte enquanto o curl baixa em segundos (spikes/engines/README.md). O arquivo é o mesmo, com o
# mesmo SHA-256 que o Package.swift do FluidAudio 0.18.5 exige.
#
# Uso: seed-fluidaudio-artifact.sh <pasta>
#   <pasta> é a que tem o workspace-state.json do SwiftPM: Packages/TimbroKit/.build para o
#   `swift test`, build/DerivedData/SourcePackages para o xcodebuild.
# Idempotente: se o artefato já está registrado, não faz nada. Não precisa de rede se o zip já está
# no cache. Nunca usa sudo.
set -euo pipefail

work="${1:?uso: seed-fluidaudio-artifact.sh <pasta-de-trabalho-do-swiftpm>}"
url="https://github.com/FluidInference/text-processing-rs/releases/download/v0.3.4/NemoTextProcessing.xcframework.zip"
sha="fdfebc5ce0938624435aa217d5425394f0b946cc0dd47bd01b66917e671be851"
package_url="https://github.com/FluidInference/FluidAudio.git"
cache="${TIMBRO_NEMO_ZIP:-$HOME/Library/Caches/Timbro/NemoTextProcessing-0.3.4.xcframework.zip}"
# Onde a Prova A2 (ticket 04) já o deixou.
legacy="$HOME/TimbroProvas/modelos/codigo/NemoTextProcessing.xcframework.zip"

mkdir -p "$work"
work="$(cd "$work" && pwd)"
target="$work/artifacts/fluidaudio/NemoTextProcessing"
framework="$target/NemoTextProcessing.xcframework"

checksum() { shasum -a 256 "$1" | awk '{print $1}'; }

if [[ -d "$framework" ]] && /usr/bin/python3 -I - "$work/workspace-state.json" <<'PY'
import json, sys
try:
    state = json.load(open(sys.argv[1]))
except OSError:
    sys.exit(1)
sys.exit(0 if any(a.get("targetName") == "NemoTextProcessing" for a in state["object"]["artifacts"]) else 1)
PY
then
  exit 0
fi

if [[ ! -f "$cache" ]]; then
  mkdir -p "$(dirname "$cache")"
  if [[ -f "$legacy" ]]; then
    cp "$legacy" "$cache"
  else
    echo "Baixando NemoTextProcessing (dependência do FluidAudio)…"
    curl --fail --silent --show-error --location --max-time 300 --output "$cache.part" "$url"
    mv "$cache.part" "$cache"
  fi
fi
if [[ "$(checksum "$cache")" != "$sha" ]]; then
  echo "O SHA-256 de $cache não é o esperado. Apague o arquivo e rode de novo." >&2
  exit 1
fi

rm -rf "$target"
mkdir -p "$target"
unzip -q "$cache" -d "$target"

/usr/bin/python3 -I - "$work/workspace-state.json" "$framework" "$url" "$sha" "$package_url" <<'PY'
import json, os, sys

path, framework, url, sha, package_url = sys.argv[1:]
if os.path.exists(path):
    state = json.load(open(path))
else:
    state = {"object": {"artifacts": [], "dependencies": [], "prebuilts": []}, "version": 7}
artifacts = [a for a in state["object"]["artifacts"] if a.get("targetName") != "NemoTextProcessing"]
artifacts.append({
    "kind": {"xcframework": {}},
    "packageRef": {
        "identity": "fluidaudio",
        "kind": "remoteSourceControl",
        "location": package_url,
        "name": "FluidAudio",
    },
    "path": framework,
    "source": {"checksum": sha, "type": "remote", "url": url},
    "targetName": "NemoTextProcessing",
})
state["object"]["artifacts"] = artifacts
with open(path, "w") as out:
    json.dump(state, out, indent=2, sort_keys=True)
PY
echo "NemoTextProcessing semeado em $work."
