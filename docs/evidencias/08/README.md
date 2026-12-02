# Evidências do ticket 08 · Recuperação, pasta indisponível e versões

O agente que fez o ticket trabalhou **sem rodar captura real**: o `Timbro.app` não recebeu permissão de microfone nem de áudio do sistema, e o agente não aceita diálogos do macOS pelo Kauan. Por isso **o `kill -9` com captura real, que o ticket pede como verificação manual, ainda não foi feito e é a primeira coisa da seção "Para o Kauan conferir"**. O mesmo teste foi feito com o modo falso (`--fake-session`), que grava faixas CAF de verdade no disco: ver o cenário A do `verificar-fluxo.sh`.

## O que está aqui

| Arquivo | O que prova |
|---|---|
| `make-test.txt` | Saída do `make test`, exit 0: 375 testes do `TimbroKit` (Swift Testing), 246 da extensão (vitest) e os testes dos scripts do instalador da ponte. |
| `telas/` | As telas do painel desenhadas fora da tela em 2x (`Timbro --render-states`). As novas do ticket: `20-interrompida`, `21-pasta-indisponivel`, `21b-pasta-sem-permissao` e `22-aviso-retencao`. |
| `verificar-fluxo.sh` e `fluxo-com-falsos/` | O app inteiro com falsos no lugar das fontes, com `kill -9` de verdade: `saida.txt` (um resumo por passo, com ✔ e ✘ nas conferências), um JSON de estado por passo e exemplos gerados (`exemplo-recuperada.md`, `exemplo-outro-local.md`, os manifestos e o `exemplo-exportacoes.json`). |

Os `.md` de exemplo vêm de tons sintéticos e de falas combinadas (`CannedTranscriber`). **Não são fala real.**

## O que a verificação sem permissões prova

**Pelos testes do `TimbroKit`**, com fontes e transcritor falsos e relógio manual:

- **Recuperação** (`SessionRecoveryTests`). A queda é simulada copiando a pasta da sessão viva para uma bancada nova e abrindo outra `Session` sobre ela, como o app reabrindo. Gravando ou pausada, vira `interrupted`, com o resumo do painel (quando começou, quantos minutos de áudio sobraram, de que app). **Processar o que foi gravado** gera o mesmo `.md` do arquivo-ouro `microfone-simples`; com uma pausa e uma lacuna registradas antes da queda, gera `recuperada-com-pausa-e-lacuna.md` (a pausa não conta na duração, a lacuna fica anotada). A queda durante o processamento reaproveita o `documento.json`, sem transcrever de novo; falha do motor não perde a sessão; sessão com id errado é ignorada; **Descartar** apaga a pasta; com duas sessões interrompidas, uma de cada vez. Começar uma gravação nova enquanto há uma interrompida é recusado (o painel já está na frente).
- **Pasta indisponível** (`SessionExportPendingTests`). Volume removido, ou arquivo no lugar da pasta: `exportPending(folderUnavailable)` com a pasta ausente **não recriada**, o texto processado e as faixas guardados, e uma única transcrição. **Escolher outro local** exporta o documento já processado (a transcrição não roda de novo), registra a pasta nova e salva; se a outra pasta também falha, segue em `exportPending` e dá para escolher uma terceira. **Tentar novamente**, ao reabrir com a pasta de volta e **Agora não** (a sessão fica guardada) também estão cobertos.
- **Versões** (`ExportVersionTests`, 15 testes). O exportador grava o hash SHA-256 do que escreveu em `exportacoes.json`, na pasta da sessão. Arquivo intacto: a próxima versão o substitui, atomicamente. Arquivo editado por fora: ele fica como está e a revisão sai em `<Título> (revisado).md` (e `(revisado) (2)` se esse nome existe). Arquivo apagado: a revisão volta com o nome original. Pasta apagada: `ExportError.folderUnavailable`, sem recriar. Sessão sem exportação anterior: é a primeira, na pasta de reserva. A versão nunca anda para trás. Conflito de nome com o arquivo de **outra** sessão ganha `(2)`, nunca é sobrescrito. Registro ilegível é tratado como vazio.
- **Retenção** (`SessionStoreTests`, `SessionExportPendingTests`), com relógio falso. Sessão pendente (gravando, pausada, processando, falha, exportação pendente) com mais de 7 dias é apagada ao abrir o app, com o aviso "Apaguei N gravação(ões) que estava(m) guardada(s) havia mais de 7 dias."; com 6 dias, fica e é oferecida. Um reabrir com a pasta ainda ausente **não renova** o prazo. Sessão **guardada** (`kept`, depois de fechar com **Manter áudio**) nunca vence. Sem **Manter áudio**, fechar a sessão salva apaga a pasta.

## Resultado do `verificar-fluxo.sh`

O app de verdade com `--fake-session` e `TIMBRO_FAKE_FOLDER` (a pasta de trabalho fixa deixa o Timbro reaberto achar o que o anterior largou), cerca de 7 minutos, 28 conferências, **todas ✔** (`fluxo-com-falsos/saida.txt`):

- **A · `kill -9` com 65 s de gravação.** A gravação tem uma queda do microfone de 5 s e uma pausa de 3,5 s. Antes do kill, a pasta da sessão tem `manifesto.json`, `microfone.caf` e `remota.caf`, e o manifesto diz `recording`. Depois do `kill -9` (pelo PID), o manifesto continua dizendo `recording`: ninguém gravou o fim. O Timbro reaberto mostra, sozinho, o painel **Gravação interrompida** ("O Timbro fechou durante a gravação de 02/12, às 03h08. Há 1 min de áudio para processar."). **Processar o que foi gravado** salva o `.md` (`exemplo-recuperada.md`): duração `00:01:04` (a pausa não conta) e `> Lacuna de 00:00:10 a 00:00:15: microfone indisponível.`, que só existia porque o manifesto se atualiza a cada 15 s. O manifesto final tem a pausa (`exemplo-recuperada-manifesto.json`). Fechar apaga a pasta da sessão.
- **B · `kill -9` e Descartar.** O painel aparece ("Há menos de 1 min de áudio"), **Descartar** apaga a pasta, nada é exportado e a sessão volta aos controles.
- **C · pasta de destino indisponível.** Com a pasta de destino apontada para um volume que não existe, encerrar leva a `exportPending` e ao painel "Não encontrei Externo / Reuniões. A transcrição está guardada, e o Timbro tenta de novo ao abrir." A pasta ausente **não** é criada, o `documento.json` fica na sessão, e o manifesto diz `exportPending`. `export-to:<pasta>` (o que **Escolher outro local** faz depois do seletor) salva o `.md` na pasta escolhida (`exemplo-outro-local.md`), sem transcrever de novo, e registra a pasta em `exemplo-exportacoes.json`.
- **D · Agora não.** A sessão fica guardada. Fechar o app e abrir de novo, com a pasta de volta, exporta sozinho: o painel já abre em **Salvo**.
- **E · retenção.** Três sessões na pasta, com o manifesto envelhecido: 8 dias, 6 dias e uma `kept` de 90 dias. Ao abrir, a de 8 dias é apagada com o aviso "Apaguei 1 gravação que estava guardada havia mais de 7 dias.", a de 6 dias é oferecida como interrompida e a guardada fica. Depois de **Descartar**, o painel mostra o aviso; **Entendi** o fecha.
- **F · Manter áudio.** Com `TIMBRO_FAKE_KEEP_AUDIO=1`, fechar a sessão salva guarda a pasta com as faixas e o manifesto em `kept`; 30 dias depois, ao reabrir, a pasta continua e não há aviso.

## A API de versão do exportador

`MarkdownExporter` (`Packages/TimbroKit/Sources/TimbroKit/Export/MarkdownExporter.swift`) mantém a assinatura antiga e ganha duas:

```swift
// Como era: sem memória, substitui o arquivo da própria sessão, mesmo editado.
func export(_ document: SessionDocument, to folder: URL, timeZone: TimeZone = .current) throws -> ExportResult

// Primeira exportação com memória: grava o hash em exportacoes.json, na pasta da sessão.
// Um arquivo da própria sessão que a pessoa editou fica como está; o documento vai para "(2)".
func export(_ document: SessionDocument, to folder: URL, sessionFolder: URL, timeZone: TimeZone = .current) throws -> ExportResult

// Gravar a próxima versão deste documento. É o que a revisão (ticket 10) chama para salvar.
func exportNextVersion(of document: SessionDocument, sessionFolder: URL, fallbackFolder: URL, timeZone: TimeZone = .current) throws -> ExportResult
```

`ExportResult { url, version, outcome }`, com `ExportOutcome` em `created`, `replaced` ou `revisedCopy` (a revisão foi para o arquivo "(revisado)" porque o original foi editado). `ExportLedger.read(in: sessionFolder)` devolve o registro (`exports`, `last`) para quem precisar saber onde o arquivo foi parar.

Para o ticket 10: chame `exportNextVersion(of:sessionFolder:fallbackFolder:)` com a pasta da sessão que a `Session` já guarda e `configuration.destination()` como reserva. A versão gravada é a maior entre `document.version` e a da última exportação mais um. Se lançar `ExportError.folderUnavailable`, a revisão deve ir para o mesmo `exportPending` que a primeira exportação usa (`Session.exportDocument(_:of:to:persistFailure:)`).

## Diferenças em relação à especificação e ao pedido, de propósito

- **Falhas de transcrição ou de exportação em disco também são oferecidas.** A especificação fala em gravando, pausada e processando; sessões com `failed(transcription)` ou `failed(export)` ficaram no disco e o mesmo painel as oferece (**Processar o que foi gravado**). Falha de captura ou de disco não é oferecida: não há o que processar.
- **Falha de exportação vira `exportPending`, não `failed(.export)`.** Pasta ausente, sem permissão ou erro de escrita levam ao painel **Pasta indisponível**, com **Escolher outro local**. Só um erro que não seja do exportador (`ExportError`) ainda leva a `failed(.export)`.
- **`exportPending` é tentado de novo, em silêncio, ao abrir o app.** Se a pasta voltou, o `.md` sai sem a pessoa fazer nada e o painel mostra **Salvo**. Se não voltou, o painel **Pasta indisponível** reaparece e o prazo de 7 dias **não** se renova.
- **Estado `kept` no manifesto.** É como uma sessão salva com **Manter áudio** fica na pasta sem ser apagada nem vencer.
- **O manifesto se atualiza a cada 15 s durante a gravação** (`SessionConfiguration.manifestRefresh`), com as lacunas do momento e a duração, para a recuperação achar o que aconteceu antes da queda. A fonte da verdade do áudio são os arquivos CAF; o manifesto só acrescenta pausas e lacunas.
- **Descobrir uma sessão interrompida não regrava o manifesto**, para não renovar o prazo da retenção.
- **Revisão com o arquivo editado sai em `(revisado)`**, como a seção 11 pede, e **não** em `(2)`. `(2)` fica para conflito de nome com o arquivo de outra sessão e para a primeira exportação repetida sobre um arquivo editado.
- **`Manter áudio` não tem tela.** A janela de Configurações é do ticket 18. Até lá a preferência é a chave `retention.keepAudio` do `defaults` (`defaults write com.kauanbarateli.timbro retention.keepAudio -bool true`), lida na abertura do app: precisa reabrir para valer.
- **Escolher outro local não muda a pasta de destino salva.** A escolha vale para aquela sessão. Quem muda o destino é a Configuração (ticket 18).
- **Painéis em código, sem comparação com o Figma.** Esta sessão não tinha ferramentas do Figma (D10: telas em código, aprovadas por captura). Os quatro painéis seguem a estrutura do painel de falha (título com ícone de alerta, texto de até três linhas, botão principal branco e botão secundário). **Falta a comparação com o quadro, se existir um, e o aceite do Kauan.**

## Para o Kauan conferir

1. **`kill -9` com captura real** (a verificação manual que o ticket pede). Com o app compilado por `make run` e as permissões já dadas:
   1. Escolha o Firefox como origem, abra um vídeo com som e comece a gravar. Fale por 1 a 2 minutos. Opcional: pause por 10 s e continue.
   2. Em outro terminal, ache o processo e mate sem aviso:
      ```bash
      pgrep -fl "Timbro.app/Contents/MacOS/Timbro"
      kill -9 <PID>
      ```
   3. Confira que a gravação sobreviveu no disco: `ls -l ~/Library/Application\ Support/Timbro/Sessoes/*/` mostra `microfone.caf`, `remota.caf` e `manifesto.json` com `"state" : "recording"`.
   4. Abra o Timbro de novo (`make run`). O painel **Gravação interrompida** deve aparecer sozinho, dizendo quando a gravação começou e quantos minutos de áudio sobraram.
   5. Clique em **Processar o que foi gravado**. O `.md` deve sair em `~/Documents/Reuniões`, com tudo o que foi falado até a queda, e a pausa não contada. Ao fechar o painel, a pasta da sessão some (sem **Manter áudio**).
   6. Repita o `kill -9` e clique em **Descartar**: a pasta da sessão some e nada é exportado.
2. **Pasta indisponível de verdade:** grave 10 s, mas antes mude o destino para um disco externo e ejete o disco (hoje o destino é `~/Documents/Reuniões`; renomeie a pasta por um minuto serve também). Ao encerrar, o painel **Pasta indisponível** deve aparecer. **Escolher outro local** abre o seletor de pastas e salva sem transcrever de novo.
3. **Conferir os quatro painéis** em `telas/` contra o seu gosto (e contra o Figma, se houver quadro).

## O que ficou de fora e pendências

- `kill -9` com captura real (roteiro acima).
- Comparação dos painéis com o Figma.
- Tela de **Manter áudio** e do destino (ticket 18); a chave `retention.keepAudio` só vale ao reabrir.
- A pasta de destino escolhida em **Escolher outro local** não vira a preferência.
- A `Session` ainda não tem o estado de revisão aberta (ticket 10). Qualquer estado que não seja `kept` já vence em 7 dias, então a revisão aberta herda o prazo; `exportNextVersion` é o ponto de encaixe para gravá-la, e se o ticket 10 quiser oferecer a revisão ao reabrir, o lugar é `SessionStore.Fate` (hoje um estado desconhecido cai em "terminada", que não pede nada ao abrir).
- Sessão com manifesto ilegível só sai pela retenção de 7 dias (a data da pasta); o app não a oferece.
- Se o `exportacoes.json` falha ao ser gravado (disco cheio), o exportador só registra em log: o arquivo já foi escrito, mas o registro não o conhece, e a próxima versão é tratada como primeira exportação, na pasta de reserva.
