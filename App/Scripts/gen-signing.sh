#!/bin/bash
# Gera App/Signing.local.xcconfig (fora do git) com o Personal Team que o Xcode conhece.
# O team ID nunca é impresso nem vai para arquivo versionado.
set -euo pipefail

dest="$(cd "$(dirname "$0")/.." && pwd)/Signing.local.xcconfig"

if [[ -f "$dest" && "${1:-}" != "--force" ]]; then
  echo "App/Signing.local.xcconfig já existe. Use --force para gerar de novo."
  exit 0
fi

team="$(defaults export com.apple.dt.Xcode - 2>/dev/null | /usr/bin/python3 -I -c '
import plistlib, sys
prefs = plistlib.loads(sys.stdin.buffer.read())
teams = []
for per_account in prefs.get("IDEProvisioningTeamByIdentifier", {}).values():
    teams.extend(per_account)
# Prefere o Personal Team (gratuito); aceita qualquer outro se for o único.
personal = [t for t in teams if t.get("isFreeProvisioningTeam")]
chosen = (personal or teams)[:1]
print(chosen[0]["teamID"] if chosen else "")
')"

if [[ -z "$team" ]]; then
  echo "Nenhum team encontrado. Entre com o Apple ID em Xcode > Settings > Accounts e rode de novo." >&2
  exit 1
fi

cat > "$dest" <<XCCONFIG
// Gerado por App/Scripts/gen-signing.sh. Não versionar: contém o team da sua conta.
CODE_SIGN_STYLE = Automatic
CODE_SIGN_IDENTITY = Apple Development
DEVELOPMENT_TEAM = $team
XCCONFIG
chmod 600 "$dest"
echo "Gerado App/Signing.local.xcconfig (assinatura Apple Development)."
