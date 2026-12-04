#!/bin/bash
# Ticket 32: a atualização segura com o app de verdade, só em pastas descartáveis. Nada é escrito em
# /Applications nem na pasta pessoal de quem usa o Mac, e nenhum Timbro aberto é fechado.
#
#   A  manifestos escritos pelo próprio app: uma cópia isolada do Debug (`--fake-session`) faz o
#      papel do instalado e grava, pausa, processa, revisa, organiza e é morta com kill -9; o
#      `update-app.sh --conferir` é perguntado em cada estado
#   B  um segundo Timbro na mesma pasta de sessões enxerga a gravação do primeiro como interrompida
#      (o motivo de não rodar o Debug e o instalado juntos)
#   C  `make update` inteiro, com o Release de verdade, compilado aqui, num destino descartável:
#      assinatura (o team é comparado, nunca impresso), ponte e recusa do install-host. O app com a
#      identidade de verdade **não é aberto** (leria as preferências e as sessões de quem usa o Mac)
#   D  sem o Signing.local.xcconfig: ad hoc com aviso, e recusa por cima do instalado com team
#   E  fechar pelo PID e reabrir pelo LaunchServices, com uma cópia do Release de outro
#      identificador, outro executável e pasta pessoal descartável
#
#   docs/evidencias/32/verificar-atualizacao.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
debug_app="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
release_app="$root/build/DerivedData/Build/Products/Release/Timbro.app"
xcconfig="$root/App/Signing.local.xcconfig"
work="$(cd "$(mktemp -d)" && pwd -P)"
out="$here/atualizacao.txt"
suite="com.kauanbarateli.timbro.t32-atualizacao"
release_id="com.kauanbarateli.timbro.t32u"
release_name="TimbroT32U"
real_home="$(python3 -I -c 'import os, pwd; print(pwd.getpwuid(os.getuid()).pw_dir)')"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
pids=()
failures=0

[[ -f "$xcconfig" ]] || { echo "Falta $xcconfig (rode make signing)" >&2; exit 1; }

kill_mine() { # kill_mine <pid>: só se o processo roda de dentro da pasta de trabalho
  [[ "$(ps -ww -o comm= -p "$1" 2>/dev/null)" == *"${work##*/}"* ]] || return 0
  kill "$1" 2>/dev/null || true
  for _ in $(seq 1 25); do kill -0 "$1" 2>/dev/null || return 0; sleep 0.2; done
  kill -9 "$1" 2>/dev/null || true
}
cleanup() {
  local p
  [[ ! -f "$work/xcconfig.guardado" ]] || mv -f "$work/xcconfig.guardado" "$xcconfig"
  for p in ${pids[@]+"${pids[@]}"}; do kill -CONT "$p" 2>/dev/null; kill_mine "$p"; done
  for p in $(ps -axww -o pid=,comm= | awk -v w="${work##*/}" 'index($0, w) { print $1 }'); do kill_mine "$p"; done
  for p in "$work"/*/Timbro.app "$work"/*/*.app; do [[ -d "$p" ]] && "$lsregister" -u "$p" 2>/dev/null; done
  "$lsregister" -u "$release_app" 2>/dev/null || true
  for domain in "$suite" "$release_id" com.kauanbarateli.timbro.t19ab.TimbroT32V com.kauanbarateli.timbro.t19ab.TimbroT32W; do
    defaults delete "$domain" >/dev/null 2>&1 || true
    rm -f "$real_home/Library/Preferences/$domain.plist"
  done
  rm -rf "$work"
}
trap cleanup EXIT

# O que é de quem usa o Mac, para conferir no fim. Só resumos e PIDs, nunca o conteúdo.
real_state() {
  cksum <"$real_home/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.json" 2>/dev/null || echo "sem manifesto"
  stat -f '%m %i' /Applications/Timbro.app 2>/dev/null || echo "sem /Applications/Timbro.app"
  ps -axww -o pid=,comm= | grep -E "/Timbro\.app/Contents/MacOS/Timbro$" | grep -v "${work##*/}" || echo "nenhum Timbro de quem usa o Mac"
}
real_state >"$work/real-antes.txt"

# O relatório não leva caminhos da máquina.
clean_paths() { sed -e "s|$work|\$TRABALHO|g" -e "s|${work#/private}|\$TRABALHO|g" -e "s|$root|\$RAIZ|g" -e "s|$real_home|~|g"; }
check() { # check <descrição> <comando>
  if eval "$2"; then echo "  ok      $1"; else echo "  FALHOU  $1"; failures=$((failures + 1)); fi
}
run() { # run <comando…>: mostra a saída do comando, recuada, e guarda em $work/saida; code=saída
  "$@" >"$work/saida" 2>&1
  code=$?
  sed 's/^/    | /' "$work/saida"
  echo "    → saída $code"
}
has() { grep -q -- "$1" "$work/saida"; }
team() { codesign -dvv "$1" 2>&1 | sed -n 's/^TeamIdentifier=//p' | sed 's/^not set$//' | head -n 1; }
version_of() { plutil -extract CFBundleShortVersionString raw -o - "$1/Contents/Info.plist"; }

main() {
  echo "Ticket 32 · atualização segura, macOS $(sw_vers -productVersion); só pastas descartáveis"
  echo
  echo "Compilando o Debug e o Release…"
  make -C "$root" build >"$work/build-debug.log" 2>&1 || { tail -20 "$work/build-debug.log"; return 1; }
  make -C "$root" build CONFIG=Release >"$work/build-release.log" 2>&1 || { tail -20 "$work/build-release.log"; return 1; }
  "$lsregister" -u "$release_app" 2>/dev/null || true

  # ---------------------------------------------------------------------------------------------
  echo
  echo "== A. manifestos escritos pelo próprio app =="
  source "$root/docs/evidencias/19/isolar.sh"
  isolated_prefix="timbro.t32vf."
  isolate_app "$debug_app/Contents/MacOS/Timbro" "$work/iso" TimbroT32V >/dev/null || return 1
  build_tool "$root/docs/evidencias/01/timbro-debug.swift" "$work/gancho-v" || return 1
  mkdir -p "$work/App1" "$work/falso" "$work/home1/Library/Application Support/Timbro"
  mv "$work/iso/TimbroT32V.app" "$work/App1/Timbro.app"
  ln -s "$work/falso/Sessoes" "$work/home1/Library/Application Support/Timbro/Sessoes"
  app_v="$work/App1/Timbro.app/Contents/MacOS/TimbroT32V"
  defaults delete "$suite" >/dev/null 2>&1 || true
  defaults write "$suite" files.organizeWithClaude -bool true
  # Em A, o --conferir vê só os processos desta verificação: um Timbro de quem usa o Mac esconderia
  # a dica da gravação interrompida (a sessão poderia ser dele). Em C e E, a lista é a de verdade.
  printf '#!/bin/sh\n/bin/ps -axww -o pid=,etime=,comm= | grep -F "%s/"\ntrue\n' "$work" >"$work/ps-meus"
  chmod 755 "$work/ps-meus"

  start_fake() { # start_fake <executável> <socket> [VAR=valor…]
    local exe="$1" socket="$2"
    shift 2
    env TIMBRO_FAKE_FOLDER="$work/falso" TIMBRO_BRIDGE_SOCKET="$socket" TIMBRO_CLICK_THROUGH=1 \
      ${@+"$@"} "$exe" --fake-session --preferences-suite "$suite" >>"$work/app.log" 2>&1 &
    pid=$!
    pids+=("$pid")
    sleep 3
    kill -0 "$pid" 2>/dev/null || { echo "  o app de teste não ficou aberto"; return 1; }
  }
  tool() { "$work/gancho-v" "$@"; sleep 0.4; }
  dump() { # dump <gancho> <arquivo>
    rm -f "$2"
    "$1" dump-state "$2"
    for _ in $(seq 1 20); do [[ -s "$2" ]] && break; sleep 0.25; done
  }
  state() { dump "$work/gancho-v" "$work/estado.json"; python3 -I -c "import json; print(json.load(open('$work/estado.json'))['session']['state'])" 2>/dev/null; }
  manifest_state() { # o estado do manifesto mexido por último
    python3 -I - "$work/falso/Sessoes" <<'PY'
import glob, json, os, sys
files = sorted(glob.glob(os.path.join(sys.argv[1], "*", "manifesto.json")), key=os.path.getmtime)
print(json.load(open(files[-1]))["state"] if files else "nenhum")
PY
  }
  wait_manifest() { # wait_manifest <estado>
    for _ in $(seq 1 200); do [[ "$(manifest_state)" == "$1" ]] && return 0; sleep 0.1; done
    return 1
  }
  conferir() {
    run env HOME="$work/home1" TIMBRO_APPLICATIONS_DIR="$work/App1" TIMBRO_PS="$work/ps-meus" \
      TIMBRO_APP_ID=com.kauanbarateli.timbro.t19ab.TimbroT32V "$root/App/Scripts/update-app.sh" --conferir
  }

  start_fake "$app_v" "$work/s1" TIMBRO_FAKE_CLAUDE=slow || return 1
  installed_pid=$pid
  echo "-- aberto, sem sessão"
  conferir
  check "deixa passar" "[ $code -eq 0 ]"

  echo "-- gravando"
  tool session start
  wait_manifest recording || echo "  (o manifesto não chegou a recording)"
  tool session meet-signals
  conferir
  check "recusa e diz gravando" "[ $code -eq 3 ] && has 'manifesto: recording'"

  echo "-- um segundo Timbro, na mesma pasta de sessões, durante a gravação (B)"
  isolated_prefix="timbro.t32vw."
  second="$(isolate_app "$debug_app/Contents/MacOS/Timbro" "$work/iso2" TimbroT32W)" || return 1
  build_tool "$root/docs/evidencias/01/timbro-debug.swift" "$work/gancho-w" || return 1
  start_fake "$second" "$work/s2" || return 1
  second_pid=$pid
  sleep 1
  dump "$work/gancho-w" "$work/segundo.json"
  python3 -I - "$work/segundo.json" >"$work/segundo.txt" 2>&1 <<'PY'
import json, sys
session = json.load(open(sys.argv[1]))["session"]
print("estado do segundo:", session["state"])
print("oferta:", session["recovery"].get("message", "nenhuma"))
PY
  sed 's/^/    | /' "$work/segundo.txt"
  check "o segundo oferece a gravação do primeiro como interrompida (nada é apertado)" \
    "grep -q 'estado do segundo: interrupted' '$work/segundo.txt'"
  kill_mine "$second_pid"
  wait "$second_pid" 2>/dev/null || true
  check "a gravação do primeiro segue" "[ \"\$(state)\" = recording ]"

  echo "-- pausada"
  tool session pause
  wait_manifest paused || echo "  (o manifesto não chegou a paused)"
  conferir
  check "recusa e diz pausada" "[ $code -eq 3 ] && has 'manifesto: paused'"
  tool session resume

  echo "-- processando (o app é parado com SIGSTOP assim que o manifesto diz processing)"
  "$work/gancho-v" session stop
  caught=0
  for _ in $(seq 1 1500); do
    if grep -qs '"state" : "processing"' "$work"/falso/Sessoes/*/manifesto.json; then
      kill -STOP "$installed_pid"
      caught=1
      break
    fi
    sleep 0.005
  done
  if [[ $caught -eq 1 && "$(manifest_state)" == processing ]]; then
    conferir
    check "recusa e diz processando" "[ $code -eq 3 ] && has 'manifesto: processing'"
  else
    echo "  (o processamento do modo falso passou antes de ser parado; o estado é coberto por test-update-scripts.sh)"
  fi
  kill -CONT "$installed_pid" 2>/dev/null
  wait_manifest saved || echo "  (o manifesto não chegou a saved)"

  echo "-- salva, com o Claude (falso, lento) organizando"
  sleep 1
  conferir
  check "recusa enquanto organiza" "[ $code -eq 3 ] && has 'Claude está organizando'"
  tool session claude-ok
  for _ in $(seq 1 60); do
    grep -q '"pending"' "$work"/falso/Sessoes/*/organizacao.json 2>/dev/null || break
    sleep 0.5
  done
  conferir
  check "organizada: deixa passar e avisa que a revisão não volta" "[ $code -eq 0 ] && has 'Revisar falantes não'"

  echo "-- revisão de falantes aberta"
  tool session review
  sleep 1
  if wait_manifest reviewing; then
    conferir
    check "recusa com a revisão aberta" "[ $code -eq 3 ] && has 'revisão de falantes'"
    tool session review-leave
    sleep 0.5
    tool session review-leave-confirm
    sleep 1
    echo "    pastas de sessão depois de sair da revisão (sem Manter áudio, ela é apagada): $(ls "$work/falso/Sessoes" 2>/dev/null | wc -l | tr -d ' ')"
    conferir
    check "fora da revisão: deixa passar" "[ $code -eq 0 ]"
  else
    echo "  FALHOU  a revisão não abriu (manifesto: $(manifest_state))"
    failures=$((failures + 1))
  fi
  tool session dismiss

  echo "-- kill -9 durante a gravação (gravação interrompida, com o app fechado)"
  tool session start
  wait_manifest recording || echo "  (o manifesto não chegou a recording)"
  sleep 1
  kill -9 "$installed_pid" 2>/dev/null
  wait "$installed_pid" 2>/dev/null || true
  conferir
  check "recusa e diz como resolver" "[ $code -eq 3 ] && has 'Processar o que foi gravado ou Descartar'"
  start_fake "$app_v" "$work/s1" TIMBRO_FAKE_CLAUDE=ok || return 1
  installed_pid=$pid
  tool session recover
  wait_manifest saved || echo "  (o manifesto não chegou a saved: $(manifest_state))"
  for _ in $(seq 1 60); do
    grep -q '"pending"' "$work"/falso/Sessoes/*/organizacao.json 2>/dev/null || break
    sleep 0.5
  done
  conferir
  check "recuperada: deixa passar" "[ $code -eq 0 ]"
  tool session dismiss
  kill_mine "$installed_pid"
  wait "$installed_pid" 2>/dev/null || true

  # ---------------------------------------------------------------------------------------------
  echo
  echo "== C. make update inteiro, com o Release compilado aqui, num destino descartável =="
  mkdir -p "$work/App2" "$work/home2"
  cat >"$work/abrir-anotando" <<SH
#!/bin/sh
echo "open \$*" >>"$work/aberturas"
SH
  chmod 755 "$work/abrir-anotando"
  echo "-- primeira instalação na pasta descartável (o que o make install faz)"
  run env HOME="$work/home2" TIMBRO_APPLICATIONS_DIR="$work/App2" "$root/App/Scripts/install-app.sh" "$release_app"
  check "instalou" "[ $code -eq 0 ]"
  inode_before="$(stat -f %i "$work/App2/Timbro.app")"
  mkdir -p "$work/home2/Library/Application Support/Timbro/Sessoes"
  echo "-- make update"
  run env TIMBRO_APPLICATIONS_DIR="$work/App2" TIMBRO_UPDATE_HOME="$work/home2" \
    TIMBRO_OPEN="$work/abrir-anotando" TIMBRO_UPDATE_WAIT=3 make -C "$root" --no-print-directory update
  check "compila, troca e termina" "[ $code -eq 0 ] && has 'Compilado: .*Release/Timbro.app' && has '^Atualizado: ' && [ \"\$(stat -f %i '$work/App2/Timbro.app')\" != '$inode_before' ]"
  if has 'Não abri o Timbro instalado'; then
    echo "  (há um Timbro Debug de quem usa o Mac aberto: o make update trocou e não abriu, como deve)"
    check "não chamou o open" "[ ! -e '$work/aberturas' ]"
  fi
  bridge_manifest="$work/home2/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.json"
  check "a ponte aponta para o executável de dentro do app instalado" \
    "[ \"\$(plutil -extract path raw -o - '$bridge_manifest')\" = '$work/App2/Timbro.app/Contents/Helpers/timbro-bridge' ]"
  echo "-- make install-host com o manifesto do instalado"
  run env HOME="$work/home2" TIMBRO_APPLICATIONS_DIR="$work/App2" "$root/App/Scripts/install-host.sh" "$debug_app/Contents/Helpers/timbro-bridge"
  check "o install-host recusa e não mexe no manifesto" "[ $code -ne 0 ] && has 'Não vou sobrescrever' && [ \"\$(plutil -extract path raw -o - '$bridge_manifest')\" = '$work/App2/Timbro.app/Contents/Helpers/timbro-bridge' ]"
  echo "-- assinatura"
  installed_team="$(team "$work/App2/Timbro.app")"
  debug_team="$(team "$debug_app")"
  check "o instalado é assinado com um team, o mesmo do Debug" "[ -n \"\$installed_team\" ] && [ \"\$installed_team\" = \"\$debug_team\" ]"
  check "o team do instalado é o do Signing.local.xcconfig" "[ \"\$installed_team\" = \"\$(sed -n 's/^DEVELOPMENT_TEAM *= *//p' '$xcconfig' | head -n 1)\" ]"
  check "codesign --verify --deep --strict" "codesign --verify --deep --strict '$work/App2/Timbro.app' 2>/dev/null"
  check "sem os ganchos de depuração no Release" "! grep -q 'timbro\\.debug\\.' '$work/App2/Timbro.app/Contents/MacOS/Timbro'"
  check "com eles no Debug (a recusa de um build Debug tem o que ver)" "grep -rq 'timbro\\.debug\\.' '$debug_app/Contents/MacOS/'"
  echo "-- um build Debug no lugar do Release"
  run env HOME="$work/home2" TIMBRO_APPLICATIONS_DIR="$work/App2" TIMBRO_OPEN="$work/abrir-anotando" "$root/App/Scripts/update-app.sh" "$debug_app"
  check "recusado" "[ $code -eq 1 ] && has 'build Debug'"
  echo "-- make status"
  run env HOME="$work/home2" TIMBRO_APPLICATIONS_DIR="$work/App2" make -C "$root" --no-print-directory status
  check "diz o instalado, a assinatura e a ponte" "[ $code -eq 0 ] && has '^Instalado:' && has 'mesmo team' && has 'o app instalado'"

  # ---------------------------------------------------------------------------------------------
  echo
  echo "== D. sem o App/Signing.local.xcconfig =="
  mv "$xcconfig" "$work/xcconfig.guardado"
  run make -C "$root" --no-print-directory build CONFIG=Release
  mv -f "$work/xcconfig.guardado" "$xcconfig"
  "$lsregister" -u "$release_app" 2>/dev/null || true
  check "o make build avisa que vai assinar ad hoc" "[ $code -eq 0 ] && has 'AVISO: .*ad-hoc'"
  # Sem `grep -q` num pipe: com o pipefail, o SIGPIPE do codesign faria a conferência falhar.
  codesign -dvv "$release_app" >"$work/assinatura-adhoc.txt" 2>&1
  check "o Release saiu ad hoc" "[ -z \"\$(team '$release_app')\" ] && grep -q 'Signature=adhoc' '$work/assinatura-adhoc.txt'"
  echo "-- por cima do instalado com team"
  run env HOME="$work/home2" TIMBRO_APPLICATIONS_DIR="$work/App2" TIMBRO_OPEN="$work/abrir-anotando" "$root/App/Scripts/update-app.sh" "$release_app"
  check "recusa e manda rodar make signing" "[ $code -eq 1 ] && has 'make signing' && [ \"\$(team '$work/App2/Timbro.app')\" = \"\$installed_team\" ]"
  echo "-- numa instalação ad hoc"
  mkdir -p "$work/App3" "$work/home3"
  run env HOME="$work/home3" TIMBRO_APPLICATIONS_DIR="$work/App3" "$root/App/Scripts/install-app.sh" "$release_app"
  run env HOME="$work/home3" TIMBRO_APPLICATIONS_DIR="$work/App3" TIMBRO_OPEN="$work/abrir-anotando" TIMBRO_UPDATE_WAIT=3 "$root/App/Scripts/update-app.sh" "$release_app"
  check "atualiza com o aviso de ad hoc" "[ $code -eq 0 ] && has 'assinado ad hoc'"
  check "o Signing.local.xcconfig voltou" "[ -f '$xcconfig' ]"

  # ---------------------------------------------------------------------------------------------
  echo
  echo "== E. fechar pelo PID e reabrir pelo LaunchServices (cópia do Release com outra identidade) =="
  release_copy() { # release_copy <pasta> <versão>
    mkdir -p "$1" && ditto "$release_app" "$1/Timbro.app" || return 1
    local plist="$1/Timbro.app/Contents/Info.plist"
    mv "$1/Timbro.app/Contents/MacOS/Timbro" "$1/Timbro.app/Contents/MacOS/$release_name" || return 1
    plutil -replace CFBundleExecutable -string "$release_name" "$plist" || return 1
    plutil -replace CFBundleIdentifier -string "$release_id" "$plist" || return 1
    plutil -replace CFBundleName -string "Timbro TESTE" "$plist" || return 1
    plutil -replace CFBundleDisplayName -string "Timbro TESTE" "$plist" || return 1
    plutil -replace CFBundleShortVersionString -string "$2" "$plist" || return 1
    # Ao abrir, o app pergunta ao Keychain se há uma chave da API: a cópia pergunta por outro item,
    # e o de quem usa o Mac não é consultado.
    python3 -I - "$1/Timbro.app/Contents/MacOS/$release_name" <<'PY' || return 1
import sys
data = open(sys.argv[1], "rb").read()
old, new = b"com.kauanbarateli.timbro.anthropic-api", b"com.kauanbarateli.timbro.anthropic-t32"
if old not in data or len(old) != len(new):
    sys.exit("não achei o nome do item do Keychain no binário")
open(sys.argv[1], "wb").write(data.replace(old, new))
PY
    codesign --force --sign - "$1/Timbro.app" >/dev/null 2>&1
  }
  release_copy "$work/rel1" 0.1.0 && release_copy "$work/rel2" 0.1.1 || return 1
  for copy in rel1 rel2; do
    [[ "$(plutil -extract CFBundleIdentifier raw -o - "$work/$copy/Timbro.app/Contents/Info.plist")" == "$release_id" ]] || return 1
    ! grep -q "com.kauanbarateli.timbro.anthropic-api" "$work/$copy/Timbro.app/Contents/MacOS/$release_name" || return 1
  done
  mkdir -p "$work/App4" "$work/home4"
  cat >"$work/abrir-ls" <<SH
#!/bin/sh
echo "open \$*" >>"$work/aberturas-ls"
exec /usr/bin/open --env HOME="$work/home4" --env CFFIXED_USER_HOME="$work/home4" --env TIMBRO_BRIDGE_SOCKET="$work/s4" "\$@"
SH
  chmod 755 "$work/abrir-ls"
  copy_env=(HOME="$work/home4" TIMBRO_APPLICATIONS_DIR="$work/App4" TIMBRO_APP_ID="$release_id" TIMBRO_OPEN="$work/abrir-ls")
  installed4="$work/App4/Timbro.app/Contents/MacOS/$release_name"
  run env "${copy_env[@]}" "$root/App/Scripts/install-app.sh" "$work/rel1/Timbro.app"
  "$work/abrir-ls" -n -g "$work/App4/Timbro.app"
  pid4() { python3 -I "$root/App/Scripts/app-state.py" pids "$installed4" | head -n 1; }
  serves() { /usr/sbin/lsof -U -F pn 2>/dev/null | awk -v s="n$work/s4" '/^p/ { p = substr($0, 2) } $0 == s { print p }' | head -n 1; }
  for _ in $(seq 1 50); do [[ -n "$(pid4)" && "$(serves)" == "$(pid4)" ]] && break; sleep 0.2; done
  old="$(pid4)"
  [[ -n "$old" ]] && pids+=("$old")
  check "a versão 0.1.0 abriu pelo LaunchServices e serve a ponte do teste" "[ -n '$old' ] && [ \"\$(serves)\" = '$old' ]"
  sleep 2
  echo "-- atualizar com ela aberta"
  run env "${copy_env[@]}" "$root/App/Scripts/update-app.sh" "$work/rel2/Timbro.app"
  for _ in $(seq 1 50); do [[ -n "$(pid4)" && "$(serves)" == "$(pid4)" ]] && break; sleep 0.2; done
  new="$(pid4)"
  [[ -n "$new" ]] && pids+=("$new")
  check "fecha pelo PID, troca e reabre" "[ $code -eq 0 ] && has 'PID $old' && ! kill -0 $old 2>/dev/null && [ -n '$new' ] && [ '$new' != '$old' ]"
  check "o processo novo é o app instalado, na versão 0.1.1" "[ \"\$(version_of '$work/App4/Timbro.app')\" = 0.1.1 ]"
  check "abriu com open -n -g" "grep -q '^open -n -g $work/App4/Timbro.app' '$work/aberturas-ls'"
  check "o app novo serve a ponte (o socket do antigo não atrapalha)" "[ \"\$(serves)\" = '$new' ]"
  check "continua aberto depois de 5 s" "sleep 5; kill -0 $new 2>/dev/null"
  kill_mine "$new"

  # ---------------------------------------------------------------------------------------------
  echo
  echo "== nada de quem usa o Mac mudou =="
  real_state >"$work/real-depois.txt"
  check "o manifesto da ponte, o /Applications/Timbro.app e os Timbros abertos são os mesmos" \
    "diff -q '$work/real-antes.txt' '$work/real-depois.txt' >/dev/null"
  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures falha(s)."; fi
  return "$failures"
}

main 2>&1 | clean_paths | tee "$out"
status=${PIPESTATUS[0]}
# O team nunca vai para a evidência.
real_team="$(sed -n 's/^DEVELOPMENT_TEAM *= *//p' "$xcconfig" | head -n 1)"
if [[ -n "$real_team" ]] && grep -q "$real_team" "$out"; then
  rm -f "$out"
  echo "ERRO: o team apareceu na saída; apaguei o relatório." >&2
  exit 1
fi
exit "$status"
