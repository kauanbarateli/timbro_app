#!/bin/bash
# Mede Debug contra Release (ticket 32) no `TimbroKit`, com o motor de verdade e áudio sintético:
#
#   - separação de vozes por etapa e Parakeet por arquivo (medida/MedidaReleaseTests.swift, que
#     este roteiro copia para os testes, roda e apaga);
#   - a espera depois de parar de uma gravação falsa de 30 min (`waitAfterStopping`, ticket 28).
#
# Em pares, Debug e logo depois Release, com a carga da máquina anotada antes de cada rodada. Sem
# som, sem microfone, sem rede e sem permissão do macOS. Os modelos são clonados (APFS) numa pasta
# temporária, para nenhuma falha de carga apagar o cache de verdade. Nada é baixado.
#
#   docs/evidencias/32/medir.sh [rodadas das etapas, padrão 3] [rodadas da espera, padrão 2] [passada]
#
# A passada dá nome aos arquivos (medidas/etapas-<passada>.txt e espera-<passada>.txt), para uma
# segunda medida não apagar a primeira.
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
kit="$root/Packages/TimbroKit"
audio="${TIMBRO_SINTETICO:-$HOME/TimbroProvas/A2/sintetico}"
cache="$HOME/Library/Application Support/FluidAudio/Models"
stage_rounds="${1:-3}"
wait_rounds="${2:-2}"
pass="${3:-1}"
out="$here/medidas"
harness="$kit/Tests/TimbroKitTests/MedidaReleaseTests.swift"
work="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -f "$harness"; rm -rf "$work"' EXIT

[[ -f "$audio/hora.caf" && -f "$audio/longa.caf" ]] || { echo "Faltam as faixas em $audio" >&2; exit 1; }
mkdir -p "$work/modelos" "$out"
for model in speaker-diarization parakeet-tdt-0.6b-v3; do
  [[ -d "$cache/$model" ]] || { echo "Falta o modelo $model em $cache (não baixo nada)" >&2; exit 1; }
  cp -Rc "$cache/$model" "$work/modelos/$model"
done

cp "$here/medida/MedidaReleaseTests.swift" "$harness"
for config in debug release; do
  echo "Compilando os testes em $config…"
  swift test --package-path "$kit" -c "$config" --filter nenhum-teste-aqui >"$work/build-$config.log" 2>&1 ||
    { tail -30 "$work/build-$config.log"; exit 1; }
done

load() { uptime | sed 's/.*load averages*: //'; }
# Quanto os outros processos usavam de CPU naquele instante (% de um núcleo), e quantos testes ou
# compilações de outras sessões estavam no ar: a carga média sozinha atrasa um minuto.
busy() {
  ps -A -o %cpu=,command= | awk '{ s += $1 } /swiftpm-testing-helper|swift-build|xcodebuild/ { n++ }
    END { printf "CPU em uso %.0f%%, %d teste(s) ou compilação(ões) no ar", s, n }'
}
run() { # run <config> <filtro> <log>: roda os testes já compilados
  swift test --package-path "$kit" -c "$1" --skip-build --filter "$2" >"$3" 2>&1 ||
    { echo "  FALHOU ($1 $2):"; grep -E "✘|error|Expectation" "$3" | head -20; return 1; }
}
stages() { # stages <config> <rótulo> <arquivo>
  TIMBRO_MEDIDA_AUDIO="$audio" TIMBRO_MEDIDA_MODELOS="$work/modelos" TIMBRO_MEDIDA_SAIDA="$3" \
    TIMBRO_MEDIDA_ROTULO="$2" run "$1" MedidaReleaseTests "$work/etapas-$2.log"
}

# Uma passada de aquecimento, descartada: a primeira carga de um modelo num caminho novo compila
# para o Neural Engine.
echo "Aquecendo…"
stages release aquecimento "$work/aquecimento.txt" || exit 1

report="$out/etapas-$pass.txt"
: >"$report"
for round in $(seq 1 "$stage_rounds"); do
  for config in debug release; do
    echo "rodada $round $config carga $(load), $(busy)" | tee -a "$report"
    stages "$config" "$config" "$report"
    echo "rodada $round $config depois carga $(load), $(busy)" >>"$report"
  done
done
echo "fim carga $(load)" >>"$report"

for round in $(seq 1 "$wait_rounds"); do
  for config in debug release; do
    before="$(load), $(busy)"
    echo "espera $round $config carga $before"
    folder="$work/espera-$config-$round"
    TIMBRO_LIVE_AUDIO="$audio" TIMBRO_LIVE_OUT="$folder" \
      TIMBRO_LIVE_DIARIZATION_MODELS="$work/modelos" \
      run "$config" waitAfterStopping "$work/espera-$config-$round.log"
    {
      echo "rodada $round · $config · carga antes: $before · depois: $(load), $(busy)"
      cat "$folder/espera.txt" 2>/dev/null || echo "(sem relatório)"
      echo
    } >>"$out/espera-$pass.txt.novo"
  done
done
mv -f "$out/espera-$pass.txt.novo" "$out/espera-$pass.txt" 2>/dev/null
echo "Pronto: $out"
