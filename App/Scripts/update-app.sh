#!/usr/bin/env bash
# Atualiza o Timbro instalado em /Applications sem interromper uma gravação (ticket 32):
#
#   App/Scripts/update-app.sh --conferir                        só diz se dá para atualizar agora
#   App/Scripts/update-app.sh <Timbro.app compilado em Release>  atualiza
#
# `make update` chama os dois: confere antes de compilar (compilar no meio de uma gravação
# disputaria a CPU com ela) e atualiza depois. Com o app novo, nesta ordem:
#
# 1. recusa se não há um Timbro instalado para atualizar (a primeira instalação é o `make install`),
#    se o que está lá não é o Timbro, se o app novo é um build com os ganchos de depuração ou se ele
#    perderia a assinatura do instalado (o macOS pediria as permissões de novo);
# 2. confere o que o install-app.sh recusaria (uma ponte de outra origem, a escrita), sem copiar;
# 3. recusa se um manifesto de sessão diz gravando, pausada ou processando; com o instalado aberto,
#    também com a revisão de falantes aberta ou o Claude organizando (veja app-state.py);
# 4. fecha o Timbro instalado pelo PID (SIGTERM, nunca SIGKILL);
# 5. troca o app e registra a ponte, apontando para o executável de dentro dele (install-app.sh);
# 6. reabre pelo LaunchServices, sem passar na frente do que se está fazendo.
#
# Nunca toca nas sessões, nas preferências nem nos Markdown, e nunca fecha outro Timbro (o Debug,
# por exemplo). Se o instalado não estava aberto e há outro Timbro aberto, não abre o instalado:
# seriam dois, com as mesmas sessões e a ponte só num deles.
#
# Só para testar (test-update-scripts.sh e docs/evidencias/32): TIMBRO_APPLICATIONS_DIR troca
# /Applications e exige uma pasta pessoal descartável, em HOME ou em TIMBRO_UPDATE_HOME (que o
# `make update` não usa para compilar); TIMBRO_OPEN troca o /usr/bin/open, TIMBRO_PS a lista de
# processos, TIMBRO_CODESIGN o codesign, TIMBRO_APP_ID o identificador esperado e
# TIMBRO_UPDATE_WAIT os segundos de espera para fechar e abrir.
set -euo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$AQUI/bridge-hosts.sh"

erro() { echo "erro: $1" >&2; exit 1; }
aviso() { echo "aviso: $1" >&2; }

[ $# -eq 1 ] || {
  echo "uso: $0 --conferir | <caminho do Timbro.app compilado em Release>  (make update chama)" >&2
  exit 2
}

# --- pastas ------------------------------------------------------------------------------------
[ -z "${TIMBRO_UPDATE_HOME:-}" ] || export HOME="$TIMBRO_UPDATE_HOME"
pasta_do_usuario="$(/usr/bin/python3 -I -c 'import os, pwd; print(pwd.getpwuid(os.getuid()).pw_dir)')"
mesma_pasta() { [ "$(cd "$1" 2>/dev/null && pwd -P)" = "$(cd "$2" 2>/dev/null && pwd -P)" ]; }
# As duas trocas vêm juntas: as sessões conferidas têm de ser as do app que vai ser fechado.
if [ -n "${TIMBRO_APPLICATIONS_DIR:-}" ]; then
  ! mesma_pasta "$HOME" "$pasta_do_usuario" \
    || erro "TIMBRO_APPLICATIONS_DIR é só para testar, junto de uma pasta pessoal descartável (HOME)"
else
  mesma_pasta "$HOME" "$pasta_do_usuario" \
    || erro "HOME não é a sua pasta pessoal: as sessões conferidas não seriam as do Timbro instalado"
fi

ID_DO_APP="${TIMBRO_APP_ID:-com.kauanbarateli.timbro}"
APLICATIVOS="${TIMBRO_APPLICATIONS_DIR:-/Applications}"
DESTINO="$APLICATIVOS/Timbro.app"
PONTE="$DESTINO/Contents/Helpers/timbro-bridge"
CODESIGN="${TIMBRO_CODESIGN:-/usr/bin/codesign}"
ABRIR="${TIMBRO_OPEN:-/usr/bin/open}"
ESPERA="${TIMBRO_UPDATE_WAIT:-15}"

campo_do_app() { /usr/bin/plutil -extract "$2" raw -o - "$1/Contents/Info.plist" 2>/dev/null || true; }
executavel_do_app() {
  local nome
  nome="$(campo_do_app "$1" CFBundleExecutable)"
  echo "$1/Contents/MacOS/${nome:-Timbro}"
}

# --- o instalado --------------------------------------------------------------------------------
[ -e "$DESTINO" ] \
  || erro "não há Timbro em $DESTINO para atualizar. A primeira instalação é o make install."
[ "$(campo_do_app "$DESTINO" CFBundleIdentifier)" = "$ID_DO_APP" ] \
  || erro "$DESTINO não é o Timbro (CFBundleIdentifier diferente de $ID_DO_APP). Não vou trocar."
INSTALADO="$(executavel_do_app "$DESTINO")"
estado() { /usr/bin/python3 -I "$AQUI/app-state.py" "$1" "$INSTALADO"; }

if [ "$1" = "--conferir" ]; then
  estado conferir || exit $?
  echo "Nada impede a atualização do Timbro de $APLICATIVOS."
  exit 0
fi

# --- o novo --------------------------------------------------------------------------------------
ORIGEM="${1%/}"
[ -d "$ORIGEM" ] || erro "$ORIGEM não existe"
[ "$(campo_do_app "$ORIGEM" CFBundleIdentifier)" = "$ID_DO_APP" ] \
  || erro "$ORIGEM não é o Timbro (CFBundleIdentifier diferente de $ID_DO_APP)"
NOVO="$(executavel_do_app "$ORIGEM")"
[ -x "$NOVO" ] || erro "falta o executável em $ORIGEM"
# Um build com os ganchos de depuração ouve as notificações de qualquer teste neste Mac.
if grep -q "timbro\.debug\." "$NOVO"; then
  erro "$ORIGEM tem os ganchos de depuração (build Debug). O app instalado é o Release."
fi
"$CODESIGN" --verify --deep --strict "$ORIGEM" 2>/dev/null \
  || erro "a assinatura de $ORIGEM não confere (codesign --verify)"

# O team nunca é impresso: só comparado.
team_de() {
  "$CODESIGN" -dvv "$1" 2>&1 | sed -n 's/^TeamIdentifier=//p' | sed 's/^not set$//' | head -n 1
}
team_instalado="$(team_de "$DESTINO")"
team_novo="$(team_de "$ORIGEM")"
if [ -n "$team_instalado" ] && [ "$team_instalado" != "$team_novo" ]; then
  if [ -z "$team_novo" ]; then
    echo "erro: o app novo está assinado ad hoc e o instalado, com o seu certificado." >&2
    echo "      Neste checkout, rode make signing e tente de novo." >&2
  else
    echo "erro: o app novo é assinado por outro team, diferente do instalado." >&2
  fi
  echo "      Assim o macOS pediria as permissões de microfone e áudio de novo. Se é isso mesmo" >&2
  echo "      que você quer, feche o Timbro e use make install." >&2
  exit 1
fi
if [ -z "$team_novo" ]; then
  aviso "assinado ad hoc: o macOS pede as permissões de microfone e áudio de novo a cada versão. Rode make signing."
fi

# --- o que o instalador recusaria, antes de fechar qualquer coisa ------------------------------
"$AQUI/install-app.sh" --conferir "$ORIGEM"

# --- as sessões, logo antes de fechar ------------------------------------------------------------
estado conferir || exit $?

# --- fechar o instalado, pelo PID ----------------------------------------------------------------
abertos="$(estado pids)"
estava_aberto=0
if [ -n "$abertos" ]; then
  estava_aberto=1
  for pid in $abertos; do
    echo "Fechando o Timbro instalado (PID $pid)…"
    kill -TERM "$pid" 2>/dev/null || true
  done
  # A lista vai para uma variável: se o ps falhar, o script para, em vez de achar que ele fechou.
  for _ in $(seq 1 $((ESPERA * 5))); do
    restantes="$(estado pids)"
    [ -n "$restantes" ] || break
    sleep 0.2
  done
  restantes="$(estado pids)"
  [ -z "$restantes" ] \
    || erro "o Timbro instalado não fechou em ${ESPERA} s. Nada foi trocado: feche-o pelo menu e rode de novo."
fi

# abrir_o_instalado: pelo LaunchServices, uma instância nova e sem passar para a frente; confere
# pelo PID que ele abriu.
abrir_o_instalado() {
  "$ABRIR" -n -g "$DESTINO" || return 1
  local pid=""
  for _ in $(seq 1 $((ESPERA * 5))); do
    pid="$(estado pids | head -n 1)"
    [ -z "$pid" ] || break
    sleep 0.2
  done
  [ -n "$pid" ] || return 1
  echo "Aberto:     o Timbro de $APLICATIVOS, PID $pid"
}

# --- trocar --------------------------------------------------------------------------------------
if ! "$AQUI/install-app.sh" "$ORIGEM"; then
  [ "$estava_aberto" = 0 ] || abrir_o_instalado \
    || aviso "não consegui reabrir o Timbro: abra o de $APLICATIVOS à mão."
  erro "a troca falhou. O Timbro instalado continua sendo o de antes."
fi

# --- reabrir -------------------------------------------------------------------------------------
outros="$(estado outros)"
if [ "$estava_aberto" = 0 ] && [ -n "$outros" ]; then
  echo "Não abri o Timbro instalado: há outro Timbro aberto, e os dois dividiriam as sessões e a ponte."
  echo "$outros" | sed 's/^/            PID /'
  echo "Feche o outro (ícone na barra de menus › Sair) e abra o Timbro de $APLICATIVOS."
else
  abrir_o_instalado \
    || erro "o app foi trocado, mas não abriu em ${ESPERA} s. Abra o Timbro de $APLICATIVOS à mão."
  if [ -n "$outros" ]; then
    aviso "há outro Timbro aberto: feche-o, porque a ponte do navegador fica com quem abriu primeiro."
    echo "$outros" | sed 's/^/            PID /' >&2
  fi
fi
versao="$(git -C "$AQUI" rev-parse --short HEAD 2>/dev/null || echo desconhecido)"
ramo="$(git -C "$AQUI" branch --show-current 2>/dev/null || true)"
mudancas="$(git -C "$AQUI" status --porcelain --untracked-files=no 2>/dev/null || true)"
echo "Atualizado: $DESTINO (commit $versao${ramo:+, branch $ramo}${mudancas:+, com mudanças locais})"
