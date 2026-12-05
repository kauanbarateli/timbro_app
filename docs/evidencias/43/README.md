# Evidência do ticket 43 · Transcrever de novo

05/12/2026, Apple M5, macOS 27.2.1. Tudo com material sintético e serviços falsos: nenhuma chamada
real à AssemblyAI ou ao Claude, nenhum áudio de reunião real, nenhum modelo baixado.

## Medidas

[medicoes.md](medicoes.md): onde o áudio existe ([audio-por-estado.txt](audio-por-estado.txt)),
quanto cada motor leva por hora de áudio, e o que se mantém ao refazer o texto sobre as vozes já
separadas. Em resumo: a Apple por arquivo leva 33 s por hora de áudio, o Parakeet 9 s (14 s o Ultra
com termos) e a separação de vozes 24 s; religar pelo tempo nomeia o texto novo tão bem quanto
nomeá-lo à mão, do zero, nas quatro faixas.

## O app, numa cópia isolada

[verificar-fluxo.sh](verificar-fluxo.sh), com `--fake-session` e os motores, o separador de vozes, o
Claude e a AssemblyAI falsos. Saída em [fluxo-com-falsos/resultado.txt](fluxo-com-falsos/resultado.txt),
com 0 falhas:

| Parte | O que percorre |
|---|---|
| A | Onde a ação aparece e quais motores: só a Apple; com o modelo, o Parakeet; a nuvem só ligada, confirmada e com chave. |
| B | Os nomes dados na revisão passam para o texto do Parakeet, pedido na própria janela de revisão. |
| C | **Cancelar** volta ao arquivo salvo, sem mudar nada. |
| D e E | A nuvem que não responde não muda nada e diz o motivo; a que responde vira a próxima versão, com os mesmos nomes, e é apagada no serviço. |
| F e G | A Apple ouve de novo; sem o áudio no disco, a ação some. |
| H e I | `kill -9` no meio: **Continuar** termina; **Manter a anterior** volta ao arquivo salvo sem apagar nada. |
| J | `kill -9` com o pedido na nuvem: **Continuar** consulta o mesmo pedido, sem subir de novo. |
| K | Com a organização ligada, o Claude organiza o texto novo. |
| K2 | Numa reunião organizada, `kill -9` no meio e **Manter a anterior**: o `.md` organizado fica byte a byte como estava, sem chamar o Claude de novo. |
| L | O log, o `dump-state` e os arquivos não levam a chave nem o texto. |
| M | As capturas. |

## Capturas

Em [telas](telas): as do `--render-states` (`27` a `27i`), a da revisão
(`08-transcrever-de-novo`) e as do fluxo, salvas da janela como está (`A-` a `J-`).

| Captura | O que mostra |
|---|---|
| `A-salvo` | O painel salvo com **Transcrever de novo…**. |
| `A-escolha-do-motor` | A escolha do motor, com a espera de cada um. |
| `B-escolha-na-revisao` | A mesma escolha sobre a janela **Revisar falantes**. |
| `B-transcrevendo-de-novo` | O andamento, com o motor e **Cancelar**. |
| `B-salvo-com-o-parakeet` | O arquivo salvo, dizendo com qual motor. |
| `D-nuvem-nao-respondeu` | A falha: a anterior continua salva. |
| `H-transcricao-interrompida` | Depois de uma queda: **Continuar** ou **Manter a anterior**. |
| `J-na-nuvem` | A nova transcrição na nuvem em andamento. |

## Testes

[make-test.txt](make-test.txt) e [make-lint.txt](make-lint.txt), da última rodada (o conserto de
**Manter a anterior**). Numa rodada anterior, com o roteiro e outras sessões ocupando a máquina, dois
testes de `BridgeServiceTests` (a ponte, que este ticket não toca; prazo de 3 s por mensagem)
falharam; sozinhos passaram três vezes seguidas. Os testes do ticket ficam em
`Packages/TimbroKit/Tests/TimbroKitTests/SessionRetranscriptionTests.swift` (a sessão: opções,
próxima versão, vozes e nomes, arquivo editado por fora, falha, cancelar, pasta indisponível, queda,
**Manter a anterior** numa reunião organizada e depois de o texto novo já estar gravado, nuvem,
organização), em `Cleanup/SessionCleanupTests.swift` (a anterior limpa no Mac) e em
`RelinkingTests.swift` (a religação: números trocados, falas movidas, sem turnos).
`RealRetranscriptionTests.swift` é opcional, com os motores reais.

## O que não foi verificado

- Nenhuma nova transcrição de uma reunião real, e nenhuma chamada real à nuvem.
- A queda no meio da escrita do texto novo, que dura milissegundos, só foi verificada nos testes,
  não com `kill -9` no app.
- Os motores de verdade só rodaram nas medidas, pelo caminho por arquivo do pacote; no app, o fluxo
  foi verificado com os falsos.
- Teclado e VoiceOver num Mac de verdade na janela de revisão (um agente não ativa o Timbro, limite
  do ticket 19): os rótulos foram conferidos pela árvore de acessibilidade.
