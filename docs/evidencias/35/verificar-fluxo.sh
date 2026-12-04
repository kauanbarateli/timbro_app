#!/bin/bash
# Verifica o ticket 35 (Configurações com barra lateral) no app de verdade (build Debug,
# `--fake-session`), sem as permissões do macOS e sem tocar nas preferências de quem usa a máquina.
#
# Roda numa cópia isolada do Timbro (`docs/evidencias/19/isolar.sh`, com um prefixo de depuração só
# deste roteiro). A janela de Ajustes fica fora da tela, desenhada como a ativa (`settings
# offscreen`), então nada toma o teclado: as teclas vão direto à janela dela.
#
#   A  a barra lateral: as sete seções na ordem, a escolhida no título e no conteúdo, e o tamanho
#   B  as setas trocam de seção; o Tab vai da barra ao conteúdo e volta, também pelas caixas de
#      texto, sem escrever tabulação nelas
#   C  a seção escolhida continua ao reabrir
#   D  os nomes novos e os antigos das abas; depois de `instrucoes`, a ação leva à seção do controle
#   E  as ações dos tickets anteriores guardam o mesmo nas preferências
#   F  a árvore de acessibilidade de cada seção, sem controle sem rótulo, e o que saiu
#   G  a janela redimensiona, com mínimo e máximo, e a barra não some
#   H  o anel de foco na barra e no campo (capturas), e **Aumentar Contraste** nos dois temas
#
# Só encerra os processos que ele mesmo iniciou, pelo PID, e apaga as pastas, as preferências e a
# cópia do app que usou.
#
#   docs/evidencias/35/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
built="$root/build/DerivedData/Build/Products/Debug/Timbro.app"
out="$here/fluxo-com-falsos"
work="$(cd "$(mktemp -d)" && pwd -P)"
name="TimbroT35"
suite="com.kauanbarateli.timbro.t35-verificacao"
py="$here/../19/arvore.py"
pid=""
failures=0

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  defaults delete "$suite" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

source "$here/../19/isolar.sh"
isolated_prefix="timbro.t35vf." # mesmo comprimento de "timbro.debug."

[[ -x "$built/Contents/MacOS/Timbro" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out/acessibilidade" "$out/contraste" "$work/estados"
app="$(isolate_app "$built/Contents/MacOS/Timbro" "$work" "$name")" \
  && build_tool "$here/../01/timbro-debug.swift" "$work/gancho" \
  || { echo "Não consegui montar a cópia isolada do Timbro." >&2; exit 1; }
defaults delete "$suite" 2>/dev/null || true

tool() { "$work/gancho" "$@"; }
setting() { tool settings "$@"; sleep 0.4; }
key() { tool a11y key "$1"; sleep 0.4; }
state() { # state <expressão Python sobre s = settings do dump-state>
  tool dump-state "$work/estados/estado.json"
  python3 -c 'import json,sys; s=json.load(open(sys.argv[1]))["settings"]; print(eval(sys.argv[2]))' \
    "$work/estados/estado.json" "$1"
}
tree() { tool dump-accessibility "$work/estados/arvore.json"; }
sidebar() { tree; python3 "$py" settings-sidebar "$work/estados/arvore.json" "$1"; }
check() { # check <descrição> <obtido> <esperado>
  if [[ "$2" == "$3" ]]; then
    echo "   ok   $1"
  else
    echo "   FALHA $1: veio '$2', esperava '$3'"
    failures=$((failures + 1))
  fi
}

TIMBRO_FAKE_FOLDER="$work/falso" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" TIMBRO_FAKE_API=ok \
  TIMBRO_CLICK_THROUGH=1 "$app" --fake-session --preferences-suite "$suite" >/dev/null 2>&1 &
pid=$!
sleep 3

{
  echo "A. A barra lateral"
  setting offscreen geral
  sleep 0.6
  check "sete seções, com Geral escolhida, no título e no conteúdo" "$(sidebar Geral)" True
  check "a lista de seções" "$(state '", ".join(s["sections"])')" \
    "Geral, Ícone, Transcrição, Arquivos, Organização, Integrações, Sobre"
  check "o teclado começa na barra" "$(state 's["focus"]')" barra
  check "redimensionável, mínimo 780×500" \
    "$(state '[s["window"][k] for k in ("resizable","minWidth","minHeight")]')" "[True, 780, 500]"
  check "barra de 200, que não recolhe" \
    "$(state '[s["window"][k] for k in ("sidebarWidth","sidebarCollapsed","sidebarCanCollapse")]')" \
    "[200, False, False]"

  echo "B. Teclado"
  for title in Ícone Transcrição Arquivos Organização Integrações Sobre; do
    key down
    check "seta para baixo → $title" "$(sidebar "$title")" True
  done
  key down
  check "na última, a seta para baixo fica em Sobre" "$(state 's["section"]')" about
  key up
  check "seta para cima → Integrações" "$(sidebar Integrações)" True
  setting tab transcricao
  setting focus barra
  key tab
  check "Tab: da barra ao conteúdo (Seu nome)" "$(state 's["focus"]')" conteudo
  tool a11y snapshot "settings:$out/foco-nome.png"; sleep 0.8
  key tab
  check "Tab: ao campo de termos" "$(state 's["focus"]')" conteudo
  key tab
  check "Tab: do campo de termos de volta à barra" "$(state 's["focus"]')" barra
  tool a11y snapshot "settings:$out/foco-barra.png"; sleep 0.8
  key backtab
  check "Shift-Tab: da barra ao último campo" "$(state 's["focus"]')" conteudo
  key backtab
  key backtab
  check "Shift-Tab: de volta à barra" "$(state 's["focus"]')" barra
  check "o Tab não escreveu tabulação nos termos" "$(state 'repr(s["model"]["termsText"])')" "''"

  echo "C. A seção continua"
  setting tab organizacao
  setting close
  setting tab
  check "fechar e reabrir sem pedir seção mantém Organização" "$(state 's["section"]')" organization

  echo "D. Nomes novos e antigos"
  for pair in geral:general icone:icon transcricao:transcription arquivos:files \
    organizacao:organization integracoes:integrations sobre:about aparencia:icon \
    instrucoes:transcription general:general icon:icon about:about; do
    setting tab "${pair%%:*}"
    check "tab ${pair%%:*}" "$(state 's["section"]')" "${pair##*:}"
  done
  setting tab instrucoes
  setting guidance "Destaque riscos."
  check "depois de instrucoes, guidance leva a Organização" "$(state 's["section"]')" organization
  setting engine apple
  check "engine leva a Transcrição" "$(state 's["section"]')" transcription
  setting section-add Riscos
  check "section-add leva a Organização" "$(state 's["section"]')" organization
  setting timestamps off
  check "timestamps leva a Arquivos" "$(state 's["section"]')" files
  setting tab arquivos
  setting guidance "Destaque riscos."
  check "fora de instrucoes, a ação não troca de seção" "$(state 's["section"]')" files

  echo "E. As preferências continuam as mesmas"
  setting own-name "Marina"
  setting terms "Acme Ltda"
  setting keep-audio on
  setting organize on
  setting preview-style orb
  setting apply-style
  check "o que ficou guardado" \
    "$(state '[s["stored"][k] for k in ("ownName","terms","timestamps","keepAudio","organizeWithClaude","iconStyle","guidance","extraSections")]')" \
    "['Marina', ['Acme Ltda'], False, True, True, 'orb', 'Destaque riscos.', ['Riscos']]"
  setting preview organizado
  check "o exemplo de Arquivos" "$(state 's["filePreview"]')" organized

  echo "F. Acessibilidade de cada seção"
  setting organize-provider api
  for pair in geral:Geral icone:Ícone transcricao:Transcrição arquivos:Arquivos \
    organizacao:Organização integracoes:Integrações sobre:Sobre; do
    section="${pair%%:*}" title="${pair##*:}"
    setting tab "$section"
    sleep 0.4
    check "$title: barra, título e conteúdo coerentes" "$(sidebar "$title")" True
    python3 "$py" unlabeled "$work/estados/arvore.json" settings >"$work/estados/semrotulo.txt" 2>&1
    check "$title: nenhum controle sem rótulo" "$?" 0
    cat "$work/estados/semrotulo.txt"
    python3 "$py" tree "$work/estados/arvore.json" settings >"$out/acessibilidade/$section.txt"
    python3 "$py" controls "$work/estados/arvore.json" settings >"$out/acessibilidade/$section-controles.txt"
    python3 "$py" scrub "$out/acessibilidade/$section.txt" "$out/acessibilidade/$section-controles.txt"
  done
  check "o menu de idioma diz o nome e o valor" \
    "$(grep -c '^PopUpButton: Idioma.*Português' "$out/acessibilidade/transcricao-controles.txt")" 1
  check "o seletor do exemplo do arquivo tem nome" \
    "$(grep -c 'role=AXRadioGroup | label=Mostrar' "$out/acessibilidade/arquivos.txt")" 1
  check "sem 'Modo de processamento', 'Modo Local' nem 'Harness' em nenhuma seção" \
    "$(cat "$out"/acessibilidade/*.txt | grep -cE 'Modo de processamento|Modo Local|Harness')" 0
  check "o segmentado de Quem organiza diz as opções e qual está escolhida" \
    "$(grep -cE '^Button: Chave da API da Anthropic \[selecionado\]|^Button: Claude Code do Mac$' "$out/acessibilidade/organizacao-controles.txt")" 2
  check "o VoiceOver lê o formulário inteiro antes do cartão de prévia" \
    "$(awk '/label=Markdown|value=Markdown/{form=NR} /AXHeading \| label=Exemplo do arquivo/{card=NR} END{print (form && card && form<card) ? "sim" : "não"}' "$out/acessibilidade/arquivos.txt")" sim
  setting tab arquivos
  # O estado da prancha 06 · Pasta atualizada, no claro, para comparar lado a lado.
  setting appearance claro
  setting preview transcricao
  setting timestamps on
  setting keep-audio off
  mkdir -p "$work/Documentos/Reuniões de trabalho"
  setting set-destination "$work/Documentos/Reuniões de trabalho"
  tree
  python3 "$py" tree "$work/estados/arvore.json" settings >"$work/estados/arquivos-novo.txt"
  check "trocar a pasta confirma ao lado do botão" "$(grep -c 'Pasta atualizada' "$work/estados/arquivos-novo.txt")" 1
  tool a11y snapshot "settings:$out/pasta-atualizada.png"; sleep 0.8
  setting reset-destination
  setting appearance sistema

  echo "G. Tamanho"
  setting resize 300x200
  sleep 0.4
  check "pedir 300×200 para no mínimo, com a barra inteira" \
    "$(state '[s["window"][k] for k in ("width","height","sidebarWidth","sidebarCollapsed")]')" \
    "[780, 500, 200, False]"
  setting resize 1600x800
  sleep 0.4
  check "a largura para em 1040" "$(state 's["window"]["width"]')" 1040
} | tee "$out/resultado.txt"

kill "$pid" 2>/dev/null || true
wait "$pid" 2>/dev/null || true
pid=""

echo "H. Aumentar Contraste" | tee -a "$out/resultado.txt"
TIMBRO_INCREASE_CONTRAST=1 "$app" --fake-session --render-settings "$work/contraste" 1 >/dev/null 2>&1
for theme in claro escuro; do
  for shot in 00-geral 01c-icone-timbro-em-uso-pilula-marcada 02-transcricao 03-arquivos \
    04f-organizacao-api-falha-avancadas 05c-integracoes-com-falha; do
    cp "$work/contraste/$theme/$shot.png" "$out/contraste/$theme-$shot.png"
  done
done
{
  check "capturas com Aumentar Contraste nos dois temas" "$(ls "$out"/contraste/*.png | wc -l | tr -d ' ')" 12
  check "o anel de foco salvo na barra e no campo" "$(ls "$out"/foco-*.png | wc -l | tr -d ' ')" 2
} | tee -a "$out/resultado.txt"

failures=$(grep -c '^   FALHA' "$out/resultado.txt")
if [[ "$failures" -eq 0 ]]; then
  echo "Tudo certo." | tee -a "$out/resultado.txt"
else
  echo "$failures falha(s)." | tee -a "$out/resultado.txt"
  exit 1
fi
