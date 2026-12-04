# Ticket 34 · Transcrição na nuvem, opcional

Evidência de 04/12/2026, num MacBook Pro com Apple Silicon (M5), macOS 27.2. **Nenhuma chamada real
à AssemblyAI foi feita**, nenhum som foi tocado, nenhum microfone aberto, nenhuma sessão real aberta
e nenhum item do Keychain lido. Tudo rodou contra a AssemblyAI falsa, um `URLProtocol` no lugar da
rede, com áudio sintético.

## O que ficou pronto

**Configurações › Transcrição › Transcrição na nuvem**, desligada por padrão: **Transcrever na
nuvem**, o serviço (AssemblyAI · União Europeia), a chave com **Salvar**, **Testar** e **Remover
chave**, o aviso de que o áudio sai do Mac junto do interruptor, a confirmação na primeira vez que
ele é ligado e o custo.

Ligada, a gravação continua transcrevendo e separando vozes no Mac (tickets 28 e 33). Ao parar, as
faixas viram AAC mono, sobem e voltam como falas; o microfone é **Você** e a faixa remota vem com
as vozes, que viram **Participante N** com as sugestões de nome do ticket 14. Se a nuvem não
responder, o motor local faz o texto, com o aviso e o motivo. A transcrição é apagada no serviço
depois de baixada.

| Peça | Onde |
|---|---|
| O protocolo, os tipos e os erros | `Processing/Cloud/CloudTranscriber.swift` |
| O cliente da AssemblyAI e a chave no Keychain | `Processing/Cloud/AssemblyAI.swift` |
| Compactação em AAC | `Processing/Cloud/CloudAudio.swift` |
| Compactar, enviar, pedir, consultar e retomar | `Processing/Cloud/CloudRun.swift` |
| `transcricao-na-nuvem.json` | `Processing/Cloud/CloudRecord.swift` |
| O que falta apagar no serviço (`nuvem-exclusoes.json`) | `Processing/Cloud/CloudDeletions.swift` |
| Trechos a partir dos tempos por palavra (também do Parakeet) | `Processing/WordSegmenter.swift` |
| Parar, recuperar, reserva local e avisos | `Session/Session.swift` |
| A chave e **Testar** na janela | `Settings/CloudAccessModel.swift`, `App/…/Settings/CloudSection.swift` |
| O serviço falso e os ganchos de depuração | `App/Sources/Timbro/DebugCloud.swift` |

## Decisões

- **União Europeia e `universal-2` por padrão.** Na UE, o processamento e o armazenamento ficam na
  região e os arquivos não são usados para treinar modelos. `universal-2` é o mais barato com pt,
  vozes e termos. Para trocar, sem interface:

  ```bash
  defaults write com.kauanbarateli.timbro processing.cloudRegion us
  ```

  ```bash
  defaults write com.kauanbarateli.timbro processing.cloudModel assemblyai-stt-3-7
  ```

- **O microfone vai sem separação de vozes** (é sempre **Você**) e a faixa remota, com.
- **Vale o resultado inteiro ou nenhum.** Se uma faixa falha, as duas saem do motor local, para o
  arquivo não misturar motores.
- **Prazo da reunião:** 90 s mais um décimo da duração do áudio, entre 3 e 15 min. Passou, vale o
  local, e o que o serviço aceitou é apagado.
- **A exclusão é anotada antes de ser pedida.** Um pedido aceito entra em `nuvem-exclusoes.json`
  antes de qualquer outro passo; o que não der para apagar (sem rede, por exemplo) é tentado de
  novo ao abrir o app e depois de cada reunião.
- **Congelado na sessão:** serviço, região e modelo entram no manifesto (`cloud`) ao iniciar.
  Ligar ou desligar no meio vale só para a próxima gravação.
- **Faixa sem som algum não sobe**, para não pagar por silêncio.
- A confirmação da primeira vez é um cartão dentro da seção, com **Ligar a nuvem** e **Agora não**,
  e não um alerta do sistema.

## Custo: o dobro do preço de tabela por reunião

A AssemblyAI cobra por hora de **áudio**, e cada reunião vai em **duas faixas**. Pela tabela
consultada em 04/12/2026, para o `universal-2`:

| Por hora de reunião | Sem termos | Com nomes e termos preferidos |
|---|---:|---:|
| Microfone (0,15) | US$ 0,15 | US$ 0,20 |
| Faixa remota (0,15 + 0,02 das vozes) | US$ 0,17 | US$ 0,22 |
| **Reunião** | **US$ 0,32** | **US$ 0,42** |

O "cerca de US$ 0,17 por hora" vale para uma faixa. Com o `assemblyai-stt-3-7` (0,21), a reunião
fica em cerca de US$ 0,44, ou US$ 0,54 com termos. A janela mostra os valores do padrão. Reduzir à
metade pediria deixar o microfone no motor local, o que muda o desenho do ticket: não foi feito.

## Para quem instala pela página de download

O recurso vai no app como está: desligado, com o aviso, e funcionando com a chave da própria pessoa,
criada na conta dela em assemblyai.com (a janela diz de quem é a chave e quem cobra). Nada depende
deste Mac: a chave fica no Keychain de quem usa, a região e o modelo são padrões do código, e o
serviço falso e os ganchos só existem no build Debug.

O app baixado é assinado ad hoc, como no ticket 25. Por isso é de esperar que, **depois de uma
atualização, o macOS pergunte uma vez se o Timbro pode usar a chave guardada**, como acontece com
a chave da Anthropic. Com **Negar**, a reunião sai do motor local, com o aviso. Isso não foi
verificado instalando.

A página ([site/](../../../site/)) precisa de uma ressalva **antes da próxima publicação**: ela diz
"O áudio não sai do seu Mac", "O áudio fica no Mac" e, em "O que pode sair", "Nunca o áudio". Tudo
continua certo com a nuvem desligada, mas não para quem a liga. Este ticket não mexe em `site/`.

## Documentação da AssemblyAI, consultada em 04/12/2026

| Assunto | O que a documentação diz | Fonte |
|---|---|---|
| Endereços | EUA `api.assemblyai.com`, UE `api.eu.assemblyai.com`; a mesma chave vale nos dois. Na UE, o áudio é processado e guardado na região; dados de conta e uso ficam nos EUA. | [Região](https://www.assemblyai.com/docs/pre-recorded-audio/select-the-region) |
| Envio | `POST /v2/upload`, corpo binário, cabeçalho `authorization` com a chave, sem `Bearer`; devolve `upload_url`. Até 2,2 GB; áudio de 160 ms a 10 h. | [Upload](https://www.assemblyai.com/docs/api-reference/files/upload) |
| Pedido | `POST /v2/transcript` com `audio_url`, `speech_models`, `language_code` (`pt`; não há `pt-BR`), `speaker_labels` e `keyterms_prompt` (até 200 no `universal-2`, 1000 no 3.7; até 6 palavras por termo). `speech_model` está obsoleto. | [Submit](https://www.assemblyai.com/docs/api-reference/transcripts/submit) · [Modelos](https://www.assemblyai.com/docs/pre-recorded-audio/select-the-speech-model) · [Termos](https://www.assemblyai.com/docs/pre-recorded-audio/keyterms-prompting) · [Idiomas](https://www.assemblyai.com/docs/pre-recorded-audio/supported-languages) |
| Estado e resultado | `GET /v2/transcript/{id}`: `queued`, `processing`, `completed` ou `error`; `words` e `utterances` com tempos em ms e a letra do falante. Até 60 consultas por minuto por pedido. | [Get](https://www.assemblyai.com/docs/api-reference/transcripts/get) · [Vozes](https://www.assemblyai.com/docs/pre-recorded-audio/speaker-diarization) |
| Exclusão | `DELETE /v2/transcript/{id}` apaga a transcrição e o arquivo enviado por `/upload`, na hora. | [Delete](https://www.assemblyai.com/docs/api-reference/transcripts/delete) · [Guia](https://www.assemblyai.com/docs/pre-recorded-audio/delete-transcripts.md) |
| Conferir a chave | `GET /v2/transcript?limit=1` lista transcrições, sem áudio e sem cobrança; chave errada dá 401. É o **Testar**. | [List](https://www.assemblyai.com/docs/api-reference/transcripts/list) |
| Preço | `universal-2` US$ 0,15/h; 3.7 US$ 0,21/h; vozes +0,02; termos +0,05; mesmo preço na UE; crédito grátis de US$ 50 em conta nova. | [Preços](https://www.assemblyai.com/pricing) · [Modelos](https://www.assemblyai.com/llms/models.md) |
| Erros | 401 chave; 403 mais de 20 mil pedidos em 5 min; 429 com `Retry-After`; saldo negativo recusa com mensagem própria; pedido que falha não é cobrado. | [Erros](https://www.assemblyai.com/docs/errors.md) |
| Retenção | Sem prazo configurado e sem pedido de exclusão, o arquivo enviado começa a ser apagado em 24 h (até 48 h), e a transcrição, em 30 dias (por isso a anotação de uma exclusão pendente sai depois de 35 dias). Fora da UE, sem contrato BAA ou recusa, os arquivos podem ser usados para treinar modelos. | [Retenção](https://www.assemblyai.com/docs/data-retention-and-model-training.md) |

## O roteiro com o serviço falso

[verificar-fluxo.sh](verificar-fluxo.sh) roda numa cópia isolada do app (outro executável,
identificador e prefixo de depuração), com `--fake-session`, sem rede, sem som e sem tocar no
Timbro, nas preferências ou no Keychain de quem usa o Mac. A saída está em
[fluxo-com-falsos/resultado.txt](fluxo-com-falsos/resultado.txt).

```bash
docs/evidencias/34/verificar-fluxo.sh
```

**76 conferências, nenhuma falha.**

| Cenário | O que mostrou |
|---|---|
| **A** · desligada (o padrão) | Nenhum pedido ao serviço, o arquivo é o do motor local e nada da nuvem fica na pasta. |
| **B** · sucesso, com sinais do Meet | As falas vêm da nuvem: **Você** no microfone, **Bruno Lima** sugerido e aplicado, **Participante 1** e **3** nas outras vozes; o motor local não é usado. Dois envios à UE com a chave guardada, `speaker_labels` só na faixa remota, `pt`, 3 termos, e as duas transcrições apagadas ([arquivo](fluxo-com-falsos/B-reuniao.md) · [pedidos](fluxo-com-falsos/B-pedidos.txt)). |
| **C** · cada falha | Em `unauthorized`, `limit`, `timeout`, `bad`, `offline` e sem chave, o motor local faz o texto, sem perder fala, com o aviso e o motivo no painel, e o que o serviço aceitou é apagado. Sem rede e com a transcrição ao vivo, a reserva é o que foi ouvido ao vivo. |
| **D** · `kill -9` com o pedido em andamento | A recuperação consulta os mesmos dois pedidos, sem envio nem pedido novo, e o arquivo vem da nuvem ([registro antes da queda](fluxo-com-falsos/D-registro-antes-da-queda.json) · [pedidos depois](fluxo-com-falsos/D-pedidos-depois-da-queda.txt)). |
| **E** · `kill -9` e **Descartar** | Nada é apagado antes de a pessoa decidir; descartada, os dois pedidos são apagados. |
| **F** · exclusão que falha | Os pedidos ficam anotados ([nuvem-exclusoes.json](fluxo-com-falsos/F-exclusoes-pendentes.json)) e são apagados ao reabrir com rede. |
| **G** · congelada na gravação | Ligada ao iniciar, vale até o fim, mesmo desligada no meio; desligada ao iniciar, nada sobe, mesmo ligada no meio. |
| **H** · privacidade | Nem o log ([linhas da nuvem](fluxo-com-falsos/log-nuvem.txt)), nem o `dump-state` ([bloco](fluxo-com-falsos/B-dump-state-nuvem.json)), nem arquivos ou preferências têm a chave, e o log não tem o texto das falas. |

A primeira rodada achou dois defeitos, corrigidos com teste: uma resposta com falas era recusada
quando não repetia `speaker_labels` (o serviço falso do app não repetia; o cliente agora decide pelo
que veio), e um pedido já apagado era pedido de novo quando o registro da pasta o trazia.

## Tamanho do envio de uma reunião sintética de 30 min

Duas faixas sintéticas de 30 min do ticket 33 (`~/TimbroProvas/33`, fora do git; `montada30.caf`
no lugar do microfone e `nova30.caf` como faixa remota), compactadas e enviadas à AssemblyAI falsa
pelo caminho de verdade (`CloudUploadSizeTests`). A saída está em
[tamanho-do-envio.txt](tamanho-do-envio.txt):

| Faixa | Original (CAF) | Envio (AAC mono) | Compactação |
|---|---:|---:|---:|
| Microfone, 30,1 min | 57,8 MB | 5,6 MB (24 kbps) | 0,9 s |
| Remota, 30,0 min | 57,6 MB | 5,6 MB (25 kbps) | 0,9 s |
| **Reunião** | 115,5 MB | **11,3 MB** | |

Uma reunião de 1 h sobe cerca de 23 MB, nas duas faixas.

## Capturas

Da janela de verdade (`Timbro --render-settings`), em [telas/claro](telas/claro) e
[telas/escuro](telas/escuro):

| Captura | O que mostra |
|---|---|
| `02-transcricao` | A seção como vem: nuvem desligada, no fim da página. |
| `02j-nuvem-confirmando` | A primeira vez que o interruptor é ligado: o aviso e a confirmação. |
| `02k-nuvem-ligada-sem-chave` | Ligada sem chave: o aviso de que o motor local fará o texto. |
| `02l-nuvem-ligada-testada` | Ligada, com a chave guardada e **Testar** com sucesso. |
| `02m-nuvem-desligada-chave-recusada` | Desligada, com uma chave que o serviço recusou. |

Do painel (`Timbro --render-states`), em [telas/painel](telas/painel): `25-preparando-na-nuvem`,
`25b-salvo-nuvem-nao-respondeu` e `25c-salvo-nuvem-falha-e-vozes`.

## Testes e lint

[make-test.txt](make-test.txt) e [make-lint.txt](make-lint.txt). Os testes da nuvem ficam em
`Packages/TimbroKit/Tests/TimbroKitTests/Cloud/`: o cliente contra o serviço falso (cada falha),
a sessão (sucesso, reserva, queda e retomada, exclusão, congelamento), a chave, o modelo da janela
e dois testes opcionais que ficam pulados (`RealCloudTests` e `CloudUploadSizeTests`).

Em 04/12, `make test` passou numa execução só: 1176 testes em 146 suítes do `TimbroKit`, 392 da
extensão (2 pulados) e os roteiros de instalação e de atualização. `make lint` passou sem erros nem
avisos.

## A chamada de verdade é do Kauan

Nada aqui foi conferido contra o serviço real: o cliente segue a documentação acima. Para conferir,
com uma chave salva em **Configurações › Transcrição** (ou em `ASSEMBLYAI_API_KEY`):

```bash
docs/evidencias/34/verificar-real.sh --so-conferir
```

```bash
docs/evidencias/34/verificar-real.sh --gastar-a-nuvem
```

O segundo gera cerca de um minuto de áudio sintético com o `say` (sem tocar som), envia, espera,
grava o que voltou em `docs/evidencias/34/real/` e apaga as transcrições no serviço. Custa menos de
US$ 0,01 do saldo da conta. Lendo a chave do Keychain, o macOS pergunta se o executável de teste do
Swift pode acessá-la: use **Permitir**, não **Permitir Sempre**.

## Fora deste ticket

- A ressalva na página de download, descrita acima.
- Soniox e os outros serviços: o protocolo `CloudTranscriber` é o lugar deles.
