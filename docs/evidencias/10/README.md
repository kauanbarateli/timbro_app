# Evidências do ticket 10 · Revisão de falantes

O agente trabalhou **sem permissões do macOS, sem teclado de verdade, sem VoiceOver e sem som**. O que está aqui prova a lógica, o fluxo da sessão e o desenho da janela. **A conferência com teclas reais, VoiceOver e o trecho de áudio de uma reunião de verdade, e a aprovação da captura, são suas** (roteiro no fim).

## O que está aqui

| Arquivo | O que prova |
|---|---|
| `make-test.txt` | `make test` com exit 0: 398 testes do `TimbroKit` (Swift Testing) e 246 da extensão (vitest), mais os scripts da ponte. |
| `telas/` | A janela **Revisar falantes** desenhada fora da tela, em 2x, com uma reunião inventada (`Timbro --render-review`). `01` grupo com sugestão ainda não confirmada, `02` grupo com falas para conferir, `03` digitando um nome (autocompletar), `04` sem o áudio da sessão, `05` depois de confirmar a sugestão, `06` tocando o trecho. |
| `telas-painel/` | Do `Timbro --render-states`, só o que muda: `07b-salvo-com-revisao.png`, com **Revisar falantes** como botão principal e **Ver destino** ao lado, e `07-salvo.png` (sem nada para revisar), que continua como estava. As demais telas do painel não mudaram. |
| `verificar-fluxo.sh` e `fluxo-com-falsos/` | O app inteiro com `--fake-session`: `saida.txt`, um JSON de estado por passo e os `.md` de antes e depois. Cinco gravações, descritas no cabeçalho do script. |
| `fluxo-com-falsos/A-1-antes.md` e `A-5-depois.md` | **O arquivo antes e depois da revisão**, gerados pelo app. |
| `Packages/TimbroKit/Tests/TimbroKitTests/Golden/revisao-antes.md` e `revisao-depois.md` | O **arquivo-ouro** da revisão, com três grupos, sugestão aplicada, sugestão por confirmar e falas em dúvida. Os testes comparam o `.md` gerado com estes dois. |

Nada aqui é áudio, transcrição ou sinal de reunião real. As falas são sintéticas.

## O arquivo antes e depois

Do fluxo com falsos (`A-1-antes.md` → `A-5-depois.md`): o Participante 2 foi renomeado para Bernardo e a revisão foi salva.

```diff
-falantes: [Você, Participante 1, Participante 2]
-revisado: false
-versao: 1
+falantes: [Você, Participante 1, Bernardo]
+revisado: true
+versao: 2
...
-**00:00:07 · Participante 2** Entendido. Vou revisar o orçamento até sexta.
+**00:00:07 · Bernardo** Entendido. Vou revisar o orçamento até sexta.
```

No arquivo-ouro, a diferença inclui ainda uma fala em dúvida ("Sim.") que foi movida para outro falante e uma sobreposição decidida: a marca `[falas sobrepostas]` continua no texto, porque é um fato do áudio.

## O que a verificação prova

**Pelos testes do `TimbroKit`** (`ReviewTests`, `ReviewModelTests`, `SessionReviewTests`):

- **Operações puras sobre o Documento** (confirmar, renomear, mover uma fala, salvar, o que há para revisar, grupos, trecho, nomes): cada uma devolve um documento novo e não toca no original. A correção manual vence a sugestão; um nome em branco desfaz a confirmação; mover ou deixar uma fala em dúvida onde está é uma decisão (`reassigned`) que tira a dúvida de voz; a sobreposição continua no texto; o grupo que ficou sem falas sai do arquivo ao salvar.
- **Trecho para ouvir:** a fala mais longa do grupo, com 0,2 s antes, no máximo 8 s, sem esticar uma fala curta além do que ela é (empate: a primeira) e cortado pela duração da faixa.
- **Autocompletar:** os participantes do `sinais.jsonl` (`kind: participants`) e os nomes já usados na sessão, sem repetir (maiúsculas e acentos não contam) e sem o "Você" nem o nome que o grupo já tem.
- **Teclado, no `ReviewModel`** (a janela só liga cada tecla ao método de mesmo nome): setas escolhem o grupo e param nas pontas, Espaço toca e pára o trecho, Return confirma (nome digitado ou sugestão), ⌘S aplica o nome ainda digitado e salva, Esc sai, e com correções por salvar pergunta antes. Mudar de grupo aplica o nome digitado e pára o trecho.
- **Sessão:** `saved` → `reviewing` → `saved(versão + 1)`; **Salvar revisão** grava pelo mesmo exportador da primeira versão; se a exportação falha, o painel oferece **Tentar novamente** com o documento já revisado; **Sair sem revisar** volta a `ready` e apaga a pasta da sessão conforme a retenção (com **Manter áudio** ela fica).

**Pelo fluxo com falsos** (`saida.txt`):

- **A:** duas vozes → o painel oferece **Revisar falantes** → a sessão vai a `reviewing`, a janela abre no primeiro grupo → seta para baixo → nome digitado → Return → Espaço (o tocador falso anota o trecho `7.6–10.5`) → ⌘S → `saved` na versão 2, com `revisado: true`.
- **B:** mover uma fala, Esc pergunta, cancelar volta, sair mantém o arquivo e apaga a pasta da sessão.
- **C:** Esc sem correção sai direto.
- **D:** só o microfone: não há o que revisar e o painel não oferece o botão.
- **E:** mover a única fala de um grupo e salvar: o `falantes:` do arquivo não lista o grupo vazio.

## O que não está provado

- **Teclas reais.** Os métodos que as teclas chamam estão testados e foram percorridos no fluxo, mas ninguém apertou ⌘S, Esc, Espaço, as setas e Return numa janela de verdade. Em particular, a regra de que setas e Espaço não valem enquanto o campo de nome tem o foco só existe no SwiftUI.
- **VoiceOver.** Os rótulos existem e o de cada grupo é testado ("Grupo 2: Participante 2, 3 falas, 1 fala para conferir"), mas ninguém ouviu o VoiceOver lendo a janela.
- **O trecho de áudio de verdade.** O `ClipPlayer` (AVAudioPlayer, sem permissão) não tocou nada: o modo falso usa um tocador mudo. Falta ouvir uma fala de uma reunião de verdade.
- **Sugestões.** O ticket 14 é quem gera `Suggestion`; aqui a janela só as lê, e os testes e as capturas usam documentos que já trazem uma.
- **O menu de mover uma fala** (`Menu` do AppKit) não aparece no `ImageRenderer`; a captura da janela é desenhada pelo próprio AppKit e mostra o botão de três pontos, mas o menu aberto não foi visto.

## Roteiro para você (cerca de 10 minutos)

Precisa de uma sessão com pelo menos duas vozes na faixa remota e do modelo de vozes baixado (ticket 09), ou de um Timbro com `--fake-session` (o trecho então não faz som).

1. Termine uma gravação com vozes separadas. O painel **Transcrição salva** deve mostrar **Revisar falantes** como botão principal. Clique.
2. A janela abre no primeiro grupo. **Seta para baixo e para cima** trocam de grupo; **Espaço** toca de 5 a 8 s da fala mais longa e de novo pára. O botão **Ouvir trecho** faz o mesmo.
3. Digite um nome com o campo em foco: as setas e o Espaço devem ficar para o campo. **Return** confirma, e o grupo ganha o visto na lista.
4. Numa fala marcada, use **Manter aqui** e, em outra, o menu de três pontos para mover para outro falante.
5. **⌘S** salva: o painel volta com a nova versão, e o `.md` mostra os nomes. Repita sem salvar e aperte **Esc**: deve perguntar antes de descartar.
6. Com o VoiceOver ligado (⌘F5), percorra a lista de grupos: deve ler grupo, nome e número de falas.
7. Confira as capturas em `telas/` e diga se aprova.
