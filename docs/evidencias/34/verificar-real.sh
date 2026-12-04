#!/bin/bash
# A AssemblyAI de verdade (ticket 34), só com áudio sintético gerado na hora pelo `say` (que escreve
# arquivo, sem tocar som) a partir de frases inventadas. Nenhuma reunião real é lida ou enviada.
#
#   --so-gerar          gera o áudio sintético numa pasta temporária, diz o tamanho e apaga
#   --so-conferir       não gasta: diz de onde a chave viria (sem lê-la) e o custo esperado
#   --gastar-a-nuvem    **gasta o saldo da conta**: confere a chave, envia as duas faixas, espera,
#                       grava o que veio e apaga as transcrições no serviço
#
# A chave vem de `ASSEMBLYAI_API_KEY`, se estiver no ambiente, ou do item que o Timbro guarda no
# Keychain quando ela é salva em Configurações › Transcrição. Ela nunca é impressa nem gravada.
# Lendo do Keychain, o macOS pede permissão para o executável de teste do Swift: use **Permitir**
# (não **Permitir Sempre**, que daria o acesso a qualquer teste Swift deste Mac).
#
# Custo esperado: cerca de um minuto de áudio no total, no universal-2 (US$ 0,15 por hora, +0,02 da
# separação de vozes na faixa remota e +0,05 dos termos): menos de US$ 0,01. A conta nova da
# AssemblyAI vem com crédito grátis.
#
# A saída vai para `docs/evidencias/34/real/` (os textos e o relatório, todos do áudio inventado).
# `TIMBRO_REAL_CLOUD_REGION=us` usa os Estados Unidos (o padrão é a União Europeia) e
# `TIMBRO_REAL_CLOUD_MODEL=assemblyai-stt-3-7` troca o modelo.
#
#   docs/evidencias/34/verificar-real.sh --so-gerar | --so-conferir | --gastar-a-nuvem
set -uo pipefail
set +x # a chave nunca é ecoada
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

mode="${1:-}"
if [[ "$mode" != "--so-gerar" && "$mode" != "--so-conferir" && "$mode" != "--gastar-a-nuvem" ]]; then
  echo "Escolha --so-gerar, --so-conferir (não gastam) ou --gastar-a-nuvem (gasta o saldo)." >&2
  exit 2
fi

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
out="$here/real"
service="com.kauanbarateli.timbro.assemblyai-api"

audio="$(mktemp -d)"
trap 'rm -rf "$audio"' EXIT

if [[ "$mode" == "--so-gerar" ]]; then
  python3 "$here/gerar-audio.py" "$audio" || exit 1
  ls -l "$audio" | awk 'NR > 1 { print $NF ": " $5 " bytes" }'
  exit 0
fi

if [[ -n "${ASSEMBLYAI_API_KEY:-}" ]]; then
  source="ASSEMBLYAI_API_KEY, do ambiente"
# Sem `-w` nem `-g`, o `security` só procura o item: não lê a chave e o macOS não pergunta nada.
elif security find-generic-password -s "$service" -a api-key >/dev/null 2>&1; then
  source="o item do Keychain salvo pela janela do Timbro"
else
  echo "Nenhuma chave. Salve uma em Configurações › Transcrição › Transcrever na nuvem (no Timbro de"
  echo "verdade), ou defina ASSEMBLYAI_API_KEY neste terminal."
  exit 1
fi
echo "Chave: $source."
echo "Custo esperado: menos de US$ 0,01 (universal-2), do saldo da conta da AssemblyAI."
if [[ "$mode" == "--so-conferir" ]]; then
  echo "Só conferência: nada foi enviado."
  exit 0
fi

python3 "$here/gerar-audio.py" "$audio" || exit 1
rm -rf "$out"
mkdir -p "$out"
cp "$audio"/*.txt "$out/"
for track in microphone meeting; do mv "$out/$track.txt" "$out/$track-falado.txt"; done
if ! TIMBRO_REAL_CLOUD="$out" TIMBRO_REAL_CLOUD_AUDIO="$audio" \
  swift test --package-path "$root/Packages/TimbroKit" --filter RealCloudTests; then
  echo "Falhou. O motivo está acima; o relatório, se houve, em $out/relatorio.txt."
  exit 1
fi
echo
cat "$out/relatorio.txt"
echo "Arquivos em $out: *-falado.txt (o que o say falou), microphone.txt e remote.txt (o que veio)."
