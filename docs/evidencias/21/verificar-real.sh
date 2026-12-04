#!/bin/bash
# A Messages API de verdade (ticket 21), só com a reunião inventada do teste do ticket 24. Nenhuma
# reunião real é lida ou enviada.
#
#   --so-conferir    não gasta: diz de onde a chave viria (sem lê-la) e o custo esperado
#   --gastar-a-api   **cobra na conta da API**: o pedido de Testar conexão e uma organização
#
# A chave vem de `ANTHROPIC_API_KEY`, se estiver no ambiente, ou do item que o Timbro guarda no
# Keychain quando a chave é salva em Configurações › Organização. Ela nunca é impressa nem gravada.
# Lendo do Keychain, o macOS pede permissão para o executável de teste do Swift: use **Permitir**
# (não **Permitir Sempre**, que daria o acesso a qualquer teste Swift deste Mac).
#
# Custo esperado, com o Claude Opus 5.5 (US$ 4 por milhão de tokens de entrada e US$ 20 de saída):
# o pedido de conexão fica abaixo de US$ 0,01, e a organização da reunião curta, com cerca de 1,9
# mil tokens de entrada e 750 de saída (medidos no ticket 24), em torno de US$ 0,02 a 0,04. Menos
# de US$ 0,05 no total.
#
# A saída vai para `docs/evidencias/21/real/` (a transcrição, a versão organizada e o consumo, todos
# da reunião inventada). `TIMBRO_REAL_API_MODEL` troca o modelo.
#
#   docs/evidencias/21/verificar-real.sh --so-conferir | --gastar-a-api
set -uo pipefail
set +x # a chave nunca é ecoada
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

mode="${1:-}"
if [[ "$mode" != "--so-conferir" && "$mode" != "--gastar-a-api" ]]; then
  echo "Escolha --so-conferir (não gasta) ou --gastar-a-api (cobra na conta da API)." >&2
  exit 2
fi

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
out="$here/real"
service="com.kauanbarateli.timbro.anthropic-api"

if [[ -n "${ANTHROPIC_API_KEY:-}" ]]; then
  source="ANTHROPIC_API_KEY, do ambiente"
# Sem `-w` nem `-g`, o `security` só procura o item: não lê a chave e o macOS não pergunta nada.
elif security find-generic-password -s "$service" -a api-key >/dev/null 2>&1; then
  source="o item do Keychain salvo pela janela do Timbro"
else
  echo "Nenhuma chave. Salve uma em Configurações › Organização › Organizar com o Claude › Chave da"
  echo "API da Anthropic (no Timbro de verdade), ou defina ANTHROPIC_API_KEY neste terminal."
  exit 1
fi
echo "Chave: $source."
echo "Custo esperado: menos de US$ 0,05 (Claude Opus 5.5), na conta da API."
if [[ "$mode" == "--so-conferir" ]]; then
  echo "Só conferência: nada foi enviado."
  exit 0
fi

rm -rf "$out"
mkdir -p "$out"
if ! TIMBRO_REAL_API="$out" swift test --package-path "$root/Packages/TimbroKit" \
  --filter RealAPITests; then
  echo "Falhou. O motivo está acima; o consumo, se houve, em $out/consumo.txt."
  exit 1
fi
echo
cat "$out/consumo.txt"
echo "Arquivos em $out: antes.md (transcrição) e depois.md (organizada)."
