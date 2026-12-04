#!/usr/bin/env bash
# Testa update-app.sh (make update) e app-status.sh (make status) num destino descartável:
# TIMBRO_APPLICATIONS_DIR troca /Applications e HOME, a pasta pessoal. O "Timbro" instalado é um
# executável de mentira compilado aqui, que só espera ser encerrado; a abertura (TIMBRO_OPEN) o
# lança direto, sem o LaunchServices, e a lista de processos (TIMBRO_PS) só mostra os deste teste:
# nenhum Timbro de verdade é visto, fechado ou aberto. Os manifestos de sessão são inventados.
set -uo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RAIZ="$(cd "$AQUI/../.." && pwd)"
HOME_REAL="$HOME"
TMP="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/timbro-update-test.XXXXXX")" && pwd -P)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

# Só os processos deste teste, que rodam de dentro da pasta temporária.
meus() { ps -axww -o pid=,command= | awk -v t="$TMP/" 'index($0, t) && $0 !~ /awk|ps -axww/ { print $1 }'; }
encerra_os_meus() {
  local pid
  for pid in $(cat "$TMP/pids" 2>/dev/null); do kill -9 "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; done
  : > "$TMP/pids"
}
cleanup() {
  encerra_os_meus
  rm -rf "$TMP"
}
trap cleanup EXIT

manifestos_reais() {
  local pasta
  for pasta in Mozilla Google/Chrome Chromium; do
    cksum 2>/dev/null < "$HOME_REAL/Library/Application Support/$pasta/NativeMessagingHosts/com.kauanbarateli.timbro.json" || echo ausente
  done
}
antes_manifesto_real="$(manifestos_reais)"
antes_app_real="$(stat -f '%m %i' /Applications/Timbro.app 2>/dev/null || echo ausente)"

export HOME="$TMP/home"
export TIMBRO_APPLICATIONS_DIR="$TMP/Aplicativos"
export TIMBRO_OPEN="$TMP/abrir"
export TIMBRO_PS="$TMP/processos"
export TIMBRO_UPDATE_WAIT=5
mkdir -p "$HOME" "$TIMBRO_APPLICATIONS_DIR"
: > "$TMP/pids"

DESTINO="$TIMBRO_APPLICATIONS_DIR/Timbro.app"
EXECUTAVEL="$DESTINO/Contents/MacOS/Timbro"
PONTE="$DESTINO/Contents/Helpers/timbro-bridge"
SUPORTE="$HOME/Library/Application Support/Timbro"
SESSOES="$SUPORTE/Sessoes"
MANIFESTO="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts/com.kauanbarateli.timbro.json"

falhas=0
ok() { echo "  ok    $1"; }
falha() { echo "  FALHA $1"; falhas=$((falhas + 1)); [ ! -f "$TMP/saida" ] || sed 's/^/        | /' "$TMP/saida"; }
espera() { if eval "$2"; then ok "$1"; else falha "$1"; fi; }

# --- os falsos -----------------------------------------------------------------------------------
cat > "$TIMBRO_PS" <<SH
#!/bin/sh
/bin/ps -axww -o pid=,etime=,comm= | grep -F "$TMP/"
cat "$TMP/outros-processos" 2>/dev/null
true
SH
cat > "$TIMBRO_OPEN" <<SH
#!/bin/sh
echo "\$*" >> "$TMP/aberturas"
for app; do :; done
"\$app/Contents/MacOS/Timbro" > /dev/null 2>&1 &
echo \$! >> "$TMP/pids"
SH
cat > "$TMP/codesign-falso" <<'SH'
#!/bin/sh
for app; do :; done
case " $* " in *" --verify "*) exit 0 ;; esac
time="$(cat "$app/Contents/Resources/time" 2>/dev/null)"
echo "TeamIdentifier=${time:-not set}" >&2
SH
chmod +x "$TIMBRO_PS" "$TIMBRO_OPEN" "$TMP/codesign-falso"

cat > "$TMP/falso.c" <<'C'
#include <signal.h>
#include <stdio.h>
#include <unistd.h>
#ifdef COM_GANCHOS
static const char *volatile gancho = "timbro.debug.session";
#endif
int main(void) {
#ifdef TEIMOSO
  signal(SIGTERM, SIG_IGN);
#endif
#ifdef COM_GANCHOS
  puts(gancho);
#endif
  for (;;) pause();
}
C
compila() { xcrun clang -O0 $1 -o "$TMP/$2" "$TMP/falso.c" || { echo "não compilei o falso" >&2; exit 1; }; }
compila "" falso
compila "-DTEIMOSO" teimoso
compila "-DCOM_GANCHOS" com-ganchos

# novo_app <pasta> [versão] [executável] [identificador]: um Timbro.app de mentira, assinado ad hoc.
novo_app() {
  local pasta="$1" versao="${2:-1}" binario="${3:-falso}" id="${4:-com.kauanbarateli.timbro}"
  rm -rf "$pasta"
  mkdir -p "$pasta/Contents/MacOS" "$pasta/Contents/Helpers" "$pasta/Contents/Resources"
  cat > "$pasta/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$id</string>
  <key>CFBundleExecutable</key><string>Timbro</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.$versao.0</string>
</dict>
</plist>
PLIST
  cp "$TMP/$binario" "$pasta/Contents/MacOS/Timbro"
  printf '#!/bin/sh\necho ponte %s\n' "$versao" > "$pasta/Contents/Helpers/timbro-bridge"
  chmod +x "$pasta/Contents/Helpers/timbro-bridge"
  codesign --force --sign - "$pasta/Contents/Helpers/timbro-bridge" > /dev/null 2>&1
  codesign --force --sign - "$pasta" > /dev/null 2>&1 || { echo "não assinei o falso" >&2; exit 1; }
}

ORIGEM="$TMP/origem/Timbro.app"
instala() { novo_app "$ORIGEM" "${1:-1}" "${2:-falso}"; "$AQUI/install-app.sh" "$ORIGEM" > /dev/null 2>&1; }
abre_o_instalado() {
  "$EXECUTAVEL" > /dev/null 2>&1 &
  echo $! >> "$TMP/pids"
  PID_ABERTO=$!
  sleep 1.2 # o ps mede o tempo aberto em segundos inteiros
}
limpa() {
  encerra_os_meus
  rm -rf "$DESTINO" "$HOME/Library" "$TMP/aberturas" "$TMP/outros-processos"
}
vivo() { kill -0 "$1" 2>/dev/null; }
pid_do_instalado() { /bin/ps -axww -o pid=,comm= | awk -v e="$EXECUTAVEL" '{ p = $1; $1 = ""; sub(/^ /, ""); if ($0 == e) print p }' | head -n 1; }
versao_instalada() { "$PONTE" 2>/dev/null; }

# agora e antes, no formato do manifesto (ISO 8601 em UTC).
iso() { date -u -v"${1:-+0S}" '+%Y-%m-%dT%H:%M:%SZ'; }
# sessao <nome curto> <estado> [updatedAt]: um manifesto como o que a Session grava.
sessao() {
  local id pasta
  id="$(printf '%08d-0000-4000-8000-000000000000' "$1")"
  pasta="$SESSOES/$id"
  mkdir -p "$pasta"
  cat > "$pasta/manifesto.json" <<JSON
{
  "id" : "$id",
  "schema" : 1,
  "startedAt" : "$(iso -1H)",
  "state" : "$2",
  "tracks" : {
    "microphone" : "microfone.caf"
  },
  "updatedAt" : "${3:-$(iso)}"
}
JSON
  echo "$pasta"
}
confere() { "$AQUI/update-app.sh" --conferir > "$TMP/saida" 2>&1; }
atualiza() { "$AQUI/update-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1; }
retrato_das_sessoes() { (cd "$SESSOES" 2>/dev/null && find . -type f -exec cksum {} + | sort) || true; }

# --- os estados que recusam são os que a Session grava ---------------------------------------------
echo "contrato com o manifesto"
ESTADOS="$RAIZ/Packages/TimbroKit/Sources/TimbroKit/Session/SessionState.swift"
for estado in recording paused processing reviewing saved; do
  espera "a Session grava o estado \"$estado\"" "grep -q 'case .$estado: \"$estado\"' '$ESTADOS'"
done

# --- sem o que atualizar ---------------------------------------------------------------------------
echo "sem um Timbro instalado"
limpa
novo_app "$ORIGEM" 1
confere
codigo=$?
espera "--conferir recusa e aponta o make install" "[ $codigo -eq 1 ] && grep -q 'make install' '$TMP/saida'"
atualiza
codigo=$?
espera "a atualização também, sem criar nada" "[ $codigo -eq 1 ] && [ ! -e '$DESTINO' ] && [ ! -e '$MANIFESTO' ]"
novo_app "$DESTINO" 1 falso "com.outra.coisa"
atualiza
codigo=$?
espera "recusa quando o app instalado não é o Timbro, sem tocar nele" "[ $codigo -eq 1 ] && grep -q 'não é o Timbro' '$TMP/saida' && [ \"\$(versao_instalada)\" = 'ponte 1' ]"

echo "com as duas trocas separadas, não faz nada"
HOME="$HOME_REAL" "$AQUI/update-app.sh" --conferir > "$TMP/saida" 2>&1
codigo=$?
espera "TIMBRO_APPLICATIONS_DIR com a pasta pessoal de verdade é recusado" "[ $codigo -eq 1 ] && grep -q 'só para testar' '$TMP/saida'"
env -u TIMBRO_APPLICATIONS_DIR "$AQUI/update-app.sh" --conferir > "$TMP/saida" 2>&1
codigo=$?
espera "uma pasta pessoal trocada sem TIMBRO_APPLICATIONS_DIR é recusada" "[ $codigo -eq 1 ] && grep -q 'não é a sua pasta pessoal' '$TMP/saida'"

# --- o caminho normal ------------------------------------------------------------------------------
echo "atualizar com o instalado aberto"
limpa
instala 1
abre_o_instalado
velho=$PID_ABERTO
sessao 1 saved "$(iso -2H)" > /dev/null
sessao 2 kept > /dev/null
sessao 3 failed > /dev/null
sessao 4 exportPending > /dev/null
antes_sessoes="$(retrato_das_sessoes)"
confere
codigo=$?
espera "--conferir deixa passar sessões salvas, guardadas, com falha e esperando a pasta" "[ $codigo -eq 0 ] && grep -q 'Nada impede' '$TMP/saida'"
espera "--conferir não fecha nada" "vivo $velho"
novo_app "$ORIGEM" 2
atualiza
codigo=$?
espera "atualiza sem erro" "[ $codigo -eq 0 ]"
espera "fecha o instalado pelo PID" "! vivo $velho && grep -q 'PID $velho' '$TMP/saida'"
espera "o app instalado é o novo" "[ \"\$(versao_instalada)\" = 'ponte 2' ] && [ \"\$(plutil -extract CFBundleShortVersionString raw -o - '$DESTINO/Contents/Info.plist')\" = '0.2.0' ]"
espera "reabre uma instância nova, em segundo plano, o app instalado" "[ \"\$(cat '$TMP/aberturas')\" = '-n -g $DESTINO' ]"
novo="$(pid_do_instalado)"
espera "o novo processo está no ar" "[ -n '$novo' ] && [ '$novo' != '$velho' ] && grep -q 'PID $novo' '$TMP/saida'"
espera "a ponte aponta para o executável de dentro do app" "[ \"\$(plutil -extract path raw -o - '$MANIFESTO')\" = '$PONTE' ]"
espera "as sessões ficaram como estavam" "[ \"\$(retrato_das_sessoes)\" = '$antes_sessoes' ]"
espera "sem sobras da troca" "[ ! -e '$DESTINO.novo' ] && [ ! -e '$DESTINO.antigo' ]"
falsa_ponte="$TMP/ponte-dev"
printf '#!/bin/sh\nexit 0\n' > "$falsa_ponte"
chmod +x "$falsa_ponte"
"$AQUI/install-host.sh" "$falsa_ponte" > "$TMP/saida" 2>&1
codigo=$?
espera "o make install-host continua recusando o manifesto do instalado" "[ $codigo -ne 0 ] && grep -q 'Não vou sobrescrever' '$TMP/saida' && [ \"\$(plutil -extract path raw -o - '$MANIFESTO')\" = '$PONTE' ]"

echo "atualizar com o instalado fechado"
limpa
instala 1
novo_app "$ORIGEM" 2
atualiza
codigo=$?
espera "atualiza e abre" "[ $codigo -eq 0 ] && [ \"\$(versao_instalada)\" = 'ponte 2' ] && [ -n \"\$(pid_do_instalado)\" ]"

echo "com outro Timbro aberto"
limpa
instala 1
echo "999999 00:10 /outro/checkout/build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro" > "$TMP/outros-processos"
novo_app "$ORIGEM" 2
atualiza
codigo=$?
espera "troca o app, mas não abre um segundo" "[ $codigo -eq 0 ] && [ \"\$(versao_instalada)\" = 'ponte 2' ] && [ ! -e '$TMP/aberturas' ]"
espera "diz qual está aberto e o que fazer" "grep -q '999999' '$TMP/saida' && grep -q 'Feche o outro' '$TMP/saida'"
abre_o_instalado
novo_app "$ORIGEM" 3
atualiza
codigo=$?
espera "se o instalado já estava aberto, reabre e avisa do outro" "[ $codigo -eq 0 ] && [ -n \"\$(pid_do_instalado)\" ] && grep -q 'há outro Timbro aberto' '$TMP/saida'"
limpa
instala 1
mkdir -p "$TMP/Debug"
novo_app "$TMP/Debug/Timbro.app" 9
"$TMP/Debug/Timbro.app/Contents/MacOS/Timbro" --fake-session > /dev/null 2>&1 &
echo $! >> "$TMP/pids"
sleep 0.5
novo_app "$ORIGEM" 2
atualiza
codigo=$?
espera "um Timbro de teste (--fake-session) não conta como outro" "[ $codigo -eq 0 ] && [ -n \"\$(pid_do_instalado)\" ] && ! grep -q 'outro Timbro' '$TMP/saida'"

# --- o que recusa --------------------------------------------------------------------------------
for estado in recording paused processing; do
  echo "recusa com uma sessão em $estado"
  limpa
  instala 1
  abre_o_instalado
  sessao 7 "$estado" > /dev/null
  confere
  codigo=$?
  espera "--conferir sai com 3 e diz o estado" "[ $codigo -eq 3 ] && grep -q 'manifesto: $estado' '$TMP/saida'"
  novo_app "$ORIGEM" 2
  atualiza
  codigo=$?
  espera "a atualização não fecha nem troca nada" "[ $codigo -eq 3 ] && vivo $PID_ABERTO && [ \"\$(versao_instalada)\" = 'ponte 1' ] && [ ! -e '$TMP/aberturas' ]"
done
echo "gravação interrompida, com o Timbro fechado"
limpa
instala 1
sessao 7 recording > /dev/null
confere
codigo=$?
espera "recusa e diz como resolver" "[ $codigo -eq 3 ] && grep -q 'Processar o que foi gravado ou Descartar' '$TMP/saida'"

echo "manifesto que não se lê"
limpa
instala 1
pasta="$(sessao 8 saved)"
echo '{ "id": ' > "$pasta/manifesto.json"
confere
codigo=$?
espera "recusa" "[ $codigo -eq 3 ] && grep -qi 'consegui ler o manifesto' '$TMP/saida'"
rm "$pasta/manifesto.json"
confere
codigo=$?
espera "uma pasta nova sem manifesto também recusa" "[ $codigo -eq 3 ] && grep -qi 'sem manifesto\\|não tem manifesto' '$TMP/saida'"
touch -t 202001010000 "$pasta"
confere
codigo=$?
espera "uma pasta antiga sem manifesto não" "[ $codigo -eq 0 ]"

echo "revisão de falantes"
limpa
instala 1
abre_o_instalado
sessao 9 reviewing > /dev/null
confere
codigo=$?
espera "aberta no instalado: recusa" "[ $codigo -eq 3 ] && grep -q 'revisão de falantes' '$TMP/saida'"
sessao 9 reviewing "$(iso -1H)" > /dev/null
confere
codigo=$?
espera "de antes de o instalado abrir (ficou do app fechado): deixa passar" "[ $codigo -eq 0 ]"
limpa
instala 1
sessao 9 reviewing > /dev/null
confere
codigo=$?
espera "com o instalado fechado: deixa passar" "[ $codigo -eq 0 ]"

echo "Claude organizando"
limpa
instala 1
abre_o_instalado
pasta="$(sessao 10 saved "$(iso -1H)")"
echo '{ "isClosed" : false, "schema" : 1, "stage" : "pending" }' > "$pasta/organizacao.json"
confere
codigo=$?
espera "com o instalado aberto: recusa" "[ $codigo -eq 3 ] && grep -q 'Claude está organizando' '$TMP/saida'"
echo '{ "isClosed" : false, "schema" : 1, "stage" : "failed" }' > "$pasta/organizacao.json"
confere
codigo=$?
espera "uma organização que falhou não impede" "[ $codigo -eq 0 ]"
echo '{ "isClosed" : false, "schema" : 1, "stage" : "pending" }' > "$pasta/organizacao.json"
encerra_os_meus
confere
codigo=$?
espera "com o instalado fechado, a pendente é retomada na abertura: não impede" "[ $codigo -eq 0 ]"

echo "reunião salva ainda na tela"
limpa
instala 1
abre_o_instalado
sessao 11 saved > /dev/null
confere
codigo=$?
espera "deixa passar e avisa que a revisão dela não volta" "[ $codigo -eq 0 ] && grep -q 'Revisar falantes não' '$TMP/saida'"

echo "um app que não fecha"
limpa
instala 1 teimoso
abre_o_instalado
novo_app "$ORIGEM" 2
TIMBRO_UPDATE_WAIT=2 "$AQUI/update-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1
codigo=$?
espera "desiste sem trocar, sem SIGKILL" "[ $codigo -eq 1 ] && grep -q 'não fechou' '$TMP/saida' && vivo $PID_ABERTO && [ \"\$(versao_instalada)\" = 'ponte 1' ]"

echo "um build com os ganchos de depuração"
limpa
instala 1
abre_o_instalado
novo_app "$ORIGEM" 2 com-ganchos
atualiza
codigo=$?
espera "recusa antes de fechar" "[ $codigo -eq 1 ] && grep -q 'build Debug' '$TMP/saida' && vivo $PID_ABERTO && [ \"\$(versao_instalada)\" = 'ponte 1' ]"

echo "uma ponte de outra origem"
limpa
instala 1
abre_o_instalado
echo '{ "name": "com.kauanbarateli.timbro", "description": "outra coisa", "path": "/opt/outra/ponte", "type": "stdio" }' > "$MANIFESTO"
novo_app "$ORIGEM" 2
atualiza
codigo=$?
espera "recusa antes de fechar" "[ $codigo -ne 0 ] && grep -q 'Não vou sobrescrever' '$TMP/saida' && vivo $PID_ABERTO && [ \"\$(versao_instalada)\" = 'ponte 1' ]"

echo "assinatura (com um codesign de mentira, para haver um team)"
com_time() { # com_time <pasta> <team ou vazio>
  printf '%s' "$2" > "$1/Contents/Resources/time"
}
assinatura() { # assinatura <team do instalado> <team do novo>
  limpa
  instala 1
  com_time "$DESTINO" "$1"
  novo_app "$ORIGEM" 2
  com_time "$ORIGEM" "$2"
  TIMBRO_CODESIGN="$TMP/codesign-falso" "$AQUI/update-app.sh" "$ORIGEM" > "$TMP/saida" 2>&1
}
assinatura TIMEUMXXXX ""
codigo=$?
espera "do certificado para ad hoc: recusa e manda rodar make signing" "[ $codigo -eq 1 ] && grep -q 'make signing' '$TMP/saida' && [ \"\$(versao_instalada)\" = 'ponte 1' ]"
espera "sem escrever o team" "! grep -q 'TIMEUMXXXX' '$TMP/saida'"
assinatura TIMEUMXXXX TIMEDOISXX
codigo=$?
espera "outro team: recusa, sem escrever nenhum dos dois" "[ $codigo -eq 1 ] && grep -q 'outro team' '$TMP/saida' && ! grep -q 'TIMEUMXXXX\\|TIMEDOISXX' '$TMP/saida' && [ \"\$(versao_instalada)\" = 'ponte 1' ]"
assinatura TIMEUMXXXX TIMEUMXXXX
codigo=$?
espera "o mesmo team: atualiza, sem aviso de ad hoc e sem escrever o team" "[ $codigo -eq 0 ] && [ \"\$(versao_instalada)\" = 'ponte 2' ] && ! grep -q 'ad hoc\\|TIMEUMXXXX' '$TMP/saida'"
assinatura "" ""
codigo=$?
espera "ad hoc sobre ad hoc: atualiza com aviso" "[ $codigo -eq 0 ] && [ \"\$(versao_instalada)\" = 'ponte 2' ] && grep -q 'assinado ad hoc' '$TMP/saida'"

echo "make status"
limpa
instala 1
abre_o_instalado
sessao 12 recording > /dev/null
"$AQUI/app-status.sh" > "$TMP/saida" 2>&1
codigo=$?
espera "roda sem erro" "[ $codigo -eq 0 ]"
espera "mostra o instalado, a assinatura, o PID, a sessão, o veredito e a ponte" "grep -q '^Instalado: .*versão 0.1.0' '$TMP/saida' && grep -q '^Assinatura:  ad hoc' '$TMP/saida' && grep -q 'PID $PID_ABERTO' '$TMP/saida' && grep -q '1 gravando' '$TMP/saida' && grep -q '^Atualização: agora não' '$TMP/saida' && grep -q 'Firefox aponta para o app instalado' '$TMP/saida'"

echo "make run com o instalado aberto"
# Só o alvo que confere: o make run em si faz `pkill -x Timbro`, que alcançaria um Timbro de verdade.
limpa
instala 1
abre_o_instalado
make -C "$RAIZ" check-installed-closed > "$TMP/saida" 2>&1
codigo=$?
espera "recusa, aponta o make update e não fecha nada" "[ $codigo -ne 0 ] && grep -q 'make update' '$TMP/saida' && vivo $PID_ABERTO"
encerra_os_meus
make -C "$RAIZ" check-installed-closed > "$TMP/saida" 2>&1
codigo=$?
espera "com o instalado fechado, deixa passar" "[ $codigo -eq 0 ]"

echo "nada tocou no /Applications nem no HOME de verdade"
espera "os manifestos de verdade são os mesmos de antes" "[ '$antes_manifesto_real' = '$(manifestos_reais)' ]"
espera "o /Applications/Timbro.app de verdade é o mesmo de antes" "[ '$antes_app_real' = '$(stat -f '%m %i' /Applications/Timbro.app 2>/dev/null || echo ausente)' ]"

echo
if [ "$falhas" -eq 0 ]; then
  echo "update-app: tudo certo"
else
  echo "update-app: $falhas falha(s)"
  exit 1
fi
