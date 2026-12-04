#!/bin/bash
# Ticket 22: instala e remove o conector pelos botões de Configurações › Integrações e conversa com
# o `timbro-mcp` instalado como o Claude conversaria, sobre reuniões inventadas.
#
# Nada toca no Claude de quem usa o Mac:
# - o app roda numa cópia isolada (executável renomeado e prefixo `timbro.debug.` trocado), para as
#   notificações de depuração não cruzarem com outro Timbro;
# - em `--fake-session` o conector vive numa pasta pessoal descartável (`TIMBRO_CONNECTOR_HOME`),
#   com um Claude Desktop de mentira dentro dela e nada aberto no de verdade;
# - o `claude` é o CLI de verdade, mas com o `HOME` descartável (sem `claude -p`: só `mcp add` e
#   `mcp remove`, que não usam o plano). Sem o CLI no Mac, o script usa um de mentira.
#
#   docs/evidencias/22/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
bundle="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo"
work="$(cd "$(mktemp -d /tmp/timbro-t22.XXXXXX)" && pwd -P)"
home="$work/home"
suite="com.kauanbarateli.timbro.t22-$$"
pid=""
log_pid=""
failures=0

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  if [[ -n "$log_pid" ]]; then kill "$log_pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  chmod -R u+rwx "$work" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

[[ -x "$bundle/Contents/Helpers/timbro-mcp" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out"

# --- Cópia isolada do app e do disparador ------------------------------------------------------
copy="$work/TimbroT22.app"
ditto "$bundle" "$copy"
mv "$copy/Contents/MacOS/Timbro" "$copy/Contents/MacOS/TimbroT22"
/usr/libexec/PlistBuddy -c 'Set :CFBundleExecutable TimbroT22' "$copy/Contents/Info.plist"
python3 -I - "$copy/Contents/MacOS/TimbroT22" <<'PY'
import sys
path = sys.argv[1]
data = open(path, "rb").read()
old, new = b"com.kauanbarateli.timbro.debug.", b"com.kauanbarateli.timbro.dbg22."
assert len(old) == len(new) and old in data
open(path, "wb").write(data.replace(old, new))
PY
codesign -f -s - "$copy" 2>/dev/null
sed 's/com\.kauanbarateli\.timbro\.debug\./com.kauanbarateli.timbro.dbg22./' \
  "$here/../01/timbro-debug.swift" > "$work/timbro-debug.swift"
swiftc "$work/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null

# --- Reuniões inventadas e pasta pessoal descartável ------------------------------------------
meeting() { # meeting <arquivo> <sessão> <data> <título> <falas>
  mkdir -p "$(dirname "$1")"
  printf -- '---\ntimbro: 1\nsessao: %s\ndata: %s\nduracao: "00:18:04"\norigem: Google Meet · Firefox\nfalantes: [Ana, Bruno]\nrevisado: false\nversao: 1\n---\n\n# %s\n\n## Transcrição\n\n%b\n' \
    "$2" "$3" "$4" "$5" > "$1"
}
meeting "$work/Reuniões/Planejamento de janeiro.md" 11111111-2222-4333-8444-555555555555 \
  2026-12-02T10:00:00-03:00 "Planejamento de janeiro" \
  '**00:00:12 · Ana** Precisamos fechar o orçamento até sexta.\n\n**00:00:31 · Bruno** Eu mando a planilha amanhã cedo.'
meeting "$work/Reuniões/Retrospectiva.md" 22222222-3333-4444-8555-666666666666 \
  2026-11-20T16:30:00-03:00 "Retrospectiva" \
  '**00:00:05 · Bruno** A entrega de novembro saiu no prazo.'
printf '# Minhas notas\n\nsegredo que não é do Timbro\n' > "$work/Reuniões/Minhas notas.md"
meeting "$work/Outra/Só na outra pasta.md" 33333333-4444-4555-8666-777777777777 \
  2026-12-01T09:00:00-03:00 "Só na outra pasta" '**00:00:03 · Ana** Teste.'

mkdir -p "$home/Applications/Claude.app" "$home/.local/bin"
real_claude="$HOME/.local/bin/claude"
if [[ -x "$real_claude" ]]; then
  ln -s "$real_claude" "$home/.local/bin/claude"
  which_claude="o CLI de verdade, com HOME descartável"
else
  cat > "$home/.local/bin/claude" <<'SH'
#!/bin/sh
[ "$2" = add ] && printf '{"mcpServers":{"timbro":{"command":"%s"}}}' "$7" > "$HOME/.claude.json"
[ "$2" = remove ] && printf '{"mcpServers":{}}' > "$HOME/.claude.json"
exit 0
SH
  chmod 755 "$home/.local/bin/claude"
  which_claude="um claude de mentira (o CLI não está neste Mac)"
fi

# O que existe de verdade, para conferir no fim que nada nasceu nem sumiu.
real_state() {
  ls "$HOME/Library/Application Support/Claude/Claude Extensions" 2>/dev/null
  [[ -e "$HOME/Library/Application Support/Timbro/Conector" ]] && echo "Timbro/Conector"
  [[ -e "$HOME/Library/Application Support/Timbro/bin/timbro-mcp" ]] && echo "Timbro/bin/timbro-mcp"
  true
}
real_state > "$work/real-antes.txt"

tool() { "$work/timbro-debug" "$@"; }
C="d['settings']['integrations']['claude']"
dump() { # dump <nome>: o estado inteiro fica na pasta de trabalho; a evidência leva só o conector.
  tool dump-state "$work/$1.json"; sleep 0.4
  python3 -I - "$work/$1.json" "$out/$1.json" "$work" <<'PY'
import json, sys
source, target, work = sys.argv[1:4]
settings = json.load(open(source))["settings"]
kept = {
    "tab": settings["tab"],
    "pasta": settings["model"]["destinationLabel"],
    "claude": settings["integrations"]["claude"],
}
text = json.dumps(kept, ensure_ascii=False, indent=2, sort_keys=True).replace(work, "$TRABALHO")
open(target, "w").write(text + "\n")
PY
}
field() { python3 -I -c "import json,sys; d=json.load(open('$work/$1.json')); print($2)"; }
check() { # check <descrição> <estado> <expressão python sobre d>
  if [[ "$(field "$2" "bool($3)" 2>&1)" == "True" ]]; then
    echo "  ok      $1"
  else
    echo "  FALHOU  $1"
    failures=$((failures + 1))
  fi
}
check_file() { # check_file <descrição> <comando>
  if eval "$2" >/dev/null 2>&1; then echo "  ok      $1"; else echo "  FALHOU  $1"; failures=$((failures + 1)); fi
}
act() { # act <ação> <nome do estado>: dispara e espera terminar.
  tool settings "$1"
  for _ in $(seq 1 60); do
    sleep 0.5
    dump "$2"
    [[ "$(field "$2" "not $C['isWorking'] and $C['message'] != ''")" == "True" ]] && return 0
  done
}

render() { # A seção Integrações desenhada fora da tela, nos dois temas, também com o conector instalado.
  "$copy/Contents/MacOS/TimbroT22" --render-settings "$work/render" 1 \
    --fake-session --preferences-suite "$suite-render" >"$work/render.log" 2>&1 || return 1
  defaults delete "$suite-render" 2>/dev/null || true
  for theme in claro escuro; do
    mkdir -p "$out/render/$theme"
    cp "$work/render/$theme/"05*.png "$out/render/$theme/" || return 1
  done
}

main() {
  echo "Timbro (build Debug), macOS $(sw_vers -productVersion); claude: $which_claude"
  echo
  echo "== telas (--render-settings) =="
  if render; then echo "  ok      Integrações desenhada em claro e escuro"; else
    echo "  FALHOU  --render-settings"; failures=$((failures + 1)); fi
  echo

  env -i HOME="$HOME" USER="$USER" TMPDIR="${TMPDIR:-/tmp}" PATH=/usr/bin:/bin:/usr/sbin:/sbin \
    TIMBRO_CONNECTOR_HOME="$home" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" \
    DISABLE_AUTOUPDATER=1 DISABLE_TELEMETRY=1 DISABLE_ERROR_REPORTING=1 \
    CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
    "$copy/Contents/MacOS/TimbroT22" --fake-session --preferences-suite "$suite" \
    >"$work/app.log" 2>&1 &
  pid=$!
  sleep 3
  tool settings set-destination "$work/Reuniões"
  tool settings open integracoes; sleep 1

  echo "== antes =="
  dump 0-sem-conector
  check "o conector vive na pasta descartável" 0-sem-conector "$C['throwaway'] and $C['home'].rstrip('/')=='$home'"
  check "Harness: Não instalado, nos dois" 0-sem-conector "$C['harness']=='Não instalado' and $C['desktop']=='Não instalado' and $C['code']=='Não instalado'"
  check "instalar ligado, Remover desligado" 0-sem-conector "$C['canInstallDesktop'] and $C['canInstallCode'] and not $C['canRemove']"
  tool settings snapshot-tall "$out/0-sem-conector.png"; sleep 0.8

  echo
  echo "== Instalar no Claude Desktop =="
  act claude-desktop-install 1-pacote
  package="$home/Library/Application Support/Timbro/Conector/Timbro.mcpb"
  check "o app abriria o pacote no Claude Desktop e pede a confirmação lá" 1-pacote "$C['openedPackages']==['$package'] and 'Confirme' in $C['message'] and not $C['messageIsError']"
  check "quem instala é o Claude Desktop: o estado ainda é Não instalado" 1-pacote "$C['desktop']=='Não instalado'"
  check_file "o .mcpb leva o executável com permissão de execução" \
    "/usr/bin/zipinfo '$package' | grep -E '^-rwxr-xr-x .* server/timbro-mcp\$'"
  # O que o Claude Desktop faz ao confirmar (lido no pacote dele, veja o README): extrai em
  # Claude Extensions/<id>, guarda as configurações ao lado e anota na lista.
  desktop="$home/Library/Application Support/Claude"
  id=local.mcpb.timbro.timbro
  mkdir -p "$desktop/Claude Extensions/$id" "$desktop/Claude Extensions Settings"
  ditto -x -k "$package" "$desktop/Claude Extensions/$id"
  echo '{"isEnabled":true}' > "$desktop/Claude Extensions Settings/$id.json"
  echo "{\"extensions\":{\"$id\":{\"version\":\"0.1.0\"},\"ant.dir.exemplo\":{\"version\":\"1.0.0\"}}}" \
    > "$desktop/extensions-installations.json"
  tool settings claude-refresh; sleep 0.5; dump 2-claude-desktop
  check "ao voltar, o Claude Desktop aparece instalado" 2-claude-desktop "$C['desktop']=='Instalado (versão 0.1.0)' and $C['harness']=='Conectado' and $C['canRemove']"
  check "e a mensagem deixa de pedir a confirmação" 2-claude-desktop "$C['message']=='Conector instalado no Claude Desktop.'"

  echo
  echo "== Instalar no Claude Code =="
  act claude-code-install 3-instalado
  installed="$home/Library/Application Support/Timbro/bin/timbro-mcp"
  check "o Claude Code aparece instalado" 3-instalado "$C['code']=='Instalado' and not $C['messageIsError']"
  check_file "a entrada user do .claude.json aponta para a cópia" \
    "python3 -I -c \"import json; s=json.load(open('$home/.claude.json'))['mcpServers']['timbro']; assert s['command']=='$installed' and s['args']==[]\""
  check_file "a cópia é igual ao timbro-mcp do app e executável" \
    "cmp -s '$copy/Contents/Helpers/timbro-mcp' '$installed' && [[ -x '$installed' ]]"
  tool settings snapshot-tall "$out/3-instalado.png"; sleep 0.8

  echo
  echo "== o log durante a conversa =="
  /usr/bin/log stream --style compact --level debug \
    --predicate 'subsystem == "com.kauanbarateli.timbro" AND category == "mcp"' \
    >"$work/log.txt" 2>&1 &
  log_pid=$!
  sleep 2

  echo
  echo "== conversa com o servidor do Claude Desktop (o comando do manifest.json) =="
  desktop_command="$(python3 -I -c "
import json,sys
folder=sys.argv[1]
m=json.load(open(folder+'/manifest.json'))
print(m['server']['mcp_config']['command'].replace('\${__dirname}', folder))" "$desktop/Claude Extensions/$id")"
  python3 -I "$here/cliente-mcp.py" "$desktop_command" "$suite" "$out" claude-desktop || failures=$((failures + 1))

  echo
  echo "== conversa com o servidor do Claude Code (o comando do .claude.json), trocando a pasta =="
  python3 -I "$here/cliente-mcp.py" "$installed" "$suite" "$out" claude-code \
    --depois "'$work/timbro-debug' settings set-destination '$work/Outra' && sleep 1" \
    || failures=$((failures + 1))
  tool settings set-destination "$work/Reuniões"; sleep 0.5

  echo
  echo "== pasta sem acesso: o erro vai ao log como dado privado =="
  chmod 000 "$work/Outra"
  tool settings set-destination "$work/Outra"; sleep 1
  reply="$(printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"list_meetings","arguments":{}}}' \
    | env -i HOME="$HOME" TIMBRO_PREFERENCES_SUITE="$suite" "$installed")"
  chmod 755 "$work/Outra"
  tool settings set-destination "$work/Reuniões"
  check_file "a resposta diz que não há acesso, sem o caminho" \
    "[[ '$reply' == *'Sem acesso à pasta de destino'* && '$reply' != *'$work'* ]]"
  sleep 2
  { kill "$log_pid"; wait "$log_pid"; } 2>/dev/null; log_pid=""
  sed "s|$work|\$TRABALHO|g" "$work/log.txt" | sed -E 's/^[0-9-]+ [0-9:.]+ +//' > "$out/log-mcp.txt"
  check_file "o log registrou as chamadas" "grep -q 'Ferramenta list_meetings' '$work/log.txt'"
  check_file "o erro da pasta aparece como <private>" "grep -q 'Pasta de destino: <private>' '$work/log.txt'"
  check_file "nenhum título, nome, trecho ou caminho no log" \
    "! grep -E 'Planejamento|Retrospectiva|Só na outra|Bruno|orçamento|segredo|$work|Reuniões' '$work/log.txt'"

  echo
  echo "== Remover =="
  act claude-remove 4-removido
  check "os dois voltam a Não instalado" 4-removido "$C['desktop']=='Não instalado' and $C['code']=='Não instalado' and not $C['canRemove']"
  check "a mensagem diz de onde saiu e manda reabrir o Claude Desktop" 4-removido "'Claude Desktop e do Claude Code' in $C['message'] and 'feche e abra' in $C['message'] and not $C['messageIsError']"
  check_file "a extensão e as configurações dela saíram do Claude Desktop" \
    "[[ ! -e '$desktop/Claude Extensions/$id' && ! -e '$desktop/Claude Extensions Settings/$id.json' ]]"
  check_file "a lista de extensões guarda só a outra" \
    "python3 -I -c \"import json; assert list(json.load(open('$desktop/extensions-installations.json'))['extensions'])==['ant.dir.exemplo']\""
  check_file "a entrada timbro saiu do .claude.json" \
    "python3 -I -c \"import json; assert 'timbro' not in json.load(open('$home/.claude.json')).get('mcpServers', {})\""
  check_file "a cópia e o pacote gerados foram apagados" "[[ ! -e '$installed' && ! -e '$package' ]]"
  tool settings snapshot-tall "$out/4-removido.png"; sleep 0.8

  echo
  echo "== sem o claude e sem o Claude Desktop =="
  rm "$home/.local/bin/claude"
  act claude-code-install 5-sem-comando
  check "sem o claude, a janela oferece o comando para copiar" 5-sem-comando "$C['manualCommand'].startswith(\"claude mcp add --scope user timbro -- '\") and $C['messageIsError']"
  tool settings snapshot-tall "$out/5-sem-comando.png"; sleep 0.8
  rm -r "$home/Applications/Claude.app"
  tool settings claude-refresh; sleep 0.5; dump 6-sem-claude-desktop
  check "sem o Claude Desktop, o estado diz e o botão desliga" 6-sem-claude-desktop "$C['desktop']=='Claude Desktop não encontrado' and not $C['canInstallDesktop']"

  echo
  echo "== o Claude de verdade ficou como estava =="
  real_state > "$work/real-depois.txt"
  check_file "nenhuma extensão nem arquivo do conector nasceu ou sumiu na pasta pessoal" \
    "cmp -s '$work/real-antes.txt' '$work/real-depois.txt'"

  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main > "$work/resultado.txt" 2>&1
status=$?
sed "s|$work|\$TRABALHO|g" "$work/resultado.txt" > "$out/resultado.txt"
cat "$out/resultado.txt"
exit "$status"
