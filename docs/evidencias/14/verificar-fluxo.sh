#!/bin/bash
# Verifica o ticket 14 (sugestão de nomes) no app de verdade (build Debug, `--fake-session`), sem
# microfone, sem áudio do sistema, sem permissão do macOS, sem Reconhecimento de Fala, sem rede e
# sem tocar nas preferências do Kauan (a pasta do modo falso fica dentro de um diretório
# temporário, e a ponte serve num socket só desta verificação).
#
# `session meet-signals` entrega ao `Link` de verdade, durante a gravação, os sinais que a extensão
# mandaria (hello, link.request e 23 sinais: a lista de participantes, o indicador de fala e duas
# legendas), de uma reunião inventada (`App/Sources/Timbro/DebugMeetScript.swift`): Bruno Lima,
# numa voz, e dois "Ana Souza" (a lista de participantes repete o nome), em outras duas. O `Link`
# aplica as regras do contrato, a `Session` grava o `sinais.jsonl`, o `process()` chama
# `NameAttribution`, o exportador escreve o `.md`, e a revisão lê o resultado. As falas e as
# vozes vêm do modo falso (transcrição e diarização combinadas); tudo o mais é o código real.
#
#   A  controle: sem a ação não há sinais, nem sugestão, e o `.md` é o de sempre
#   B  com sinais: o `Link` aceita os 23, o nome do Bruno entra no primeiro `.md` (limiar passado) e
#      o "Ana Souza" fica como alternativa nos dois grupos (homônimo), só na revisão
#   C  a revisão: a alternativa aparece como "Alternativa: …", Return e Confirmar não a aceitam, a
#      pessoa digita o nome, confirma, salva, e a nova versão do arquivo traz o nome
#
# As janelas **Revisar falantes** do que o fluxo gravou são desenhadas por `--render-review
# --review-session` e vão para `telas/`. Só encerra o processo que ele mesmo iniciou, pelo PID, e
# apaga a pasta temporária que o app usou.
#
#   docs/evidencias/14/verificar-fluxo.sh
set -uo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
app="$root/build/DerivedData/Build/Products/Debug/Timbro.app/Contents/MacOS/Timbro"
out="$here/fluxo-com-falsos"
shots="$here/telas"
work="$(mktemp -d)"
fake="$work/falso"
pid=""
failures=0
exec 3>&2 # o terminal de verdade, para o aviso de aborto aparecer apesar do redirecionamento

cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  rm -rf "$work"
}
trap cleanup EXIT

# Um Timbro de verdade aberto também receberia os comandos (as notificações são para todos). O
# `ps -o comm=` evita confundir este script, que traz o caminho do app no texto, com um Timbro.
busy() {
  local other
  for other in $(pgrep -f "Timbro.app/Contents/MacOS/Timbro"); do
    [[ "$(ps -o comm= -p "$other" 2>/dev/null)" == *"Timbro.app/Contents/MacOS/Timbro" ]] && return 0
  done
  return 1
}
if busy; then
  echo "Já existe um Timbro aberto. Feche-o antes, para ele não receber os comandos de teste." >&2
  exit 1
fi

[[ -x "$app" ]] || make -C "$root" build >/dev/null
rm -rf "$out"
mkdir -p "$out" "$work/render"
swiftc "$here/../01/timbro-debug.swift" -o "$work/timbro-debug" 2>/dev/null

# As notificações de depuração chegam a todo Timbro aberto, e o de outra sessão responderia (e
# escreveria nos mesmos arquivos). Se aparecer um que não é o desta verificação, ela para: o que
# saiu até ali não vale.
foreign() {
  local other
  for other in $(pgrep -f "Timbro.app/Contents/MacOS/Timbro"); do
    [[ "$other" != "$pid" && "$(ps -o comm= -p "$other" 2>/dev/null)" == *"Timbro.app/Contents/MacOS/Timbro" ]] && return 0
  done
  return 1
}
tool() {
  if foreign; then
    echo "  ABORTADO  apareceu outro Timbro aberto; rode de novo quando ele fechar." | tee /dev/fd/3
    exit 3
  fi
  "$work/timbro-debug" "$@"
}
scrub() { # troca o diretório pessoal por ~, para a evidência não levar o nome da conta
  [[ -f "$1" ]] && python3 - "$1" <<'PY'
import os, sys
home = os.environ["HOME"]
text = open(sys.argv[1]).read()
open(sys.argv[1], "w").write(text.replace(home.replace("/", "\\/"), "~").replace(home, "~"))
PY
}
dump() { tool dump-state "$out/$1.json"; sleep 0.4; scrub "$out/$1.json"; }
field() { python3 -c "import json; d=json.load(open('$out/$1.json')); print($2)"; }
check() { # check <descrição> <arquivo json> <expressão python sobre d que deve ser verdadeira>
  if [[ "$(python3 -c "import json; d=json.load(open('$2')); print(bool($3))" 2>&1)" == "True" ]]; then
    echo "  ok      $1"
  else
    echo "  FALHOU  $1"
    failures=$((failures + 1))
  fi
}
check_file() { # check_file <descrição> <comando de teste>
  if eval "$2" >/dev/null 2>&1; then echo "  ok      $1"; else echo "  FALHOU  $1"; failures=$((failures + 1)); fi
}
wait_for() { # wait_for <estado> [segundos]
  local target="$1" limit="${2:-40}" kind
  for _ in $(seq 1 $((limit * 4))); do
    dump poll
    kind="$(field poll "d['session']['state']")"
    [[ "$kind" == "$target" ]] && { rm -f "$out/poll.json"; return 0; }
  done
  echo "   (o estado $target não chegou em $limit s; parou em $kind)"
  rm -f "$out/poll.json"
  return 1
}
wait_signals() { # espera o `Link` receber os sinais que a ação agendou
  for _ in $(seq 1 80); do
    dump poll
    [[ "$(field poll "d['bridge']['fakeSignals']['scheduled']>0 and d['bridge']['fakeSignals']['sent']==d['bridge']['fakeSignals']['scheduled']")" == "True" ]] && { rm -f "$out/poll.json"; return 0; }
  done
  rm -f "$out/poll.json"
  return 1
}
session_folder() { ls -dt "$fake"/Sessoes/*/ 2>/dev/null | head -1 | sed 's:/$::'; } # a mais nova
markdown() { find "$fake/Documentos" -name '*.md' | head -1; }
clear_documents() { rm -rf "${fake:?}/Documentos/Reuniões"; }

main() {
  echo "Timbro com --fake-session, macOS $(sw_vers -productVersion)"
  echo

  TIMBRO_FAKE_FOLDER="$fake" TIMBRO_BRIDGE_SOCKET="$work/ponte.sock" "$app" --fake-session >/dev/null 2>&1 &
  pid=$!
  sleep 2.5
  tool session install-model; sleep 1.5

  echo "== A · controle: sem a ação, sem sinais =="
  tool session start; sleep 3
  tool session stop
  wait_for saved 40
  dump A1-salvo
  folder="$(session_folder)"
  cp "$(markdown)" "$out/A1-sem-sinais.md"
  cp "$folder/documento.json" "$out/A1-documento.json"
  check_file "a pasta da sessão não tem sinais.jsonl" "[[ ! -e '$folder/sinais.jsonl' ]]"
  check "o painel diz que não há extensão" "$out/A1-salvo.json" "d['bridge']['panelLine']=='Sem extensão' and d['bridge']['signals']==0"
  check "nenhum grupo tem sugestão no documento" "$out/A1-documento.json" "all(s.get('suggestion') is None for s in d['speakers'])"
  check_file "o .md traz Participante 1 e Participante 2, como sempre" \
    "grep -q '^falantes: \\[Você, Participante 1, Participante 2\\]' '$out/A1-sem-sinais.md'"
  tool session dismiss; sleep 1.5
  clear_documents

  echo
  echo "== B · com sinais do Meet =="
  tool session start
  wait_for recording 20
  tool session meet-signals
  wait_signals
  dump B0-gravando
  check "o Link aceitou todos os sinais e o painel mostra o Meet vinculado" "$out/B0-gravando.json" \
    "d['bridge']['signals']==d['bridge']['fakeSignals']['scheduled']==23 and d['bridge']['panelLine']=='Meet vinculado · Firefox'"
  sleep 1
  tool session stop
  wait_for saved 40
  dump B1-salvo
  folder="$(session_folder)"
  cp "$(markdown)" "$out/B1-primeiro-arquivo.md"
  cp "$folder/documento.json" "$out/B1-documento.json"
  python3 - "$folder/sinais.jsonl" > "$out/B1-sinais-resumo.txt" <<'PY'
import collections, json, sys
rows = [json.loads(line) for line in open(sys.argv[1])]
kinds = collections.Counter(r["kind"] for r in rows)
print("sinais.jsonl da sessão (o arquivo não vai para o git): %d linhas" % len(rows))
for kind in ("participants", "speaking", "caption"):
    print("  %-12s %d" % (kind, kinds[kind]))
print("  timelineAt de %.1f a %.1f s, seq de %d a %d" % (rows[0]["timelineAt"], rows[-1]["timelineAt"], rows[0]["seq"], rows[-1]["seq"]))
PY
  cat "$out/B1-sinais-resumo.txt"
  check_file "o sinais.jsonl tem os 23 sinais: 1 lista, 20 do indicador e 2 legendas" \
    "python3 -c \"import json,collections; c=collections.Counter(json.loads(l)['kind'] for l in open('$folder/sinais.jsonl')); assert c=={'participants':1,'speaking':20,'caption':2}, c\""
  check "Bruno Lima passa no limiar e é aplicado (3 de 3 falas, pelo indicador)" "$out/B1-documento.json" \
    "[s for s in d['speakers'] if s['id']=='participante-2'][0]['suggestion']=={'name':'Bruno Lima','votes':3,'totalVotes':3,'origins':['speaking'],'isApplied':True,'isAlternative':False}"
  check "Ana Souza passa no limiar dos grupos 1 e 3, mas é homônimo: alternativa, nunca aplicada" "$out/B1-documento.json" \
    "all(s['suggestion']['name']=='Ana Souza' and s['suggestion']['isAlternative'] and not s['suggestion']['isApplied'] for s in d['speakers'] if s['id'] in ('participante-1','participante-3'))"
  check "o grupo 1 tem 4 falas votadas (legenda e orador em destaque), o grupo 3 tem 3" "$out/B1-documento.json" \
    "[s for s in d['speakers'] if s['id']=='participante-1'][0]['suggestion']['votes']==4 and sorted([s for s in d['speakers'] if s['id']=='participante-1'][0]['suggestion']['origins'])==['caption','speaking'] and [s for s in d['speakers'] if s['id']=='participante-3'][0]['suggestion']['votes']==3"
  check "nenhum grupo foi confirmado: só a sugestão aplicada muda o nome exibido" "$out/B1-documento.json" \
    "all(s.get('confirmedName') is None for s in d['speakers'])"
  check_file "o primeiro .md traz Bruno Lima e mantém Participante 1 e 3 no lugar de Ana Souza" \
    "grep -q '^falantes: \\[Você, Participante 1, Bruno Lima, Participante 3\\]' '$out/B1-primeiro-arquivo.md' && ! grep -q 'Ana Souza' '$out/B1-primeiro-arquivo.md'"
  check_file "as falas do Bruno aparecem com o nome no arquivo" \
    "[[ \$(grep -c '· Bruno Lima\\*\\*' '$out/B1-primeiro-arquivo.md') -eq 3 ]]"
  check "o painel oferece Revisar falantes" "$out/B1-salvo.json" "d['controls']['canReview'] and d['session']['savedVersion']==1"

  # A janela Revisar falantes do que acabou de ser gravado, desenhada fora da tela.
  TIMBRO_FAKE_FOLDER="$work/falso-render" "$app" --fake-session --render-review "$work/render" --review-session "$folder" >/dev/null 2>&1
  mkdir -p "$shots"
  cp "$work/render/07-alternativa.png" "$shots/01-alternativa-da-reuniao-inventada.png"
  cp "$work/render/sessao-grupo-1.png" "$shots/02-fluxo-grupo-1-alternativa.png"
  cp "$work/render/sessao-grupo-2.png" "$shots/03-fluxo-grupo-2-nome-aplicado.png"
  cp "$work/render/sessao-grupo-3.png" "$shots/04-fluxo-grupo-3-alternativa.png"
  check_file "as janelas de revisão do que o fluxo gravou foram desenhadas" \
    "[[ -s '$shots/01-alternativa-da-reuniao-inventada.png' && -s '$shots/02-fluxo-grupo-1-alternativa.png' && -s '$shots/03-fluxo-grupo-2-nome-aplicado.png' && -s '$shots/04-fluxo-grupo-3-alternativa.png' ]]"

  echo
  echo "== C · revisão: a alternativa não se aceita sozinha =="
  tool session review; sleep 0.8
  tool session review-select:participante-1; sleep 0.3
  dump C1-revisando
  check "a janela abre com os três grupos; 1 e 3 como alternativa, 2 como sugestão aceitável" "$out/C1-revisando.json" \
    "[(g['displayName'],g['isAlternative'],g['confirmable']) for g in d['review']['groups']]==[('Participante 1',True,False),('Bruno Lima',False,True),('Participante 3',True,False)]"
  check "o texto do grupo 1 diz Alternativa, com a origem e as falas" "$out/C1-revisando.json" \
    "d['review']['groups'][0]['suggestion']=='Alternativa: Ana Souza · orador em destaque e legenda · 4 de 4 falas'"
  check "o texto do grupo 2 diz Sugestão" "$out/C1-revisando.json" \
    "d['review']['groups'][1]['suggestion']=='Sugestão: Bruno Lima · orador em destaque · 3 de 3 falas'"
  check "o VoiceOver lê alternativa no grupo 1" "$out/C1-revisando.json" \
    "'alternativa: Ana Souza' in d['review']['groups'][0]['label']"
  check "as opções de nome são os participantes do Meet" "$out/C1-revisando.json" \
    "d['review']['nameOptions']==['Ana Souza','Bruno Lima']"
  tool session review-confirm; sleep 0.3
  dump C2-return-na-alternativa
  check "Return não aceita a alternativa: nada confirmado, nada a salvar" "$out/C2-return-na-alternativa.json" \
    "d['review']['hasChanges']==False and d['review']['groups'][0]['confirmed']==False and d['review']['groups'][0]['displayName']=='Participante 1'"
  tool session review-select:participante-2; sleep 0.3
  tool session review-confirm; sleep 0.3
  dump C3-return-na-sugestao
  check "Return aceita a sugestão que não é alternativa (grupo 2)" "$out/C3-return-na-sugestao.json" \
    "d['review']['groups'][1]['confirmed']==True and d['review']['groups'][1]['displayName']=='Bruno Lima' and d['review']['hasChanges']==True"
  tool session review-select:participante-1; sleep 0.3
  tool session "review-name:Ana Souza"; sleep 0.3
  tool session review-confirm; sleep 0.3
  dump C4-nome-digitado
  check "digitar o nome e confirmar vale no grupo 1" "$out/C4-nome-digitado.json" \
    "d['review']['groups'][0]['confirmed']==True and d['review']['groups'][0]['displayName']=='Ana Souza' and d['review']['groups'][0]['suggestion']==''"
  check "o grupo 3 segue como alternativa" "$out/C4-nome-digitado.json" \
    "d['review']['groups'][2]['isAlternative'] and not d['review']['groups'][2]['confirmed']"
  tool session review-save
  wait_for saved 20
  dump C5-salvo-v2
  cp "$(markdown)" "$out/C5-segundo-arquivo.md"
  cp "$folder/documento.json" "$out/C5-documento.json"
  check "a nova versão foi salva" "$out/C5-salvo-v2.json" "d['session']['savedVersion']==2 and d['review']['open']==False"
  check "o documento guarda os dois nomes confirmados" "$out/C5-documento.json" \
    "[(s['id'],s.get('confirmedName')) for s in d['speakers'] if s['id']!='voce']==[('participante-1','Ana Souza'),('participante-2','Bruno Lima'),('participante-3',None)] and d['reviewed']==True"
  check_file "o segundo .md traz Ana Souza e Bruno Lima, e o grupo 3 segue Participante 3" \
    "grep -q '^falantes: \\[Você, Ana Souza, Bruno Lima, Participante 3\\]' '$out/C5-segundo-arquivo.md' && grep -q '^versao: 2' '$out/C5-segundo-arquivo.md' && [[ \$(grep -c '· Ana Souza\\*\\*' '$out/C5-segundo-arquivo.md') -eq 4 ]]"
  tool session dismiss; sleep 1

  echo
  if [[ $failures -eq 0 ]]; then echo "Tudo certo."; else echo "$failures verificação(ões) falharam."; fi
  [[ $failures -eq 0 ]]
}

# Sem `| tee`: o grupo rodaria num subshell e o `trap` não encontraria o processo do app.
main > "$out/resultado.txt" 2>&1
status=$?
cat "$out/resultado.txt"
rm -f "$out/poll.json"
exit $status
