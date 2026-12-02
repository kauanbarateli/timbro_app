#!/bin/bash
# Percorre o que o ticket 19 deixa verificável sem VoiceOver, sem segundo monitor e sem as permissões
# do macOS: teclado e foco, a árvore de acessibilidade, os anúncios de estado, os monitores e os
# Spaces. O app roda com `--fake-session` e `--preferences-suite`, então nada toca nas preferências
# nem na posição do ícone de verdade do Kauan. Tudo é o código real do app; o que é falso é o
# microfone, o áudio da reunião, as permissões e os monitores (`ScreenGeometryDebug`).
#
# Como lê o foco: `dump-accessibility` despeja a árvore que o VoiceOver percorre, lida de dentro do
# processo (papel, rótulo, valor, dica, foco), e `a11y key <tecla>` entrega a tecla à janela que tem
# o teclado pelo mesmo caminho de uma tecla de verdade (`NSWindow.sendEvent`). Nenhum dos dois pede
# a permissão de acessibilidade do macOS.
#
# Seções:
#   A  painel Gravar reunião pelo teclado: foco no botão principal, Tab em ordem visual, Return e
#      Espaço, Esc, e o app da frente continua o mesmo
#   B  painéis que abrem sozinhos não tomam o teclado; abertos pela pessoa, o foco vai ao principal
#      (permissão, pasta indisponível, gravação interrompida, salvo com revisão)
#   C  janelas Revisar falantes e Configurações: árvore de acessibilidade e teclado
#   D  VoiceOver: cada controle com rótulo, o rótulo do ícone em cada estado e os anúncios
#   E  monitores simulados: ligar, desligar, trocar, posição salva fora de todos os monitores
#   F  Spaces e tela cheia: os atributos da janela do ícone e do painel
#   G  capturas com o anel de foco (docs/evidencias/19/capturas)
#
# Limite conhecido: uma janela comum (revisão, Configurações) só vira a janela-chave com o app
# ativo, e um agente não consegue ativar o Timbro se outro app segura o primeiro plano. Nessas
# janelas a tecla vai à janela visível e o `isKey` do despejo diz a verdade; o Tab entre controles
# delas fica para o roteiro do Kauan (README, "O que é seu").
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga a pasta temporária. Se houver
# outro Timbro aberto, espera (até 30 min) em vez de mandar comandos para ele.
#
#   docs/evidencias/19/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
app="$root/build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro"
out="$here/fluxo-com-falsos"
caps="$here/capturas"
work="$(mktemp -d)"
suite="com.kauanbarateli.timbro.t19-verificacao"
py="$here/arvore.py"
pid=""
failed=0

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

# Um Timbro de verdade aberto também receberia os comandos (as notificações são para todos).
busy() { # só conta o executável do Timbro, não um shell cuja linha de comando cita o caminho
  pgrep -f "Timbro.app/Contents/MacOS/Timbro" | while read -r p; do
    case "$(ps -o comm= -p "$p" 2>/dev/null)" in
      */Timbro.app/Contents/MacOS/Timbro) echo busy ;;
    esac
  done | grep -q busy
}
wait_free() {
  for _ in $(seq 1 360); do busy || return 0; sleep 5; done
  echo "Outro Timbro segue aberto depois de 30 min." >&2
  return 1
}

[[ -x "$app" ]] || make -C "$root" build >/dev/null
rm -rf "$out" "$caps"
mkdir -p "$out" "$caps"
swiftc "$here/../01/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null

tool() { "$work/timbro-debug" "$@"; }
launch() { # launch [VAR=valor ...]: abre um Timbro falso, na pasta de trabalho fixa
  wait_free
  env TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_FOLDER="$work/fake" "$@" \
    "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
  pid=$!
  sleep 3
}
quit() { # encerra com SIGTERM o processo que este script abriu
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
}
crash() { # kill -9 pelo PID: o app não tem como se despedir
  kill -9 "$pid"
  wait "$pid" 2>/dev/null || true
  pid=""
}
await_file() { # await_file <arquivo>: o gancho grava de forma assíncrona
  for _ in $(seq 1 40); do
    [[ -s "$1" ]] && python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$1" 2>/dev/null && return 0
    sleep 0.1
  done
  return 1
}
snap() { # snap <nome>: estado em <nome>.json e árvore de acessibilidade em a11y-<nome>.json
  rm -f "$out/$1.json" "$out/a11y-$1.json"
  tool dump-state "$out/$1.json"
  tool dump-accessibility "$out/a11y-$1.json"
  await_file "$out/$1.json"
  await_file "$out/a11y-$1.json"
}
field() { # field <nome> <expressão python sobre d>: lê do estado
  python3 -c "import json,sys; d=json.load(open('$out/$1.json')); print($2)"
}
focus() { python3 "$py" focused "$out/a11y-$1.json" "${2:-controls}"; }
check() { # check <descrição> <comando...>: registra ✔ ou ✘
  local what="$1"; shift
  if "$@"; then echo "   ✔ $what"; else echo "   ✘ $what"; failed=1; fi
}
equals() { [[ "$1" == "$2" ]]; }
key() { tool a11y key "$1"; sleep 0.35; }
wait_state() { # wait_state <estado> [segundos]
  local target="$1" limit="${2:-30}" kind=""
  for _ in $(seq 1 $((limit * 3))); do
    snap poll
    kind="$(field poll "d['session']['state']" 2>/dev/null || true)"
    [[ "$kind" == "$target" ]] && { rm -f "$out/poll.json" "$out/a11y-poll.json"; return 0; }
  done
  echo "   (o estado $target não chegou em $limit s; parou em '$kind')"
  return 1
}
reopen_by_person() { # o clique fecha o painel que abriu sozinho e outro o reabre pela pessoa
  tool click-icon; sleep 0.7
  snap tmp
  if [[ "$(field tmp "d['controls']['isOpen']")" != "True" ]]; then tool click-icon; sleep 0.9; fi
  rm -f "$out/tmp.json" "$out/a11y-tmp.json"
}
short() { python3 -c "import sys; print(sys.argv[1] if len(sys.argv[1]) < 60 else sys.argv[1][:60] + '…')" "$1"; }

{
  echo "Timbro (macOS $(sw_vers -productVersion)) com --fake-session e --preferences-suite"
  echo

  # ---------------------------------------------------------------------------------------------
  echo "== A · painel Gravar reunião pelo teclado =="
  launch
  snap A0-repouso
  before="$(field A0-repouso "d['frontmostApp']")"
  echo "   app da frente antes: $before"
  tool click-icon; sleep 1.1
  snap A1-aberto
  echo "   aberto pelo clique no ícone; foco em: $(focus A1-aberto)"
  check "o painel é a janela-chave e o foco está em Iniciar gravação" \
    equals "$(field A1-aberto "d['controls']['isKeyWindow']"):$(focus A1-aberto)" "True:Iniciar gravação"
  check "o app da frente continua o mesmo (o NSPanel não ativa o app)" \
    equals "$(field A1-aberto "d['frontmostApp']")" "$before"
  check "o painel é nonactivating e o ícone nunca vira janela-chave" \
    equals "$(field A1-aberto "d['controls']['nonactivatingPanel']"):$(field A1-aberto "d['icon']['canBecomeKey']")" "True:False"
  python3 "$py" tree "$out/a11y-A1-aberto.json" controls > "$out/arvore-A1-controles.txt"

  order=""
  for _ in 1 2 3 4 5; do
    key tab; snap tmp
    order="$order$(focus tmp) → "
  done
  rm -f "$out/tmp.json" "$out/a11y-tmp.json"
  echo "   Tab ×5 a partir do principal: ${order% → }"
  check "o Tab percorre os controles em ordem visual e volta ao principal" \
    equals "${order% → }" "Ajustes → Nome da outra pessoa → Baixar (21 MB) → Iniciar gravação → Ajustes"
  key tab; key tab; key tab        # de novo no principal (Ajustes → Nome → Baixar → Iniciar)
  key return; sleep 1.2
  snap A2-gravando
  echo "   Return no principal: sessão=$(field A2-gravando "d['session']['state']"), foco em: $(focus A2-gravando)"
  check "Return inicia a gravação e o foco vai ao botão Encerrar gravação" \
    equals "$(field A2-gravando "d['session']['state']"):$(focus A2-gravando)" "recording:Encerrar gravação"
  key tab; snap tmp
  check "Tab chega ao Pausar gravação" equals "$(focus tmp)" "Pausar gravação"
  key space; sleep 0.9
  snap A3-pausado
  check "Espaço pausa e a tela de pausa mantém o foco no principal" \
    equals "$(field A3-pausado "d['session']['state']"):$(focus A3-pausado)" "paused:Encerrar gravação"
  key tab; snap tmp
  check "Tab chega ao Continuar gravação" equals "$(focus tmp)" "Continuar gravação"
  key return; sleep 0.9
  snap A4-retomado
  check "Return retoma" equals "$(field A4-retomado "d['session']['state']")" "recording"
  key escape; sleep 0.7
  snap A5-esc
  check "Esc fecha o painel e a gravação continua" \
    equals "$(field A5-esc "d['controls']['isOpen']"):$(field A5-esc "d['session']['state']")" "False:recording"
  check "Esc devolve o teclado: o painel não é mais a janela-chave e o app não está ativo" \
    equals "$(field A5-esc "d['controls']['isKeyWindow']"):$(field A5-esc "d['appIsActive']")" "False:False"
  check "o app da frente continua o mesmo depois do Esc" \
    equals "$(field A5-esc "d['frontmostApp']")" "$before"
  tool session stop
  wait_state saved 40
  snap A6-salvo
  check "o painel que abriu sozinho (arquivo salvo) não toma o teclado" \
    equals "$(field A6-salvo "d['controls']['isOpen']"):$(field A6-salvo "d['controls']['isKeyWindow']")" "True:False"
  key escape; sleep 0.5
  snap tmp
  check "Esc não faz nada num painel que abriu sozinho: ele não tem o teclado" \
    equals "$(field tmp "d['controls']['isOpen']")" "True"
  rm -f "$out/tmp.json" "$out/a11y-tmp.json"
  tool session dismiss; sleep 0.6

  # ---------------------------------------------------------------------------------------------
  echo
  echo "== B · painéis que abrem sozinhos e o foco quando a pessoa os abre =="
  tool session deny-system-audio; sleep 0.3
  tool session start; sleep 1.5
  snap B1-permissao-sozinho
  check "permissão: abriu sozinho, sem o teclado" \
    equals "$(field B1-permissao-sozinho "d['controls']['screen']"):$(field B1-permissao-sozinho "d['controls']['isKeyWindow']")" "permission:False"
  reopen_by_person; snap B1-permissao
  echo "   permissão, aberta pela pessoa: foco em $(focus B1-permissao)"
  check "permissão: o foco vai a Tentar novamente" equals "$(focus B1-permissao)" "Tentar novamente"
  python3 "$py" controls "$out/a11y-B1-permissao.json" controls > "$out/controles-B1-permissao.txt"
  key tab; snap tmp; second="$(focus tmp)"
  key tab; snap tmp; third="$(focus tmp)"
  echo "   Tab: $second → $third"
  check "permissão: Tab vai a Fechar e depois ao atalho dos Ajustes do Mac (ordem visual, a partir do principal)" \
    equals "$second → $third" "Fechar → Abrir Ajustes do Mac"
  key escape; sleep 0.5
  tool session grant-system-audio; sleep 0.3
  tool session dismiss; sleep 0.8

  tool session destination-gone; sleep 0.3
  tool session start; sleep 3; tool session stop
  wait_state exportPending 40
  reopen_by_person; snap B2-pasta
  echo "   pasta indisponível, aberta pela pessoa: foco em $(focus B2-pasta)"
  check "pasta indisponível: o foco vai a Escolher outro local" \
    equals "$(field B2-pasta "d['controls']['screen']"):$(focus B2-pasta)" "exportPending:Escolher outro local"
  key tab; snap tmp
  check "pasta indisponível: Tab vai a Agora não" equals "$(focus tmp)" "Agora não"
  key escape; sleep 0.5
  tool session destination-back; sleep 0.3
  tool session dismiss; sleep 0.8
  quit

  # kill -9 numa gravação: a sessão fica interrompida e o painel de recuperação abre ao reabrir
  rm -rf "$work/fake"
  launch
  tool session start; sleep 4
  crash
  launch
  wait_state interrupted 30
  snap B3-interrompida-sozinho
  check "gravação interrompida: abriu sozinha, sem o teclado" \
    equals "$(field B3-interrompida-sozinho "d['controls']['isOpen']"):$(field B3-interrompida-sozinho "d['controls']['isKeyWindow']")" "True:False"
  reopen_by_person; snap B3-interrompida
  echo "   gravação interrompida, aberta pela pessoa: foco em $(focus B3-interrompida)"
  check "gravação interrompida: o foco vai a Processar o que foi gravado" \
    equals "$(focus B3-interrompida)" "Processar o que foi gravado"
  key tab; snap tmp
  check "gravação interrompida: Tab vai a Descartar" equals "$(focus tmp)" "Descartar"
  key escape; sleep 0.4
  tool session discard; sleep 1
  quit

  # salvo com falantes a revisar
  rm -rf "$work/fake"
  launch
  tool session install-model; sleep 1.2
  tool session start; sleep 3; tool session stop
  wait_state saved 60
  reopen_by_person; snap B4-salvo
  echo "   salvo com revisão, aberto pela pessoa: foco em $(focus B4-salvo)"
  check "salvo com revisão: o foco vai a Revisar falantes" \
    equals "$(field B4-salvo "d['controls']['canReview']"):$(focus B4-salvo)" "True:Revisar falantes"
  key tab; snap tmp
  check "salvo com revisão: Tab vai a Ver destino" equals "$(focus tmp)" "Ver destino"
  rm -f "$out/tmp.json" "$out/a11y-tmp.json"
  key escape; sleep 0.4

  # ---------------------------------------------------------------------------------------------
  echo
  echo "== C · janelas Revisar falantes e Configurações =="
  tool session review; sleep 1.8
  snap C1-revisao
  python3 "$py" tree "$out/a11y-C1-revisao.json" review > "$out/arvore-C1-revisao.txt"
  python3 "$py" controls "$out/a11y-C1-revisao.json" review > "$out/controles-C1-revisao.txt"
  echo "   revisão aberta: $(field C1-revisao "d['review']['groups'][0]['label']")"
  check "revisão: cada grupo diz o número, o nome e quantas falas tem" \
    equals "$(field C1-revisao "all(g['label'].startswith('Grupo %d: ' % (i + 1)) and 'fala' in g['label'] for i, g in enumerate(d['review']['groups']))")" "True"
  check "revisão: a lista de grupos e o detalhe têm nome" \
    equals "$(python3 "$py" review-names "$out/a11y-C1-revisao.json")" "True"
  key down; snap C2-revisao-seta
  check "revisão: a seta para baixo escolhe o grupo seguinte" \
    equals "$(field C2-revisao-seta "d['review']['selectedGroup']")" "Participante 2"
  key space; sleep 0.4; snap C3-revisao-espaco
  check "revisão: Espaço toca o trecho" equals "$(field C3-revisao-espaco "d['review']['isPlaying']")" "True"
  key space; sleep 0.3
  tool session review-name:Bernardo; tool session review-confirm; sleep 0.4
  key escape; sleep 0.5; snap C4-revisao-esc
  check "revisão: Esc com correções por salvar pergunta antes de sair" \
    equals "$(field C4-revisao-esc "d['review']['isConfirmingLeave']"):$(field C4-revisao-esc "d['review']['hasChanges']")" "True:True"
  echo "   anúncio da revisão ao confirmar: \"$(field C4-revisao-esc "d['review']['announcement']")\""
  tool session review-leave-cancel; sleep 0.3
  tool session review-leave-confirm; sleep 1
  tool session dismiss; sleep 0.6

  for tab in aparencia arquivos integracoes instrucoes; do
    tool settings open "$tab"; sleep 1.6
    snap "C5-ajustes-$tab"
    python3 "$py" tree "$out/a11y-C5-ajustes-$tab.json" settings > "$out/arvore-C5-ajustes-$tab.txt"
    python3 "$py" controls "$out/a11y-C5-ajustes-$tab.json" settings > "$out/controles-C5-ajustes-$tab.txt"
  done
  tool settings close; sleep 0.3
  check "Configurações: as quatro abas são botões com nome, e a faixa tem rótulo" \
    equals "$(python3 "$py" settings-tabs "$out/a11y-C5-ajustes-arquivos.json")" "True"
  check "Configurações › Aparência: a aba marcada diz que está selecionada e o formato em uso diz Em uso" \
    equals "$(grep -c 'Redondo \[selecionado, valor=Em uso\]' "$out/controles-C5-ajustes-aparencia.txt")" "1"
  check "Configurações › Instruções: o campo Seu nome tem rótulo e o idioma tem valor" \
    equals "$(grep -c -E 'TextField: Seu nome|PopUpButton: Idioma \[valor=Português' "$out/controles-C5-ajustes-instrucoes.txt")" "2"
  quit

  # ---------------------------------------------------------------------------------------------
  echo
  echo "== D · VoiceOver: rótulos e anúncios =="
  rm -rf "$work/fake"
  launch
  snap D0
  check "o ícone diz o estado em repouso" \
    equals "$(field D0 "d['icon']['accessibilityLabel']")" "Timbro, pronto para gravar"
  tool session start; sleep 2.2; snap D1
  echo "   gravando: \"$(field D1 "d['icon']['accessibilityLabel']")\""
  check "o ícone diz o estado e o tempo gravando" \
    equals "$(field D1 "d['icon']['accessibilityLabel']")" "Timbro, gravando, menos de 1 minuto"
  tool session pause; sleep 0.8; snap D2
  check "o ícone diz que está pausado" \
    equals "$(field D2 "d['icon']['accessibilityLabel']")" "Timbro, gravação pausada, menos de 1 minuto"
  tool session resume; sleep 0.8
  tool session sleep; sleep 0.8      # o Mac dorme: pausa de novo, agora por repouso
  tool session resume; sleep 0.8
  tool session stop
  wait_state saved 40
  snap D3
  tool session dismiss; sleep 0.6
  tool session deny-system-audio; sleep 0.3
  tool session start; sleep 1.5; snap D4
  check "o ícone diz que precisa de atenção, e o anúncio diz de quê" \
    equals "$(field D4 "d['icon']['accessibilityLabel']")" "Timbro, precisa de atenção"
  tool session grant-system-audio; sleep 0.3
  tool session dismiss; sleep 0.6
  snap D5
  python3 "$py" announcements "$out/D5.json" > "$out/anuncios.txt"
  echo "   anúncios, em ordem:"
  sed 's/^/     /' "$out/anuncios.txt"
  check "cada transição de estado gerou um anúncio, e os urgentes vão com prioridade alta" \
    equals "$(python3 "$py" announcements-in-order "$out/anuncios.txt" \
      "       Timbro, gravando" \
      "       Timbro, gravação pausada" \
      "       Timbro, gravando" \
      "(alto) Timbro, gravação pausada porque o Mac entrou em repouso" \
      "       Timbro, gravando" \
      "       Timbro, transcrevendo a gravação" \
      "       Timbro, transcrição salva. Há falantes para revisar." \
      "       Timbro, pronto para gravar" \
      "(alto) Timbro precisa de permissão: áudio da reunião")" "True"

  # a árvore de todas as janelas: nenhum controle sem rótulo
  tool dump-accessibility "$out/a11y-D6-todas.json"
  await_file "$out/a11y-D6-todas.json"
  check "nenhum controle sem rótulo, título ou valor no ícone nem no painel" \
    python3 "$py" unlabeled "$out/a11y-D6-todas.json" icon controls
  for f in "$out"/a11y-C1-revisao.json "$out"/a11y-C5-ajustes-*.json; do
    name="$(basename "$f" .json)"
    win=review; [[ "$name" == a11y-C5-* ]] && win=settings
    check "nenhum controle sem rótulo em $name" python3 "$py" unlabeled "$f" "$win"
  done
  quit

  # ---------------------------------------------------------------------------------------------
  echo
  echo "== E · monitores simulados =="
  defaults delete "$suite" 2>/dev/null || true
  launch
  geometry() { snap "$1"; }
  inside() { python3 "$py" inside "$out/$1.json" "$2"; }
  icon_screen() { python3 "$py" icon-screen "$out/$1.json"; }
  icon_x() { field "$1" "int(__import__('re').findall(r'-?\\d+', d['icon']['frame'])[0])"; }
  saved() { defaults read "$suite" floatingIcon.origin 2>/dev/null | tr -d '\n ;{}'; }

  geometry E0-real
  echo "   monitores de verdade: $(field E0-real "d['screens']['visibleFrames']")"
  tool screens two-right; sleep 0.8
  tool drag-icon 700 0; sleep 1
  geometry E1-segundo
  second_x="$(icon_x E1-segundo)"
  echo "   dois monitores (simulados), ícone arrastado para o segundo: x=$second_x; salvo: $(saved)"
  check "o ícone está no segundo monitor e a posição ficou guardada" \
    equals "$(icon_screen E1-segundo):$(python3 -c "print('x=$second_x' in '$(saved)')")" "1:True"
  tool click-icon; sleep 1.2; geometry E2-painel-segundo
  check "o painel abriu junto do ícone, dentro do segundo monitor" \
    equals "$(inside E2-painel-segundo icone):$(inside E2-painel-segundo painel)" "True:True"
  tool screens single; sleep 1; geometry E3-segundo-desligado
  echo "   segundo monitor desligado: ícone em x=$(icon_x E3-segundo-desligado); salvo: $(saved)"
  check "desligar o monitor leva o ícone para um monitor que existe" \
    equals "$(icon_screen E3-segundo-desligado):$(inside E3-segundo-desligado icone)" "0:True"
  check "o painel aberto acompanha o ícone e fica na tela" \
    equals "$(field E3-segundo-desligado "d['controls']['isOpen']"):$(inside E3-segundo-desligado painel)" "True:True"
  check "a posição que a pessoa escolheu continua guardada" \
    equals "$(python3 -c "print('x=$second_x' in '$(saved)')")" "True"
  tool screens two-right; sleep 1; geometry E4-religado
  check "religar o monitor devolve o ícone ao lugar que ele tinha" \
    equals "$(icon_screen E4-religado):$(icon_x E4-religado)" "1:$second_x"
  check "o painel aberto volta com o ícone" \
    equals "$(inside E4-religado painel)" "True"
  tool screens small; sleep 1; geometry E5-pequeno
  check "um monitor menor do que o lugar do ícone o traz para dentro" \
    equals "$(inside E5-pequeno icone):$(inside E5-pequeno painel)" "True:True"
  tool screens real; sleep 0.8
  tool a11y key escape; sleep 0.3
  quit

  echo "   posição guardada fora de todos os monitores (a pessoa desligou o monitor e fechou o app):"
  for pos in "9000 9000" "-5000 20" "2086 838"; do
    set -- $pos
    defaults delete "$suite" 2>/dev/null || true
    defaults write "$suite" floatingIcon.origin -dict x -float "$1" y -float "$2"
    launch
    snap tmp
    echo "      salvo ($1, $2) → ícone $(field tmp "d['icon']['frame']")"
    check "o ícone volta para um monitor visível ($1, $2)" equals "$(inside tmp icone)" "True"
    quit
  done
  rm -f "$out/tmp.json" "$out/a11y-tmp.json"

  # ---------------------------------------------------------------------------------------------
  echo
  echo "== F · Spaces e tela cheia =="
  defaults delete "$suite" 2>/dev/null || true
  launch
  tool click-icon; sleep 1.1
  snap F1
  for w in icon controls; do
    echo "   $w: nível=$(field F1 "d['$w']['level']") comportamento=$(field F1 "d['$w']['collectionBehavior']")"
  done
  check "o ícone fica em todos os Spaces, sobre apps em tela cheia, sem sair com Mission Control" \
    equals "$(field F1 "sorted(d['icon']['collectionBehavior'])")" "['canJoinAllSpaces', 'fullScreenAuxiliary', 'ignoresCycle', 'stationary']"
  check "o painel fica em todos os Spaces e sobre apps em tela cheia" \
    equals "$(field F1 "sorted(d['controls']['collectionBehavior'])")" "['canJoinAllSpaces', 'fullScreenAuxiliary', 'ignoresCycle', 'stationary']"
  check "os dois são painéis flutuantes que não ativam o app" \
    equals "$(field F1 "d['icon']['isFloatingPanel'] and d['controls']['isFloatingPanel'] and d['icon']['nonactivatingPanel'] and d['controls']['nonactivatingPanel']")" "True"
  check "o ícone nunca vira janela-chave nem principal" \
    equals "$(field F1 "d['icon']['canBecomeKey'] or d['icon']['canBecomeMain']")" "False"
  key escape

  # ---------------------------------------------------------------------------------------------
  echo
  echo "== G · capturas com o anel de foco =="
  cap() { sleep 0.5; tool a11y snapshot "controls:$caps/$1.png"; sleep 0.9; }
  tool click-icon; sleep 1.1
  cap depois-01-controles-principal
  key backtab; cap depois-02-controles-baixar
  key backtab; cap depois-03-controles-nome
  key tab; key tab; key tab; cap depois-04-controles-ajustes
  key backtab; key return; sleep 1.4      # volta ao principal e inicia a gravação
  key tab; key space; sleep 1.2           # Pausar gravação
  cap depois-05-pausado
  tool session stop; sleep 4
  tool click-icon; sleep 0.8; tool click-icon; sleep 1.1   # fecha o que abriu sozinho e reabre pela pessoa
  cap depois-06-salvo
  tool session dismiss; sleep 0.8
  ls "$caps" | sed 's/^/   /'
  quit

  # O "antes": o --render-states desenha as telas fora da tela, onde nada tem foco, que é como o
  # painel era antes do ticket (nenhum controle mostrava o anel). Mesmas telas, mesma escala.
  wait_free
  "$app" --render-states "$work/antes" 2 >/dev/null 2>&1
  for n in 01-controles 05f-pausado-duas-fontes 07b-salvo-com-revisao; do
    cp "$work/antes/$n.png" "$caps/antes-$n.png" 2>/dev/null || echo "   (sem $n.png no --render-states)"
  done
  check "as capturas do antes e do depois foram salvas" \
    equals "$(ls "$caps" | grep -c '^antes-')/$(ls "$caps" | grep -c '^depois-')" "3/6"

  python3 "$py" scrub "$out"/*.json "$out"/*.txt
  echo
  if [[ "$failed" == 0 ]]; then echo "Tudo conferido."; else echo "HOUVE FALHAS (linhas com ✘)."; fi
  [[ "$failed" == 0 ]]
} 2>&1 | tee "$here/verificar-fluxo.txt"
exit "${PIPESTATUS[0]}"
